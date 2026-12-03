import AVFoundation
import ImageIO
import LumaCore
import UIKit

enum MediaImporter {
    static func ingest(urls: [URL], directory: URL) async -> [MediaItem] {
        try? FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        var items: [MediaItem] = []
        for url in urls {
            let access = url.startAccessingSecurityScopedResource()
            defer { if access { url.stopAccessingSecurityScopedResource() } }
            if let item = await ingestOne(url, directory: directory) {
                items.append(item)
            }
        }
        return items
    }

    private static func ingestOne(_ url: URL, directory: URL) async -> MediaItem? {
        let storedName = "\(UUID().uuidString)-\(safeName(url.lastPathComponent))"
        let destination = directory.appendingPathComponent(storedName)
        do {
            if FileManager.default.fileExists(atPath: destination.path) {
                try FileManager.default.removeItem(at: destination)
            }
            try FileManager.default.copyItem(at: url, to: destination)
        } catch {
            return nil
        }
        let title = url.deletingPathExtension().lastPathComponent
        if GIFDecoder.isGIF(destination), let decoded = GIFDecoder.decode(url: destination, limit: 1) {
            let size = decoded.size
            return MediaItem(
                relativePath: destination.lastPathComponent,
                title: title,
                kind: .gif,
                stereo: detectStereoMode(filename: title, pixelWidth: size.width, pixelHeight: size.height),
                pixelWidth: size.width,
                pixelHeight: size.height
            )
        }
        if await isVideo(destination) {
            return await makeVideoItem(url: destination, title: title)
        }
        return makeImageItem(url: destination, title: title, directory: directory)
    }

    private static func isVideo(_ url: URL) async -> Bool {
        let asset = AVURLAsset(url: url)
        let tracks = (try? await asset.loadTracks(withMediaType: .video)) ?? []
        return !tracks.isEmpty
    }

    private static func makeVideoItem(url: URL, title: String) async -> MediaItem {
        let asset = AVURLAsset(url: url)
        let tracks = (try? await asset.loadTracks(withMediaType: .video)) ?? []
        var width = 0.0
        var height = 0.0
        if let track = tracks.first,
           let natural = try? await track.load(.naturalSize),
           let transform = try? await track.load(.preferredTransform) {
            let rect = CGRect(origin: .zero, size: natural).applying(transform)
            width = abs(rect.width)
            height = abs(rect.height)
        }
        let spatial = await SpatialConverter.isSpatial(url: url)
        if spatial {
            return MediaItem(
                relativePath: url.lastPathComponent,
                title: title,
                kind: .video,
                stereo: .mono,
                pixelWidth: width,
                pixelHeight: height,
                spatialVideo: true
            )
        }
        if tracks.count >= 2 {
            var totalWidth = width
            var maxHeight = height
            if tracks.count > 1,
               let natural = try? await tracks[1].load(.naturalSize),
               let transform = try? await tracks[1].load(.preferredTransform) {
                let rect = CGRect(origin: .zero, size: natural).applying(transform)
                totalWidth += abs(rect.width)
                maxHeight = max(maxHeight, abs(rect.height))
            }
            return MediaItem(
                relativePath: url.lastPathComponent,
                title: title,
                kind: .video,
                stereo: .fullSBS,
                pixelWidth: totalWidth,
                pixelHeight: maxHeight,
                dualVideoTracks: true,
                note: .dualVideoTrack
            )
        }
        return MediaItem(
            relativePath: url.lastPathComponent,
            title: title,
            kind: .video,
            stereo: detectStereoMode(filename: title, pixelWidth: width, pixelHeight: height),
            pixelWidth: width,
            pixelHeight: height
        )
    }

    private static func makeImageItem(url: URL, title: String, directory: URL) -> MediaItem? {
        guard let source = CGImageSourceCreateWithURL(url as CFURL, nil) else { return nil }
        let count = CGImageSourceGetCount(source)
        let size = pixelSize(source: source, index: 0) ?? .zero
        let stereoHint = propertiesMentionStereo(source) || detectStereoMode(filename: title, pixelWidth: size.width, pixelHeight: size.height) != .mono
        if count >= 2,
           let left = uiImage(source, index: 0),
           let right = uiImage(source, index: 1),
           sameSize(left, right),
           (stereoHint || count == 2 && isHEIF(url)) {
            if let composed = composite(left: left, right: right) {
                let jpegURL = directory.appendingPathComponent("\(UUID().uuidString)-sbs.jpg")
                if let data = composed.jpegData(compressionQuality: 0.95) {
                    try? data.write(to: jpegURL)
                    try? FileManager.default.removeItem(at: url)
                    let pixel = CGSize(width: composed.size.width * composed.scale, height: composed.size.height * composed.scale)
                    return MediaItem(
                        relativePath: jpegURL.lastPathComponent,
                        title: title,
                        kind: .image,
                        stereo: .fullSBS,
                        pixelWidth: pixel.width,
                        pixelHeight: pixel.height,
                        note: .composedStereoPair
                    )
                }
            }
        }
        guard size.width > 0, size.height > 0 else { return nil }
        return MediaItem(
            relativePath: url.lastPathComponent,
            title: title,
            kind: .image,
            stereo: detectStereoMode(filename: title, pixelWidth: size.width, pixelHeight: size.height),
            pixelWidth: size.width,
            pixelHeight: size.height,
            note: propertiesMentionStereo(source) && count < 2 ? .spatialPrimaryOnly : .none
        )
    }

    private static func composite(left: UIImage, right: UIImage) -> UIImage? {
        let width = left.size.width + right.size.width
        let height = max(left.size.height, right.size.height)
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        let renderer = UIGraphicsImageRenderer(size: CGSize(width: width, height: height), format: format)
        return renderer.image { _ in
            left.draw(in: CGRect(x: 0, y: (height - left.size.height) / 2, width: left.size.width, height: left.size.height))
            right.draw(in: CGRect(x: left.size.width, y: (height - right.size.height) / 2, width: right.size.width, height: right.size.height))
        }
    }

    private static func uiImage(_ source: CGImageSource, index: Int) -> UIImage? {
        guard let cgImage = CGImageSourceCreateImageAtIndex(source, index, nil) else { return nil }
        return UIImage(cgImage: cgImage, scale: 1, orientation: orientation(source: source, index: index))
    }

    private static func orientation(source: CGImageSource, index: Int) -> UIImage.Orientation {
        guard let properties = CGImageSourceCopyPropertiesAtIndex(source, index, nil) as? [CFString: Any],
              let raw = number(properties[kCGImagePropertyOrientation]) else { return .up }
        switch Int(raw) {
        case 2: return .upMirrored
        case 3: return .down
        case 4: return .downMirrored
        case 5: return .leftMirrored
        case 6: return .right
        case 7: return .rightMirrored
        case 8: return .left
        default: return .up
        }
    }

    private static func pixelSize(source: CGImageSource, index: Int) -> CGSize? {
        guard let properties = CGImageSourceCopyPropertiesAtIndex(source, index, nil) as? [CFString: Any],
              let width = number(properties[kCGImagePropertyPixelWidth]),
              let height = number(properties[kCGImagePropertyPixelHeight]) else { return nil }
        let raw = Int(number(properties[kCGImagePropertyOrientation]) ?? 1)
        if [5, 6, 7, 8].contains(raw) {
            return CGSize(width: height, height: width)
        }
        return CGSize(width: width, height: height)
    }

    private static func propertiesMentionStereo(_ source: CGImageSource) -> Bool {
        let top = String(describing: CGImageSourceCopyProperties(source, nil)).lowercased()
        let first = String(describing: CGImageSourceCopyPropertiesAtIndex(source, 0, nil)).lowercased()
        return top.contains("stereo") || top.contains("spatial") || first.contains("stereo") || first.contains("spatial")
    }

    private static func sameSize(_ left: UIImage, _ right: UIImage) -> Bool {
        abs(left.size.width - right.size.width) < 2 && abs(left.size.height - right.size.height) < 2
    }

    private static func isHEIF(_ url: URL) -> Bool {
        let ext = url.pathExtension.lowercased()
        return ext == "heic" || ext == "heif"
    }

    private static func number(_ value: Any?) -> Double? {
        if let number = value as? NSNumber { return number.doubleValue }
        if let number = value as? Double { return number }
        if let number = value as? Int { return Double(number) }
        return nil
    }

    private static func safeName(_ name: String) -> String {
        let base = (name as NSString).lastPathComponent
        let cleaned = String(base.map { character in
            if character.isLetter || character.isNumber || ".-_".contains(character) { return character }
            return "_"
        })
        return cleaned.isEmpty ? "media" : cleaned
    }
}
