import LumaCore
import SwiftUI

struct LibraryView: View {
    @EnvironmentObject private var model: AppModel
    @State private var editing = false

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    status
                    preview
                    transport
                    if let banner = model.banner {
                        Text(banner)
                            .font(.system(.footnote, design: .rounded))
                            .foregroundStyle(Palette.accent)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    importButtons
                    playlist
                    settings
                }
                .padding(.horizontal, 16)
                .padding(.bottom, 28)
            }
            .background(Palette.background)
            .navigationTitle("Luma 立体ビューア")
            .navigationBarTitleDisplayMode(.large)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("使い方") { model.showGuide = true }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button(editing ? "完了" : "並べ替え") { editing.toggle() }
                        .disabled(model.preferences.items.isEmpty)
                }
            }
        }
    }

    private var status: some View {
        HStack(spacing: 8) {
            Circle()
                .fill(model.glassesConnected ? Palette.accent : Palette.secondary)
                .frame(width: 8, height: 8)
            VStack(alignment: .leading, spacing: 2) {
                Text(model.glassesConnected ? "グラス接続中" : "グラス未接続 · iPhone でプレビュー")
                    .font(.system(.subheadline, design: .rounded).weight(.semibold))
                if model.glassesConnected && model.outputPixels.width > 0 {
                    Text("\(Int(model.outputPixels.width))×\(Int(model.outputPixels.height)) · \(outputModeLabel(pixelWidth: model.outputPixels.width, pixelHeight: model.outputPixels.height))")
                        .font(.system(.caption, design: .rounded))
                        .foregroundStyle(Palette.secondary)
                } else {
                    Text("Luma の R1 を長押しすると 3D モードです")
                        .font(.system(.caption, design: .rounded))
                        .foregroundStyle(Palette.secondary)
                }
            }
            Spacer()
            if model.glassesConnected {
                Button("トラックパッド") { model.showLibrary = false }
                    .font(.system(.footnote, design: .rounded).weight(.semibold))
                    .foregroundStyle(Palette.background)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 6)
                    .background(Palette.accent, in: Capsule())
            }
        }
        .foregroundStyle(Palette.text)
        .padding(12)
        .background(Palette.card, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
    }

    private var preview: some View {
        Color.clear
            .aspectRatio(3840.0 / 1080.0, contentMode: .fit)
            .overlay {
                GeometryReader { proxy in
                    StereoStage(
                        player: model.player,
                        size: proxy.size,
                        showsCursor: false
                    )
                }
            }
            .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .strokeBorder(Palette.stroke, lineWidth: 1)
            )
            .accessibilityLabel("プレビュー")
    }

    private var transport: some View {
        VStack(spacing: 10) {
            HStack(spacing: 18) {
                transportButton("backward.fill", "前へ") { model.perform(.previous) }
                transportButton(model.player.isPlaying ? "pause.fill" : "play.fill", model.player.isPlaying ? "一時停止" : "再生") {
                    model.perform(.playPause)
                }
                transportButton("forward.fill", "次へ") { model.perform(.next) }
                transportButton(model.preferences.loopOne ? "repeat.1" : "repeat", "ループ") {
                    model.perform(.loopOne)
                }
            }
            .foregroundStyle(Palette.text)
            Slider(
                value: Binding(
                    get: { model.player.duration > 0 ? model.player.currentTime / model.player.duration : 0 },
                    set: { model.player.seek(toFraction: $0) }
                ),
                in: 0...1
            )
            .tint(Palette.accent)
            .disabled(model.player.phase != .video && model.player.phase != .gif)
            HStack {
                Text(timeLabel(model.player.currentTime))
                Spacer()
                Text(model.preferences.currentItem?.stereo.titleJa ?? "2D")
                Spacer()
                Text(timeLabel(model.player.duration))
            }
            .font(.system(.caption, design: .rounded).monospacedDigit())
            .foregroundStyle(Palette.secondary)
        }
    }

    private var importButtons: some View {
        HStack(spacing: 10) {
            Button {
                model.showPhotoPicker = true
            } label: {
                label("写真から追加", systemImage: "photo.on.rectangle")
            }
            Button {
                model.showFilePicker = true
            } label: {
                label("ファイルから追加", systemImage: "folder")
            }
        }
        .buttonStyle(.plain)
    }

    private var playlist: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("再生リスト")
                .font(.system(.headline, design: .rounded))
                .foregroundStyle(Palette.text)
            if model.preferences.items.isEmpty {
                VStack(alignment: .leading, spacing: 6) {
                    Text("まだ何もありません")
                        .font(.system(.body, design: .rounded).weight(.semibold))
                    Text("SBS の動画、静止画、GIF を追加すると、ここに並びます。空間写真は左右の画像が入った HEIC を横並びにします。")
                        .font(.system(.footnote, design: .rounded))
                        .foregroundStyle(Palette.secondary)
                }
                .padding(14)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(Palette.card, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            } else {
                ForEach(Array(model.preferences.items.enumerated()), id: \.element.id) { index, item in
                    HStack(spacing: 8) {
                        VStack(alignment: .leading, spacing: 3) {
                            Text(item.title)
                                .lineLimit(1)
                                .foregroundStyle(Palette.text)
                            Text(subtitle(item))
                                .font(.system(.caption, design: .rounded))
                                .foregroundStyle(Palette.secondary)
                        }
                        Spacer(minLength: 8)
                        if editing {
                            Button {
                                model.move(from: IndexSet(integer: index), to: index - 1)
                            } label: {
                                Image(systemName: "chevron.up")
                            }
                            .disabled(index == 0)
                            Button {
                                model.move(from: IndexSet(integer: index), to: index + 2)
                            } label: {
                                Image(systemName: "chevron.down")
                            }
                            .disabled(index == model.preferences.items.count - 1)
                            Button(role: .destructive) {
                                model.delete(at: IndexSet(integer: index))
                            } label: {
                                Image(systemName: "trash")
                            }
                        } else if index == model.preferences.currentIndex {
                            Image(systemName: "eye")
                                .foregroundStyle(Palette.accent)
                        }
                    }
                    .padding(.horizontal, 12)
                    .padding(.vertical, 10)
                    .background(
                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                            .fill(index == model.preferences.currentIndex ? Color.white.opacity(0.08) : Palette.card)
                    )
                    .contentShape(Rectangle())
                    .onTapGesture { model.select(item.id) }
                }
            }
        }
    }

    private var settings: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("調整")
                .font(.system(.headline, design: .rounded))
                .foregroundStyle(Palette.text)
            sliderRow("奥行き", valueText: String(format: "%+.0f", model.preferences.convergence * 100)) {
                Slider(
                    value: Binding(get: { model.preferences.convergence }, set: { model.setConvergence($0) }),
                    in: -1...1
                )
            }
            sliderRow("明るさ", valueText: "\(Int(model.preferences.brightness * 100))%") {
                Slider(
                    value: Binding(get: { model.preferences.brightness }, set: { model.setBrightness($0) }),
                    in: ViewerTuning.minBrightness...1
                )
            }
            sliderRow("静止画の秒数", valueText: "\(Int(model.preferences.imageDuration))秒") {
                Slider(
                    value: Binding(get: { model.preferences.imageDuration }, set: { model.setImageDuration($0) }),
                    in: ViewerTuning.minImageDuration...ViewerTuning.maxImageDuration,
                    step: 1
                )
            }
            Toggle("左右を入れ替える", isOn: Binding(
                get: { model.preferences.swapEyes },
                set: { newValue in
                    if newValue != model.preferences.swapEyes { model.perform(.swapEyes) }
                }
            ))
            Toggle("この項目を繰り返す", isOn: Binding(
                get: { model.preferences.loopOne },
                set: { newValue in
                    if newValue != model.preferences.loopOne { model.perform(.loopOne) }
                }
            ))
            Toggle("リストをリピート", isOn: Binding(
                get: { model.preferences.repeatAll },
                set: { newValue in
                    if newValue != model.preferences.repeatAll { model.perform(.repeatAll) }
                }
            ))
            Toggle("シャッフル", isOn: Binding(
                get: { model.preferences.shuffle },
                set: { newValue in
                    if newValue != model.preferences.shuffle { model.perform(.shuffle) }
                }
            ))
            Button("立体方式を切り替え") { model.perform(.stereo) }
                .font(.system(.body, design: .rounded).weight(.semibold))
                .foregroundStyle(Palette.accent)
        }
        .tint(Palette.accent)
        .foregroundStyle(Palette.text)
        .padding(14)
        .background(Palette.card, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
    }

    private func sliderRow<Control: View>(_ title: String, valueText: String, @ViewBuilder control: () -> Control) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Text(title)
                Spacer()
                Text(valueText).foregroundStyle(Palette.secondary)
            }
            .font(.system(.subheadline, design: .rounded))
            control().tint(Palette.accent)
        }
    }

    private func transportButton(_ symbol: String, _ title: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(spacing: 4) {
                Image(systemName: symbol).font(.system(size: 20, weight: .semibold))
                Text(title).font(.system(size: 11, design: .rounded))
            }
            .frame(maxWidth: .infinity)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(title)
    }

    private func label(_ title: String, systemImage: String) -> some View {
        Label(title, systemImage: systemImage)
            .font(.system(.subheadline, design: .rounded).weight(.semibold))
            .foregroundStyle(Palette.background)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 12)
            .background(Palette.accent, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
    }

    private func subtitle(_ item: MediaItem) -> String {
        let kind: String
        switch item.kind {
        case .video: kind = "動画"
        case .image: kind = "静止画"
        case .gif: kind = "GIF"
        }
        var text = "\(kind) · \(item.stereo.titleJa)"
        if item.note == .spatialConverted { text += " · 空間ビデオから変換" }
        if item.note == .spatialPrimaryOnly { text += " · 主視点のみ" }
        if item.note == .composedStereoPair { text += " · 左右を結合" }
        if item.spatialVideo { text += " · 変換待ち" }
        return text
    }

    private func timeLabel(_ seconds: Double) -> String {
        guard seconds.isFinite, seconds > 0 else { return "0:00" }
        let total = Int(seconds.rounded())
        return String(format: "%d:%02d", total / 60, total % 60)
    }
}
