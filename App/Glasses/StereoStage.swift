import AVFoundation
import LumaCore
import SwiftUI
import UIKit

struct GlassesRootView: View {
    @EnvironmentObject private var model: AppModel

    var body: some View {
        GeometryReader { proxy in
            StereoStage(player: model.player, size: proxy.size, showsCursor: true)
        }
        .background(Color.black)
        .ignoresSafeArea()
    }
}

struct StereoStage: View {
    @EnvironmentObject private var model: AppModel
    @ObservedObject var player: PlayerController
    var size: CGSize
    var showsCursor: Bool

    var body: some View {
        let frame = model.layout(for: size)
        ZStack(alignment: .topLeading) {
            Color.black
            if size.width > 2, size.height > 2 {
                EyePane(frame: frame.left, player: player, showsCursor: showsCursor)
                EyePane(frame: frame.right, player: player, showsCursor: showsCursor)
                    .offset(x: frame.right.viewport.x)
            }
        }
        .frame(width: max(size.width, 1), height: max(size.height, 1))
        .clipped()
    }
}

private struct EyePane: View {
    @EnvironmentObject private var model: AppModel
    @ObservedObject var player: PlayerController
    var frame: EyeFrame
    var showsCursor: Bool

    private var eyeSize: CGSize {
        CGSize(width: frame.viewport.width, height: frame.viewport.height)
    }

    var body: some View {
        ZStack(alignment: .topLeading) {
            Color.black
            media
            Color.black.opacity(1 - model.preferences.brightness)
                .allowsHitTesting(false)
            if model.chromeVisible {
                ChromeOverlay(eyeSize: eyeSize, player: player)
            }
            if model.menuVisible {
                MenuOverlay(eyeSize: eyeSize)
            }
            if showsCursor {
                CursorDot()
                    .position(x: model.cursor.x * eyeSize.width, y: model.cursor.y * eyeSize.height)
            }
        }
        .frame(width: eyeSize.width, height: eyeSize.height)
        .clipped()
    }

    @ViewBuilder
    private var media: some View {
        switch player.phase {
        case .video:
            PlayerCropView(player: player.avPlayer, mediaFrame: cgRect(frame.mediaFrame))
                .frame(width: eyeSize.width, height: eyeSize.height)
        case .image:
            if let image = player.still {
                stretched(image)
            }
        case .gif:
            if let image = player.gifFrame {
                stretched(image)
            }
        case .loading:
            VStack(spacing: 8) {
                ProgressView().tint(.white)
                Text(loadingText)
                    .font(.system(size: labelSize, weight: .medium, design: .rounded))
                    .foregroundStyle(Palette.text)
                    .multilineTextAlignment(.center)
            }
            .frame(width: eyeSize.width, height: eyeSize.height)
        case .failed:
            Text(player.statusText ?? "再生できません")
                .font(.system(size: labelSize, weight: .medium, design: .rounded))
                .foregroundStyle(Palette.text)
                .frame(width: eyeSize.width, height: eyeSize.height)
        case .empty:
            Text("メディアがありません")
                .font(.system(size: labelSize, weight: .medium, design: .rounded))
                .foregroundStyle(Palette.secondary)
                .frame(width: eyeSize.width, height: eyeSize.height)
        }
    }

    private func stretched(_ image: UIImage) -> some View {
        Image(uiImage: image)
            .resizable()
            .frame(width: frame.mediaFrame.width, height: frame.mediaFrame.height)
            .position(x: frame.mediaFrame.midX, y: frame.mediaFrame.midY)
    }

    private var loadingText: String {
        if let progress = model.conversionProgress {
            return "空間ビデオを変換中 \(Int(progress * 100))%"
        }
        return player.statusText ?? "読み込み中"
    }

    private var labelSize: CGFloat { max(12, eyeSize.height * 0.04) }
}

private struct CursorDot: View {
    var body: some View {
        ZStack {
            Circle().strokeBorder(Color.white.opacity(0.95), lineWidth: 2)
            Circle().fill(Color.white).frame(width: 4, height: 4)
        }
        .frame(width: 22, height: 22)
        .shadow(color: .black.opacity(0.6), radius: 3, y: 1)
    }
}

private struct PlayerCropView: UIViewRepresentable {
    let player: AVPlayer
    let mediaFrame: CGRect

    func makeUIView(context: Context) -> PlayerContainer {
        let view = PlayerContainer()
        view.update(player: player, mediaFrame: mediaFrame)
        return view
    }

    func updateUIView(_ uiView: PlayerContainer, context: Context) {
        uiView.update(player: player, mediaFrame: mediaFrame)
    }
}

final class PlayerContainer: UIView {
    let playerLayer = AVPlayerLayer()

    override init(frame: CGRect) {
        super.init(frame: frame)
        clipsToBounds = true
        backgroundColor = .black
        playerLayer.videoGravity = .resize
        layer.addSublayer(playerLayer)
    }

    required init?(coder: NSCoder) { nil }

    func update(player: AVPlayer, mediaFrame: CGRect) {
        if playerLayer.player !== player {
            playerLayer.player = player
        }
        playerLayer.frame = mediaFrame
    }
}
