import ImageIO
import UIKit
import UniformTypeIdentifiers
import LumaCore

struct DecodedGIF {
    var frames: [UIImage]
    var timeline: GIFTimeline
    var size: CGSize
}

enum GIFDecoder {
    static func decode(url: URL, limit: Int = 240) -> DecodedGIF? {
        guard let source = CGImageSourceCreateWithURL(url as CFURL, nil) else { return nil }
        let count = CGImageSourceGetCount(source)
        guard count > 1 else { return nil }
        let step = max(1, Int(ceil(Double(count) / Double(max(limit, 1)))))
        var images: [UIImage] = []
        var delays: [Double] = []
        var size = CGSize.zero
        var index = 0
        while index < count {
            defer { index += step }
            guard let cgImage = CGImageSourceCreateImageAtIndex(source, index, nil) else { continue }
            let frame = UIImage(cgImage: cgImage, scale: 1, orientation: .up)
            if size == .zero {
                size = CGSize(width: cgImage.width, height: cgImage.height)
            }
            var delay = 0.1
            if let properties = CGImageSourceCopyPropertiesAtIndex(source, index, nil) as? [CFString: Any],
               let gif = properties[kCGImagePropertyGIFDictionary] as? [CFString: Any] {
                if let unclamped = gif[kCGImagePropertyGIFUnclampedDelayTime] as? Double, unclamped > 0 {
                    delay = unclamped
                } else if let clamped = gif[kCGImagePropertyGIFDelayTime] as? Double, clamped > 0 {
                    delay = clamped
                }
            }
            if step > 1 { delay *= Double(step) }
            images.append(frame)
            delays.append(delay)
        }
        guard !images.isEmpty else { return nil }
        return DecodedGIF(frames: images, timeline: GIFTimeline(rawDelays: delays), size: size)
    }

    static func isGIF(_ url: URL) -> Bool {
        if url.pathExtension.lowercased() == "gif" { return true }
        guard let source = CGImageSourceCreateWithURL(url as CFURL, nil),
              let type = CGImageSourceGetType(source) as String? else { return false }
        return UTType(type)?.conforms(to: .gif) == true
    }
}
