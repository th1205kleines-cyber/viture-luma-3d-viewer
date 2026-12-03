import LumaCore
import SwiftUI

enum Palette {
    static let background = Color(red: 0.031, green: 0.039, blue: 0.047)
    static let card = Color.white.opacity(0.06)
    static let stroke = Color.white.opacity(0.14)
    static let text = Color.white.opacity(0.94)
    static let secondary = Color.white.opacity(0.62)
    static let accent = Color(red: 0.45, green: 0.93, blue: 0.76)
    static let danger = Color(red: 1.0, green: 0.48, blue: 0.42)
}

func cgRect(_ rect: LRect) -> CGRect {
    CGRect(x: rect.x, y: rect.y, width: rect.width, height: rect.height)
}

func cgSize(_ size: LSize) -> CGSize {
    CGSize(width: size.width, height: size.height)
}
