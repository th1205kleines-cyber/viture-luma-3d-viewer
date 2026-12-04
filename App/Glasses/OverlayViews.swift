import LumaCore
import SwiftUI

struct ChromeOverlay: View {
    @EnvironmentObject private var model: AppModel
    @ObservedObject var player: PlayerController
    var eyeSize: CGSize

    var body: some View {
        ZStack(alignment: .topLeading) {
            ForEach(OverlayLayout.chrome) { spec in
                control(spec)
                    .frame(width: spec.rect.width * eyeSize.width, height: spec.rect.height * eyeSize.height)
                    .position(x: spec.rect.midX * eyeSize.width, y: spec.rect.midY * eyeSize.height)
            }
        }
        .frame(width: eyeSize.width, height: eyeSize.height)
    }

    @ViewBuilder
    private func control(_ spec: ControlSpec) -> some View {
        let hovered = spec.rect.contains(model.cursor.point)
        if spec.id == .titleBar {
            Text(titleText)
                .font(.system(size: max(11, eyeSize.height * 0.032), weight: .semibold, design: .rounded))
                .foregroundStyle(Palette.text)
                .lineLimit(1)
                .minimumScaleFactor(0.6)
                .padding(.horizontal, 10)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        } else if spec.id == .seek {
            seekBar
                .padding(.horizontal, 4)
                .background(capsule(hovered))
        } else {
            VStack(spacing: 1) {
                Image(systemName: symbol(for: spec))
                    .font(.system(size: max(12, eyeSize.height * 0.034), weight: .semibold))
                if spec.id == .stereo {
                    Text(model.preferences.currentItem?.stereo.titleJa ?? "")
                        .font(.system(size: max(9, eyeSize.height * 0.02), weight: .medium, design: .rounded))
                        .lineLimit(1)
                        .minimumScaleFactor(0.6)
                }
            }
            .foregroundStyle(active(spec) ? Palette.accent : Palette.text)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(capsule(hovered || active(spec)))
        }
    }

    private var seekBar: some View {
        GeometryReader { proxy in
            let progress = player.duration > 0 ? min(1, max(0, player.currentTime / player.duration)) : 0
            ZStack(alignment: .leading) {
                Capsule().fill(Color.white.opacity(0.28))
                Capsule()
                    .fill(Palette.accent)
                    .frame(width: max(4, proxy.size.width * progress))
            }
        }
        .frame(height: max(6, eyeSize.height * 0.012))
    }

    private var titleText: String {
        let item = model.preferences.currentItem
        let name = item?.title ?? "Luma 3D"
        let mode = item?.stereo.titleJa ?? "2D"
        let count = model.preferences.items.count
        let index = count == 0 ? 0 : model.preferences.currentIndex + 1
        var text = "\(name)  ·  \(mode)"
        if count > 0 { text += "  ·  \(index)/\(count)" }
        if item?.note == .spatialPrimaryOnly { text += "  ·  主視点" }
        if model.outputPixels.width > 0 {
            text += "  ·  \(Int(model.outputPixels.width))×\(Int(model.outputPixels.height))"
        }
        return text
    }

    private func symbol(for spec: ControlSpec) -> String {
        switch spec.id {
        case .playPause:
            return player.isPlaying ? "pause.fill" : "play.fill"
        case .loopOne:
            return model.preferences.loopOne ? "repeat.1" : "repeat"
        default:
            return spec.symbol
        }
    }

    private func active(_ spec: ControlSpec) -> Bool {
        switch spec.id {
        case .loopOne: return model.preferences.loopOne
        default: return false
        }
    }

    private func capsule(_ on: Bool) -> some View {
        RoundedRectangle(cornerRadius: 10, style: .continuous)
            .fill(Color.black.opacity(on ? 0.62 : 0.4))
            .overlay(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .strokeBorder(on ? Palette.accent.opacity(0.8) : Color.white.opacity(0.16), lineWidth: 1)
            )
    }
}

struct MenuOverlay: View {
    @EnvironmentObject private var model: AppModel
    var eyeSize: CGSize

    private var rows: [ControlSpec] {
        OverlayLayout.menu.sorted { lhs, rhs in
            if abs(lhs.rect.y - rhs.rect.y) > 0.001 { return lhs.rect.y < rhs.rect.y }
            return lhs.rect.x < rhs.rect.x
        }
    }

    var body: some View {
        ZStack(alignment: .topLeading) {
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .fill(Color.black.opacity(0.72))
                .overlay(
                    RoundedRectangle(cornerRadius: 18, style: .continuous)
                        .strokeBorder(Color.white.opacity(0.16), lineWidth: 1)
                )
                .frame(width: OverlayLayout.menuPanel.width * eyeSize.width, height: OverlayLayout.menuPanel.height * eyeSize.height)
                .position(
                    x: OverlayLayout.menuPanel.midX * eyeSize.width,
                    y: OverlayLayout.menuPanel.midY * eyeSize.height
                )
            ForEach(rows) { spec in
                row(spec)
                    .frame(width: spec.rect.width * eyeSize.width, height: spec.rect.height * eyeSize.height)
                    .position(x: spec.rect.midX * eyeSize.width, y: spec.rect.midY * eyeSize.height)
            }
        }
        .frame(width: eyeSize.width, height: eyeSize.height)
    }

    @ViewBuilder
    private func row(_ spec: ControlSpec) -> some View {
        let hovered = spec.rect.contains(model.cursor.point)
        HStack(spacing: 8) {
            Image(systemName: spec.symbol)
            Text(label(spec))
                .lineLimit(1)
                .minimumScaleFactor(0.6)
            Spacer(minLength: 0)
            Text(detail(spec))
                .foregroundStyle(Palette.accent)
                .lineLimit(1)
        }
        .font(.system(size: max(11, eyeSize.height * 0.028), weight: .medium, design: .rounded))
        .foregroundStyle(Palette.text)
        .padding(.horizontal, 12)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill(Color.white.opacity(hovered ? 0.16 : 0.06))
        )
    }

    private func label(_ spec: ControlSpec) -> String {
        switch spec.id {
        case .convergenceMinus: return "手前へ"
        case .convergencePlus: return "奥へ"
        default: return spec.title
        }
    }

    private func detail(_ spec: ControlSpec) -> String {
        switch spec.id {
        case .stereo:
            return model.preferences.currentItem?.stereo.titleJa ?? ""
        case .swapEyes:
            return model.preferences.swapEyes ? "入替" : "オフ"
        case .convergenceMinus, .convergencePlus:
            return String(format: "%+.0f", model.preferences.convergence * 100)
        case .brightnessMinus, .brightnessPlus:
            return "\(Int(model.preferences.brightness * 100))%"
        case .shuffle:
            return model.preferences.shuffle ? "オン" : "オフ"
        case .repeatAll:
            return model.preferences.repeatAll ? "オン" : "オフ"
        case .durationMinus, .durationPlus:
            return "\(Int(model.preferences.imageDuration))秒"
        case .zoomReset:
            return String(format: "%.1f×", model.zoom)
        default:
            return ""
        }
    }
}
