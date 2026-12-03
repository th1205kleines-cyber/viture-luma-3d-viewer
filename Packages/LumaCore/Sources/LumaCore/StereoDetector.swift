import Foundation

public func detectStereoMode(filename: String, pixelWidth: Double, pixelHeight: Double) -> StereoMode {
    let folded = filename.lowercased()
    let compact = folded
        .replacingOccurrences(of: "-", with: "")
        .replacingOccurrences(of: "_", with: "")
        .replacingOccurrences(of: " ", with: "")
    let tokens = folded
        .replacingOccurrences(of: "-", with: " ")
        .replacingOccurrences(of: "_", with: " ")
        .replacingOccurrences(of: ".", with: " ")
        .split(separator: " ")
        .map(String.init)

    if compact.contains("fullsbs") || tokens.contains("fsbs") {
        return .fullSBS
    }
    if compact.contains("halfsbs") || tokens.contains("hsbs") {
        return .halfSBS
    }
    if compact.contains("fullou") || compact.contains("fulltb") || tokens.contains("fullou") {
        return .fullOverUnder
    }
    if tokens.contains("ou") || tokens.contains("tb")
        || (tokens.contains("over") && tokens.contains("under"))
        || (tokens.contains("top") && tokens.contains("bottom"))
        || compact.contains("overunder") || compact.contains("topbottom") {
        return .overUnder
    }

    let aspect = pixelHeight > 0 ? pixelWidth / pixelHeight : 0
    let namedSBS = tokens.contains("sbs") || compact.contains("sbs")
    if namedSBS {
        return aspect >= 2.4 ? .fullSBS : .halfSBS
    }
    if aspect >= 2.9 {
        return .fullSBS
    }
    return .mono
}
