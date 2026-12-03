import AVFoundation
import CoreMedia

enum DualTrackBuilder {
    /// Builds a side-by-side player item when a file has two separate video tracks.
    static func playerItem(for url: URL) async -> (item: AVPlayerItem, size: CGSize)? {
        let asset = AVURLAsset(url: url)
        guard let tracks = try? await asset.loadTracks(withMediaType: .video), tracks.count >= 2 else {
            return nil
        }
        let left = tracks[0]
        let right = tracks[1]
        guard let leftSize = try? await orientedSize(of: left),
              let rightSize = try? await orientedSize(of: right),
              let leftNatural = try? await left.load(.naturalSize),
              let rightNatural = try? await right.load(.naturalSize),
              let leftTransform = try? await left.load(.preferredTransform),
              let rightTransform = try? await right.load(.preferredTransform),
              let duration = try? await asset.load(.duration) else {
            return nil
        }

        let height = even(max(leftSize.height, rightSize.height))
        let leftWidth = even(leftSize.width)
        let width = even(leftWidth + rightSize.width)
        guard width > 2, height > 2 else { return nil }

        let composition = AVMutableComposition()
        guard let compLeft = composition.addMutableTrack(withMediaType: .video, preferredTrackID: kCMPersistentTrackID_Invalid),
              let compRight = composition.addMutableTrack(withMediaType: .video, preferredTrackID: kCMPersistentTrackID_Invalid) else {
            return nil
        }
        let range = CMTimeRange(start: .zero, duration: duration)
        do {
            try compLeft.insertTimeRange(range, of: left, at: .zero)
            try compRight.insertTimeRange(range, of: right, at: .zero)
            if let audio = try await asset.loadTracks(withMediaType: .audio).first,
               let compAudio = composition.addMutableTrack(withMediaType: .audio, preferredTrackID: kCMPersistentTrackID_Invalid) {
                try compAudio.insertTimeRange(range, of: audio, at: .zero)
            }
        } catch {
            return nil
        }

        let instruction = AVMutableVideoCompositionInstruction()
        instruction.timeRange = range
        let leftLayer = AVMutableVideoCompositionLayerInstruction(assetTrack: compLeft)
        leftLayer.setTransform(placement(natural: leftNatural, preferred: leftTransform, translateX: 0), at: .zero)
        let rightLayer = AVMutableVideoCompositionLayerInstruction(assetTrack: compRight)
        rightLayer.setTransform(placement(natural: rightNatural, preferred: rightTransform, translateX: leftWidth), at: .zero)
        instruction.layerInstructions = [leftLayer, rightLayer]

        let videoComposition = AVMutableVideoComposition()
        videoComposition.instructions = [instruction]
        videoComposition.renderSize = CGSize(width: width, height: height)
        let fps = (try? await left.load(.nominalFrameRate)) ?? 30
        let scale = max(1, Int32(fps.rounded()))
        videoComposition.frameDuration = CMTime(value: 1, timescale: scale)

        let item = AVPlayerItem(asset: composition)
        item.videoComposition = videoComposition
        return (item, CGSize(width: width, height: height))
    }

    private static func orientedSize(of track: AVAssetTrack) async throws -> CGSize {
        let natural = try await track.load(.naturalSize)
        let transform = try await track.load(.preferredTransform)
        let rect = CGRect(origin: .zero, size: natural).applying(transform)
        return CGSize(width: abs(rect.width), height: abs(rect.height))
    }

    private static func placement(natural: CGSize, preferred: CGAffineTransform, translateX: CGFloat) -> CGAffineTransform {
        let rect = CGRect(origin: .zero, size: natural).applying(preferred)
        return preferred.concatenating(CGAffineTransform(translationX: -rect.origin.x + translateX, y: -rect.origin.y))
    }

    private static func even(_ value: CGFloat) -> CGFloat {
        floor(value / 2) * 2
    }
}
