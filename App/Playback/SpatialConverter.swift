import AVFoundation
import CoreImage
import CoreMedia
import CoreVideo
import Foundation
import VideoToolbox

enum SpatialError: Error {
    case unreadable
    case notSpatial
    case writerFailed(String)
    case audioPassthroughFailed
    case needsNewerOS
}

enum SpatialConverter {
    /// Apple spatial / MV-HEVC files carry this QuickTime metadata key.
    static func isSpatial(url: URL) async -> Bool {
        let asset = AVURLAsset(url: url)
        if let items = try? await asset.loadMetadata(for: .quickTimeMetadata) {
            for item in items {
                let identifier = item.identifier?.rawValue.lowercased() ?? ""
                if identifier.contains("spatial") { return true }
            }
        }
        if let items = try? await asset.load(.metadata) {
            for item in items {
                let identifier = item.identifier?.rawValue.lowercased() ?? ""
                if identifier.contains("spatial") { return true }
            }
        }
        guard let track = try? await asset.loadTracks(withMediaType: .video).first,
              let descriptions = try? await track.load(.formatDescriptions) else {
            return false
        }
        for description in descriptions {
            let blob = String(describing: CMFormatDescriptionGetExtensions(description)).lowercased()
            if blob.contains("mvhevc") || blob.contains("videolayerid") {
                return true
            }
        }
        return false
    }

    /// Reads both MV-HEVC eyes and writes a full side-by-side H.264 movie.
    static func convert(
        from source: URL,
        to destination: URL,
        progress: @escaping (Double) -> Void
    ) async throws -> CGSize {
        guard #available(iOS 17.2, *) else { throw SpatialError.needsNewerOS }
        do {
            return try await convertOnce(from: source, to: destination, includeAudio: true, progress: progress)
        } catch SpatialError.audioPassthroughFailed {
            return try await convertOnce(from: source, to: destination, includeAudio: false, progress: progress)
        }
    }

    @available(iOS 17.2, *)
    private static func convertOnce(
        from source: URL,
        to destination: URL,
        includeAudio: Bool,
        progress: @escaping (Double) -> Void
    ) async throws -> CGSize {
        if FileManager.default.fileExists(atPath: destination.path) {
            try? FileManager.default.removeItem(at: destination)
        }
        let asset = AVURLAsset(url: source)
        let duration = try await asset.load(.duration)
        guard let videoTrack = try await asset.loadTracks(withMediaType: .video).first else {
            throw SpatialError.unreadable
        }
        let reader = try AVAssetReader(asset: asset)
        let settings: [String: Any] = [
            kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA,
            AVVideoDecompressionPropertiesKey: [
                kVTDecompressionPropertyKey_RequestedMVHEVCVideoLayerIDs as String: [0, 1],
            ] as [String: Any],
        ]
        let videoOutput = AVAssetReaderTrackOutput(track: videoTrack, outputSettings: settings)
        videoOutput.alwaysCopiesSampleData = false
        guard reader.canAdd(videoOutput) else { throw SpatialError.unreadable }
        reader.add(videoOutput)

        let audioTrack = try await asset.loadTracks(withMediaType: .audio).first
        var audioOutput: AVAssetReaderTrackOutput?
        if includeAudio, let audioTrack {
            let output = AVAssetReaderTrackOutput(track: audioTrack, outputSettings: nil)
            if reader.canAdd(output) {
                reader.add(output)
                audioOutput = output
            }
        }
        guard reader.startReading() else {
            throw SpatialError.writerFailed(reader.error?.localizedDescription ?? "reader")
        }

        guard let first = videoOutput.copyNextSampleBuffer() else {
            throw SpatialError.notSpatial
        }
        guard let firstPair = Self.eyes(from: first) else { throw SpatialError.notSpatial }
        let fitted = fit(left: firstPair.left, right: firstPair.right)
        let writer = try AVAssetWriter(outputURL: destination, fileType: .mp4)
        let videoInput = AVAssetWriterInput(mediaType: .video, outputSettings: [
            AVVideoCodecKey: AVVideoCodecType.h264,
            AVVideoWidthKey: fitted.width,
            AVVideoHeightKey: fitted.height,
            AVVideoCompressionPropertiesKey: [
                AVVideoAverageBitRateKey: max(8_000_000, fitted.width * fitted.height * 3),
                AVVideoProfileLevelKey: AVVideoProfileLevelH264HighAutoLevel,
            ],
        ])
        videoInput.expectsMediaDataInRealTime = false
        guard writer.canAdd(videoInput) else { throw SpatialError.writerFailed("video input") }
        writer.add(videoInput)
        let adaptor = AVAssetWriterInputPixelBufferAdaptor(
            assetWriterInput: videoInput,
            sourcePixelBufferAttributes: [
                kCVPixelBufferPixelFormatTypeKey as String: Int(kCVPixelFormatType_32BGRA),
                kCVPixelBufferWidthKey as String: fitted.width,
                kCVPixelBufferHeightKey as String: fitted.height,
            ]
        )
        var audioInput: AVAssetWriterInput?
        if audioOutput != nil, let audioTrack {
            let formatHints = (try? await audioTrack.load(.formatDescriptions))?.first
            let input = AVAssetWriterInput(mediaType: .audio, outputSettings: nil, sourceFormatHint: formatHints)
            input.expectsMediaDataInRealTime = false
            if writer.canAdd(input) {
                writer.add(input)
                audioInput = input
            }
        }
        guard writer.startWriting() else {
            if includeAudio { throw SpatialError.audioPassthroughFailed }
            throw SpatialError.writerFailed(writer.error?.localizedDescription ?? "start")
        }

        let context = CIContext(options: [.cacheIntermediates: false])
        var started = false
        var appended = 0
        func append(sample: CMSampleBuffer, left: CVPixelBuffer, right: CVPixelBuffer) async throws {
            if Task.isCancelled { throw CancellationError() }
            let pts = CMSampleBufferGetOutputPresentationTimeStamp(sample)
            if !started {
                writer.startSession(atSourceTime: pts)
                started = true
            }
            guard let buffer = makeBuffer(width: fitted.width, height: fitted.height) else {
                throw SpatialError.writerFailed("pixel buffer")
            }
            let image = sideBySide(
                left: left,
                right: right,
                eyeWidth: fitted.eyeWidth,
                height: fitted.height
            )
            context.render(
                image,
                to: buffer,
                bounds: CGRect(x: 0, y: 0, width: fitted.width, height: fitted.height),
                colorSpace: CGColorSpaceCreateDeviceRGB()
            )
            while !videoInput.isReadyForMoreMediaData {
                if Task.isCancelled { throw CancellationError() }
                try await Task.sleep(nanoseconds: 2_000_000)
            }
            guard adaptor.append(buffer, withPresentationTime: pts) else {
                throw SpatialError.writerFailed(writer.error?.localizedDescription ?? "append")
            }
            drainAudio(output: audioOutput, input: audioInput)
            appended += 1
            let seconds = pts.seconds
            if duration.seconds > 0, seconds.isFinite {
                progress(min(0.92, seconds / duration.seconds))
            }
            try await Task.sleep(nanoseconds: 2_000_000)
        }

        if let firstEyes = Self.eyes(from: first) {
            try await append(sample: first, left: firstEyes.left, right: firstEyes.right)
        }
        while let sample = videoOutput.copyNextSampleBuffer() {
            guard let pair = Self.eyes(from: sample) else { continue }
            try await append(sample: sample, left: pair.left, right: pair.right)
        }
        guard appended > 0 else { throw SpatialError.notSpatial }
        if reader.status == .failed {
            throw SpatialError.writerFailed(reader.error?.localizedDescription ?? "read")
        }
        while audioOutput?.copyNextSampleBuffer() != nil && (audioInput?.isReadyForMoreMediaData ?? false) {
            drainAudio(output: audioOutput, input: audioInput)
        }
        videoInput.markAsFinished()
        audioInput?.markAsFinished()
        await withCheckedContinuation { (continuation: CheckedContinuation<Void, Never>) in
            writer.finishWriting { continuation.resume() }
        }
        guard writer.status == .completed else {
            throw SpatialError.writerFailed(writer.error?.localizedDescription ?? "finish")
        }
        progress(1)
        return CGSize(width: fitted.width, height: fitted.height)
    }

    @available(iOS 17.2, *)
    private static func eyes(from sample: CMSampleBuffer) -> (left: CVPixelBuffer, right: CVPixelBuffer)? {
        guard let tagged = sample.taggedBuffers else { return nil }
        var left: CVPixelBuffer?
        var right: CVPixelBuffer?
        for buffer in tagged {
            guard case let .pixelBuffer(pixelBuffer) = buffer.buffer else { continue }
            if buffer.tags.contains(.stereoView(.leftEye)) {
                left = pixelBuffer
            } else if buffer.tags.contains(.stereoView(.rightEye)) {
                right = pixelBuffer
            }
        }
        if let left, let right { return (left, right) }
        return nil
    }

    private static func fit(left: CVPixelBuffer, right: CVPixelBuffer) -> (width: Int, height: Int, eyeWidth: Int) {
        var eyeWidth = CVPixelBufferGetWidth(left)
        var eyeHeight = CVPixelBufferGetHeight(left)
        let cap = 1920
        if eyeWidth > cap, eyeWidth > 0 {
            let scale = Double(cap) / Double(eyeWidth)
            eyeWidth = cap
            eyeHeight = Int((Double(eyeHeight) * scale).rounded())
        }
        eyeWidth = max(2, eyeWidth - (eyeWidth % 2))
        eyeHeight = max(2, eyeHeight - (eyeHeight % 2))
        _ = right
        return (eyeWidth * 2, eyeHeight, eyeWidth)
    }

    private static func sideBySide(left: CVPixelBuffer, right: CVPixelBuffer, eyeWidth: Int, height: Int) -> CIImage {
        func place(_ buffer: CVPixelBuffer, x: CGFloat) -> CIImage {
            let image = CIImage(cvPixelBuffer: buffer)
            let scaleX = CGFloat(eyeWidth) / max(image.extent.width, 1)
            let scaleY = CGFloat(height) / max(image.extent.height, 1)
            var placed = image.transformed(by: CGAffineTransform(scaleX: scaleX, y: scaleY))
            placed = placed.transformed(by: CGAffineTransform(
                translationX: -placed.extent.origin.x + x,
                y: -placed.extent.origin.y
            ))
            return placed
        }
        let canvas = CIImage(color: .black).cropped(to: CGRect(x: 0, y: 0, width: eyeWidth * 2, height: height))
        let rightImage = place(right, x: CGFloat(eyeWidth))
        let leftImage = place(left, x: 0)
        return leftImage.composited(over: rightImage.composited(over: canvas))
    }

    private static func makeBuffer(width: Int, height: Int) -> CVPixelBuffer? {
        var buffer: CVPixelBuffer?
        let attributes: [CFString: Any] = [
            kCVPixelBufferCGImageCompatibilityKey: true,
            kCVPixelBufferCGBitmapContextCompatibilityKey: true,
            kCVPixelBufferIOSurfacePropertiesKey: [:] as [String: Any],
        ]
        let status = CVPixelBufferCreate(
            kCFAllocatorDefault,
            width,
            height,
            kCVPixelFormatType_32BGRA,
            attributes as CFDictionary,
            &buffer
        )
        guard status == kCVReturnSuccess else { return nil }
        return buffer
    }

    private static func drainAudio(output: AVAssetReaderTrackOutput?, input: AVAssetWriterInput?) {
        guard let output, let input else { return }
        while input.isReadyForMoreMediaData, let sample = output.copyNextSampleBuffer() {
            if !input.append(sample) { break }
        }
    }
}
