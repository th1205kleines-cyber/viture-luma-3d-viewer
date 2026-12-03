import Foundation

/// How a source frame is packed, before it is drawn into the glasses' left and right halves.
public enum StereoMode: String, Codable, CaseIterable, Sendable {
    case fullSBS
    case halfSBS
    case overUnder
    case fullOverUnder
    case mono

    public var titleJa: String {
        switch self {
        case .fullSBS: return "フルSBS"
        case .halfSBS: return "ハーフSBS"
        case .overUnder: return "上下"
        case .fullOverUnder: return "上下フル"
        case .mono: return "2D"
        }
    }

    public func cycled() -> StereoMode {
        let all = Self.allCases
        guard let index = all.firstIndex(of: self) else { return .fullSBS }
        return all[(index + 1) % all.count]
    }
}

public enum MediaKind: String, Codable, Equatable, Sendable {
    case video
    case image
    case gif
}

public enum MediaNote: String, Codable, Equatable, Sendable {
    case none
    case spatialPrimaryOnly
    case composedStereoPair
    case dualVideoTrack
    case spatialConverted
}

/// VITURE Luma in 3D mode splits whatever framebuffer it receives down the middle.
/// A wide mode (about 3840×1080) is full SBS. A 16:9 mode is still split left/right.
public func outputModeLabel(pixelWidth: Double, pixelHeight: Double) -> String {
    guard pixelWidth > 0, pixelHeight > 0 else { return "出力サイズ不明" }
    if pixelWidth / pixelHeight >= 2.5 {
        return "フル幅SBS出力"
    }
    return "左右分割出力"
}
