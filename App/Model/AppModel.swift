import AVFoundation
import Combine
import LumaCore
import UIKit

@MainActor
final class AppModel: ObservableObject {
    static let shared = AppModel()

    @Published var preferences = ViewerPreferences.empty
    @Published var glassesConnected = false
    @Published var showLibrary = true
    @Published var outputPixels = LSize.zero
    @Published var screenScale = 1.0
    @Published var chromeVisible = false
    @Published var menuVisible = false
    @Published var cursor = CursorState.center
    @Published var zoom = 1.0
    @Published var conversionProgress: Double?
    @Published var banner: String?
    @Published var showGuide = false
    @Published var showPhotoPicker = false
    @Published var showFilePicker = false

    let player = PlayerController()

    private var reducer = TrackpadReducer()
    private var chromeGeneration = 0
    private var bannerGeneration = 0
    private var consecutiveFailures = 0
    private var started = false
    private var conversionTask: Task<Void, Never>?
    private var cancellables: Set<AnyCancellable> = []
    private let clickHaptic = UIImpactFeedbackGenerator(style: .light)
    private let menuHaptic = UIImpactFeedbackGenerator(style: .medium)

    private init() {}

    var mediaDirectory: URL {
        let documents = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
        return documents.appendingPathComponent("Media", isDirectory: true)
    }

    private var stateURL: URL {
        let support = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        return support.appendingPathComponent("viewer-state.json")
    }

    func start() {
        guard !started else { return }
        started = true
        let session = AVAudioSession.sharedInstance()
        try? session.setCategory(.playback, mode: .moviePlayback)
        try? session.setActive(true)
        try? FileManager.default.createDirectory(at: mediaDirectory, withIntermediateDirectories: true)
        try? FileManager.default.createDirectory(at: stateURL.deletingLastPathComponent(), withIntermediateDirectories: true)
        load()
        save()
        clickHaptic.prepare()
        menuHaptic.prepare()
        player.onNaturalEnd = { [weak self] in self?.handleNaturalEnd() }
        player.onGIFLoop = { [weak self] in self?.handleGIFLoop() }
        player.onFailed = { [weak self] message in self?.handleFailure(message) }
        player.$isPlaying.sink { [weak self] _ in
            self?.refreshIdleTimer()
        }.store(in: &cancellables)
        if preferences.currentItem != nil {
            loadCurrent(autoplay: false)
        }
        if !preferences.didSeeGuide {
            showGuide = true
        }
    }

    func setGlassesConnected(_ connected: Bool, screen: UIScreen?) {
        let wasConnected = glassesConnected
        glassesConnected = connected
        if let screen, connected {
            outputPixels = LSize(width: Double(screen.nativeBounds.width), height: Double(screen.nativeBounds.height))
            screenScale = Double(screen.scale)
        }
        if connected && !wasConnected {
            showLibrary = false
            revealChrome()
        }
        if !connected {
            showLibrary = true
            outputPixels = .zero
        }
        refreshIdleTimer()
    }

    func layout(for size: CGSize) -> StereoFrame {
        let item = preferences.currentItem
        let source: LSize
        if let presentation = player.presentationSize, presentation.width > 0, presentation.height > 0 {
            source = LSize(width: Double(presentation.width), height: Double(presentation.height))
        } else if let item, item.pixelWidth > 0, item.pixelHeight > 0 {
            source = LSize(width: item.pixelWidth, height: item.pixelHeight)
        } else {
            source = LSize(width: 1920, height: 1080)
        }
        return FrameLayout.make(LayoutParameters(
            canvas: LSize(width: size.width, height: size.height),
            source: source,
            mode: item?.stereo ?? .mono,
            swapEyes: preferences.swapEyes,
            convergence: preferences.convergence,
            zoom: zoom
        ))
    }

    func handleTrackpad(_ event: TrackpadEvent) {
        for command in reducer.handle(event) {
            switch command {
            case let .cursor(state):
                cursor = state
            case let .click(point):
                cursor = CursorState(x: point.x, y: point.y)
                clickHaptic.impactOccurred()
                let context: ClickContext = menuVisible ? .menuVisible : (chromeVisible ? .chromeVisible : .chromeHidden)
                switch resolveClick(point: point, context: context) {
                case .showChrome:
                    revealChrome()
                case .hideChrome:
                    chromeVisible = false
                case .consume:
                    revealChrome()
                case let .activate(id):
                    perform(id, at: point)
                }
            case .playPause:
                player.togglePlay()
                revealChrome()
            case let .seekFractionDelta(delta):
                player.seek(byFraction: delta)
                revealChrome()
            case .next:
                step(1)
            case .previous:
                step(-1)
            case let .zoom(value):
                zoom = value
            case .toggleMenu:
                menuHaptic.impactOccurred()
                menuVisible.toggle()
                if menuVisible { revealChrome() }
            }
        }
    }

    func perform(_ id: ControlID, at point: LPoint? = nil) {
        revealChrome()
        switch id {
        case .playPause:
            player.togglePlay()
        case .previous:
            step(-1)
        case .next:
            step(1)
        case .seek:
            let fraction = seekFraction(at: point ?? cursor.point, seekRect: OverlayLayout.seekRect)
            player.seek(toFraction: fraction)
        case .loopOne:
            preferences.loopOne.toggle()
            save()
        case .stereo:
            cycleStereo()
        case .openMenu:
            menuVisible = true
        case .swapEyes:
            preferences.swapEyes.toggle()
            save()
        case .convergenceMinus:
            preferences.convergence = stepped(preferences.convergence, delta: -ViewerTuning.convergenceStep, min: -1, max: 1)
            save()
        case .convergencePlus:
            preferences.convergence = stepped(preferences.convergence, delta: ViewerTuning.convergenceStep, min: -1, max: 1)
            save()
        case .brightnessMinus:
            preferences.brightness = stepped(preferences.brightness, delta: -ViewerTuning.brightnessStep, min: ViewerTuning.minBrightness, max: 1)
            save()
        case .brightnessPlus:
            preferences.brightness = stepped(preferences.brightness, delta: ViewerTuning.brightnessStep, min: ViewerTuning.minBrightness, max: 1)
            save()
        case .shuffle:
            var generator = SystemRandomNumberGenerator()
            preferences.setShuffle(!preferences.shuffle, rng: &generator)
            save()
        case .repeatAll:
            preferences.repeatAll.toggle()
            save()
        case .durationMinus:
            updateDuration(by: -ViewerTuning.imageDurationStep)
        case .durationPlus:
            updateDuration(by: ViewerTuning.imageDurationStep)
        case .zoomReset:
            zoom = 1
            reducer = TrackpadReducer(cursor: cursor, zoom: 1)
        case .closeMenu:
            menuVisible = false
        case .titleBar:
            break
        }
    }

    func select(_ id: UUID) {
        guard let index = preferences.items.firstIndex(where: { $0.id == id }) else { return }
        preferences.currentIndex = index
        consecutiveFailures = 0
        save()
        loadCurrent(autoplay: true)
    }

    func delete(at offsets: IndexSet) {
        for index in offsets.sorted().reversed() where preferences.items.indices.contains(index) {
            preferences.remove(id: preferences.items[index].id)
        }
        consecutiveFailures = 0
        save()
        loadCurrent(autoplay: player.isPlaying)
    }

    func move(from offsets: IndexSet, to offset: Int) {
        preferences.move(fromOffsets: offsets, toOffset: offset)
        save()
    }

    func addFiles(_ urls: [URL]) {
        guard !urls.isEmpty else { return }
        postBanner("読み込み中")
        let directory = mediaDirectory
        Task {
            let items = await MediaImporter.ingest(urls: urls, directory: directory)
            let wasEmpty = preferences.items.isEmpty
            for item in items {
                preferences.append(item)
            }
            if wasEmpty, !preferences.items.isEmpty {
                preferences.currentIndex = 0
            }
            save()
            if wasEmpty {
                loadCurrent(autoplay: false)
            }
            postBanner(items.isEmpty ? "読み込めるファイルがありませんでした" : "\(items.count)件を追加しました")
        }
    }

    func setConvergence(_ value: Double) {
        preferences.convergence = min(1, max(-1, value))
        save()
    }

    func setBrightness(_ value: Double) {
        preferences.brightness = min(1, max(ViewerTuning.minBrightness, value))
        save()
    }

    func setImageDuration(_ value: Double) {
        preferences.imageDuration = min(ViewerTuning.maxImageDuration, max(ViewerTuning.minImageDuration, value))
        player.updateImageDuration(preferences.imageDuration)
        save()
    }

    func markGuideSeen() {
        guard !preferences.didSeeGuide else { return }
        preferences.didSeeGuide = true
        save()
    }

    func bindingBrightness() -> Double {
        preferences.brightness
    }

    private func cycleStereo() {
        guard let index = preferences.items.indices.contains(preferences.currentIndex) ? preferences.currentIndex : nil else { return }
        preferences.items[index].stereo = preferences.items[index].stereo.cycled()
        save()
    }

    private func updateDuration(by delta: Double) {
        preferences.imageDuration = stepped(
            preferences.imageDuration,
            delta: delta,
            min: ViewerTuning.minImageDuration,
            max: ViewerTuning.maxImageDuration
        )
        player.updateImageDuration(preferences.imageDuration)
        save()
    }

    private func step(_ direction: Int) {
        guard let next = preferences.playhead().advanced(by: direction, reason: .manual) else { return }
        preferences.currentIndex = next
        consecutiveFailures = 0
        save()
        loadCurrent(autoplay: true)
        revealChrome()
    }

    private func handleNaturalEnd() {
        guard let item = preferences.currentItem else { return }
        guard let next = preferences.playhead().advanced(by: 1, reason: .natural) else {
            player.pause()
            return
        }
        if next == preferences.currentIndex && preferences.loopOne {
            if item.kind == .video { player.restart() }
            if item.kind == .image { player.replayImage() }
            return
        }
        preferences.currentIndex = next
        save()
        loadCurrent(autoplay: true)
    }

    private func handleGIFLoop() {
        guard !preferences.loopOne else { return }
        handleNaturalEnd()
    }

    private func handleFailure(_ message: String) {
        consecutiveFailures += 1
        postBanner(message)
        guard shouldSkipFailedItem(itemCount: preferences.items.count, consecutiveFailures: consecutiveFailures),
              let next = preferences.playhead().advanced(by: 1, reason: .manual),
              next != preferences.currentIndex else { return }
        preferences.currentIndex = next
        save()
        loadCurrent(autoplay: true)
    }

    func loadCurrent(autoplay: Bool) {
        conversionTask?.cancel()
        conversionProgress = nil
        zoom = 1
        reducer = TrackpadReducer(cursor: cursor, zoom: 1)
        guard let item = preferences.currentItem else {
            player.clear()
            return
        }
        let url = mediaDirectory.appendingPathComponent(item.relativePath)
        guard FileManager.default.fileExists(atPath: url.path) else {
            player.clear()
            postBanner("ファイルが見つかりません")
            return
        }
        if item.spatialVideo {
            convertSpatial(item, url: url, autoplay: autoplay)
            return
        }
        if item.dualVideoTracks, item.kind == .video {
            player.pause()
            player.phase = .loading
            let itemID = item.id
            Task {
                guard preferences.currentItem?.id == itemID else { return }
                if let built = await DualTrackBuilder.playerItem(for: url) {
                    guard preferences.currentItem?.id == itemID else { return }
                    player.load(item: built.item, presentation: built.size, autoplay: autoplay)
                    consecutiveFailures = 0
                } else if preferences.currentItem?.id == itemID {
                    player.loadFile(url, kind: .video, imageDuration: preferences.imageDuration, autoplay: autoplay)
                }
            }
            return
        }
        player.loadFile(url, kind: item.kind, imageDuration: preferences.imageDuration, autoplay: autoplay)
        consecutiveFailures = 0
    }

    private func convertSpatial(_ item: MediaItem, url: URL, autoplay: Bool) {
        player.pause()
        player.phase = .loading
        player.statusText = "空間ビデオをSBSに変換しています"
        conversionProgress = 0
        let destination = mediaDirectory.appendingPathComponent("\(item.id.uuidString)-sbs.mp4")
        conversionTask = Task {
            do {
                let size = try await SpatialConverter.convert(from: url, to: destination) { [weak self] value in
                    Task { @MainActor in self?.conversionProgress = value }
                }
                guard !Task.isCancelled else { return }
                if let index = preferences.items.firstIndex(where: { $0.id == item.id }) {
                    preferences.items[index].relativePath = destination.lastPathComponent
                    preferences.items[index].spatialVideo = false
                    preferences.items[index].stereo = .fullSBS
                    preferences.items[index].note = .spatialConverted
                    preferences.items[index].pixelWidth = Double(size.width)
                    preferences.items[index].pixelHeight = Double(size.height)
                    preferences.items[index].dualVideoTracks = false
                    try? FileManager.default.removeItem(at: url)
                    save()
                }
                conversionProgress = nil
                player.loadFile(destination, kind: .video, imageDuration: preferences.imageDuration, autoplay: autoplay)
                postBanner("空間ビデオをフルSBSに変換しました")
            } catch is CancellationError {
                conversionProgress = nil
                try? FileManager.default.removeItem(at: destination)
            } catch {
                conversionProgress = nil
                if let index = preferences.items.firstIndex(where: { $0.id == item.id }) {
                    preferences.items[index].spatialVideo = false
                    preferences.items[index].note = .spatialPrimaryOnly
                    preferences.items[index].stereo = .mono
                    save()
                }
                player.loadFile(url, kind: .video, imageDuration: preferences.imageDuration, autoplay: autoplay)
                postBanner("左右を分離できなかったので、主視点を両目に表示します")
            }
        }
    }

    func revealChrome() {
        chromeVisible = true
        chromeGeneration += 1
        let generation = chromeGeneration
        Task { @MainActor in
            try? await Task.sleep(nanoseconds: 5_000_000_000)
            if generation == self.chromeGeneration && !self.menuVisible {
                self.chromeVisible = false
            }
        }
    }

    private func postBanner(_ text: String) {
        banner = text
        bannerGeneration += 1
        let generation = bannerGeneration
        Task { @MainActor in
            try? await Task.sleep(nanoseconds: 4_000_000_000)
            if generation == self.bannerGeneration {
                self.banner = nil
            }
        }
    }

    private func refreshIdleTimer() {
        UIApplication.shared.isIdleTimerDisabled = glassesConnected || player.isPlaying
    }

    private func load() {
        guard let data = try? Data(contentsOf: stateURL),
              let decoded = try? JSONDecoder().decode(ViewerPreferences.self, from: data) else {
            preferences = .empty
            return
        }
        let existing = Set((try? FileManager.default.contentsOfDirectory(atPath: mediaDirectory.path)) ?? [])
        preferences = decoded.removingMissing(existing: existing).repaired()
    }

    private func save() {
        guard let data = try? JSONEncoder().encode(preferences) else { return }
        try? data.write(to: stateURL, options: .atomic)
    }
}
