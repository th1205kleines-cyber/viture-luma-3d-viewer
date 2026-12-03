import SwiftUI

struct PhoneRootView: View {
    @EnvironmentObject private var model: AppModel

    var body: some View {
        Group {
            if model.glassesConnected && !model.showLibrary {
                TrackpadView()
            } else {
                LibraryView()
            }
        }
        .preferredColorScheme(.dark)
        .background(Palette.background)
        .sheet(isPresented: $model.showGuide, onDismiss: { model.markGuideSeen() }) {
            GuideView()
                .environmentObject(model)
        }
        .sheet(isPresented: $model.showPhotoPicker) {
            PhotoLibraryPicker { urls in
                model.showPhotoPicker = false
                model.addFiles(urls)
            }
            .ignoresSafeArea()
        }
        .sheet(isPresented: $model.showFilePicker) {
            DocumentImporter { urls in
                model.showFilePicker = false
                model.addFiles(urls)
            }
            .ignoresSafeArea()
        }
    }
}

struct GuideView: View {
    @EnvironmentObject private var model: AppModel

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    Text("USB-C で VITURE Luma を iPhone に接続し、グラスの R1 を長押しして 3D モードにします。アプリは外部画面の左半分を左目、右半分を右目として描きます。")
                    Text("接続中の iPhone 画面は暗いトラックパッドです。映像とボタンはグラス側に出ます。")
                    VStack(alignment: .leading, spacing: 8) {
                        guideRow("一本指", "カーソルを動かす")
                        guideRow("タップ", "決定。操作バーが隠れているときは表示")
                        guideRow("ダブルタップ", "再生 / 一時停止")
                        guideRow("長押し", "メニュー")
                        guideRow("二本指ドラッグ", "シーク")
                        guideRow("二本指フリック", "左または下で次へ、右または上で前へ")
                        guideRow("ピンチ", "ズーム")
                    }
                    Text("フルSBS、ハーフSBS、上下、2D に切り替えられます。奥行きをプラスにすると映像は奥へ下がります。")
                        .foregroundStyle(Palette.secondary)
                }
                .font(.system(.body, design: .rounded))
                .foregroundStyle(Palette.text)
                .padding(20)
            }
            .background(Palette.background)
            .navigationTitle("使い方")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("はじめる") { model.showGuide = false }
                }
            }
        }
        .presentationDetents([.medium, .large])
    }

    private func guideRow(_ gesture: String, _ detail: String) -> some View {
        HStack(alignment: .firstTextBaseline) {
            Text(gesture).frame(width: 132, alignment: .leading).foregroundStyle(Palette.accent)
            Text(detail)
        }
        .font(.system(.subheadline, design: .rounded))
    }
}
