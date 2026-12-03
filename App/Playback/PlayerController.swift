import AVFoundation
import LumaCore
import UIKit

@MainActor
final class PlayerController: ObservableObject {
    let avPlayer = AVPlayer()

    enum Phase: Equatable {
        case empty
        case loading
        case video
        case image
        case gif
        case failed
    }

    @Published var phase: Phase = .empty
    @Published var isPlaying = false
    @Published var currentTime: Double = 0
    @Published var duration: Double = 0
    @Published var still: UIImage?
    @Published var gifFrame: UIImage?
    @Published var presentationSize: CGSize?
    @Published var statusText: String?

    var onNaturalEnd: (() -> Void)?
    var onGIFLoop: (() -> Void)?
    var onFailed: ((String) -> Void)?

    private var endObserver: NSObjectProtocol?
    private var timeObserver: Any?
    private var imageTask: Task<Void, Never>?
    private var gifTask: Task<Void, Never>?
    private var imageAccumulated: TimeInterval = 0
    private var imageAnchor: Date?
    private var displayDuration: TimeInterval = 5
    private var gifFrames: [UIImage] = []
    private var gifTimeline = GIFTimeline(rawDelays: [])
    private var gifIndex = 0
    private var gifElapsed: Double = 0

    func loadFile(_ url: URL, kind: MediaKind, imageDuration: Double, autoplay: Bool) {
        switch kind {
        case .video:
            load(item: AVPlayerItem(url: url), presentation: nil, autoplay: autoplay)
        case .image:
            loadStill(url: url, imageDuration: imageDuration, autoplay: autoplay)
        case .gif:
            loadGIF(url: url, autoplay: autoplay)
        }
    }

    func load(item: AVPlayerItem, presentation: CGSize?, autoplay: Bool) {
        cancelClocks()
        still = nil
        gifFrame = nil
        statusText = nil
        presentationSize = presentation
        currentTime = 0
        duration = 0
        phase = .video
        install(item: item, autoplay: autoplay)
        let asset = item.asset
        Task { [weak self] in
            if presentation == nil,
               let track = try? await asset.loadTracks(withMediaType: .video).first,
               let natural = try? await track.load(.naturalSize),
               let transform = try? await track.load(.preferredTransform) {
                let rect = CGRect(origin: .zero, size: natural).applying(transform)
                await MainActor.run {
                    self?.presentationSize = CGSize(width: abs(rect.width), height: abs(rect.height))
                }
            }
            if let loaded = try? await asset.load(.duration), loaded.seconds.isFinite {
                let seconds = loaded.seconds
                await MainActor.run { self?.duration = seconds }
            }
        }
    }

    func clear() {
        cancelClocks()
        avPlayer.pause()
        avPlayer.replaceCurrentItem(with: nil)
        phase = .empty
        isPlaying = false
        still = nil
        gifFrame = nil
        presentationSize = nil
        currentTime = 0
        duration = 0
        statusText = nil
    }

    func togglePlay() {
        isPlaying ? pause() : play()
    }

    func play() {
        switch phase {
        case .video:
            avPlayer.play()
            isPlaying = true
        case .image:
            imageAnchor = Date()
            isPlaying = true
            startImageClock()
        case .gif:
            isPlaying = true
            startGIFClock()
        default:
            break
        }
    }

    func pause() {
        if phase == .image, let anchor = imageAnchor {
            imageAccumulated += Date().timeIntervalSince(anchor)
            imageAnchor = nil
        }
        avPlayer.pause()
        isPlaying = false
    }

    func restart() {
        guard phase == .video else { return }
        avPlayer.seek(to: .zero, toleranceBefore: .zero, toleranceAfter: .zero) { [weak self] _ in
            Task { @MainActor in
                self?.avPlayer.play()
                self?.isPlaying = true
            }
        }
    }

    func replayImage() {
        guard phase == .image else { return }
        imageAccumulated = 0
        currentTime = 0
        imageAnchor = Date()
        isPlaying = true
        startImageClock()
    }

    func updateImageDuration(_ value: Double) {
        displayDuration = value
        if phase == .image { duration = value }
    }

    func seek(toFraction fraction: Double) {
        switch phase {
        case .video:
            let seconds = time(forFraction: fraction, duration: duration)
            currentTime = seconds
            avPlayer.seek(to: CMTime(seconds: seconds, preferredTimescale: 600), toleranceBefore: .zero, toleranceAfter: .zero)
        case .gif:
            seekGIF(toFraction: fraction)
        default:
            break
        }
    }

    func seek(byFraction delta: Double) {
        switch phase {
        case .video:
            let seconds = time(current: currentTime, duration: duration, fractionDelta: delta)
            currentTime = seconds
            avPlayer.seek(to: CMTime(seconds: seconds, preferredTimescale: 600), toleranceBefore: .positiveInfinity, toleranceAfter: .positiveInfinity)
        case .gif:
            let fraction = duration > 0 ? (currentTime / duration) + delta : 0
            seekGIF(toFraction: fraction)
        default:
            break
        }
    }

    private func loadStill(url: URL, imageDuration: Double, autoplay: Bool) {
        cancelClocks()
        avPlayer.pause()
        avPlayer.replaceCurrentItem(with: nil)
        guard let image = UIImage(contentsOfFile: url.path) else {
            fail("画像を開けません")
            return
        }
        still = image
        gifFrame = nil
        presentationSize = CGSize(width: image.size.width * image.scale, height: image.size.height * image.scale)
        displayDuration = imageDuration
        duration = imageDuration
        currentTime = 0
        imageAccumulated = 0
        imageAnchor = nil
        statusText = nil
        phase = .image
        if autoplay {
            play()
        } else {
            isPlaying = false
        }
    }

    private func loadGIF(url: URL, autoplay: Bool) {
        cancelClocks()
        avPlayer.pause()
        avPlayer.replaceCurrentItem(with: nil)
        phase = .loading
        statusText = nil
        guard let decoded = GIFDecoder.decode(url: url) else {
            fail("GIFを開けません")
            return
        }
        gifFrames = decoded.frames
        gifTimeline = decoded.timeline
        gifIndex = 0
        gifElapsed = 0
        gifFrame = decoded.frames[0]
        still = nil
        presentationSize = decoded.size
        duration = decoded.timeline.loopDuration
        currentTime = 0
        phase = .gif
        if autoplay { play() } else { isPlaying = false }
    }

    private func install(item: AVPlayerItem, autoplay: Bool) {
        if let endObserver {
            NotificationCenter.default.removeObserver(endObserver)
        }
        if let timeObserver {
            avPlayer.removeTimeObserver(timeObserver)
            self.timeObserver = nil
        }
        avPlayer.replaceCurrentItem(with: item)
        endObserver = NotificationCenter.default.addObserver(
            forName: .AVPlayerItemDidPlayToEndTime,
            object: item,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor in
                self?.isPlaying = false
                self?.onNaturalEnd?()
            }
        }
        timeObserver = avPlayer.addPeriodicTimeObserver(
            forInterval: CMTime(seconds: 0.25, preferredTimescale: 600),
            queue: .main
        ) { [weak self] time in
            Task { @MainActor in
                guard let self, self.phase == .video else { return }
                self.currentTime = time.seconds
                if let itemDuration = self.avPlayer.currentItem?.duration.seconds, itemDuration.isFinite, itemDuration > 0 {
                    self.duration = itemDuration
                }
            }
        }
        if autoplay {
            avPlayer.play()
            isPlaying = true
        } else {
            avPlayer.pause()
            isPlaying = false
        }
    }

    private func startImageClock() {
        imageTask?.cancel()
        imageTask = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(nanoseconds: 200_000_000)
                guard let self, self.phase == .image, self.isPlaying else { continue }
                let anchor = self.imageAnchor ?? Date()
                let elapsed = self.imageAccumulated + Date().timeIntervalSince(anchor)
                self.currentTime = min(elapsed, self.displayDuration)
                if imageShouldAdvance(elapsed: elapsed, displayDuration: self.displayDuration, paused: false) {
                    self.isPlaying = false
                    self.onNaturalEnd?()
                    return
                }
            }
        }
    }

    private func startGIFClock() {
        gifTask?.cancel()
        guard !gifFrames.isEmpty else { return }
        gifTask = Task { [weak self] in
            while !Task.isCancelled {
                guard let self, self.phase == .gif else { return }
                if !self.isPlaying {
                    try? await Task.sleep(nanoseconds: 100_000_000)
                    continue
                }
                let delay = self.gifTimeline.frameDurations.indices.contains(self.gifIndex)
                    ? self.gifTimeline.frameDurations[self.gifIndex]
                    : 0.1
                try? await Task.sleep(nanoseconds: UInt64(max(0.02, delay) * 1_000_000_000))
                guard !Task.isCancelled, self.phase == .gif, self.isPlaying else { continue }
                self.gifElapsed += delay
                self.currentTime = self.gifTimeline.loopDuration > 0
                    ? self.gifElapsed.truncatingRemainder(dividingBy: self.gifTimeline.loopDuration)
                    : 0
                self.gifIndex += 1
                if self.gifIndex >= self.gifFrames.count {
                    self.gifIndex = 0
                    self.gifElapsed = 0
                    self.onGIFLoop?()
                    if self.phase != .gif { return }
                }
                self.gifFrame = self.gifFrames[self.gifIndex]
            }
        }
    }

    private func seekGIF(toFraction fraction: Double) {
        guard gifTimeline.loopDuration > 0, !gifFrames.isEmpty else { return }
        let seconds = time(forFraction: fraction, duration: gifTimeline.loopDuration)
        gifIndex = gifTimeline.frameIndex(at: seconds)
        gifElapsed = seconds
        currentTime = seconds
        gifFrame = gifFrames[gifIndex]
    }

    private func fail(_ message: String) {
        cancelClocks()
        phase = .failed
        isPlaying = false
        statusText = message
        onFailed?(message)
    }

    private func cancelClocks() {
        imageTask?.cancel()
        gifTask?.cancel()
        imageTask = nil
        gifTask = nil
    }
}
