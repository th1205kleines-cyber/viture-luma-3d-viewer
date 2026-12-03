import Foundation

public enum ViewerTuning {
    public static let minZoom = 1.0
    public static let maxZoom = 4.0
    public static let minConvergence = -1.0
    public static let maxConvergence = 1.0
    public static let convergenceStep = 0.05
    /// Maximum horizontal shift of each eye, as a fraction of that eye's width.
    /// Positive convergence moves the image back (left eye left, right eye right).
    public static let maxConvergenceShift = 0.12
    public static let minBrightness = 0.15
    public static let maxBrightness = 1.0
    public static let brightnessStep = 0.05
    public static let minImageDuration = 2.0
    public static let maxImageDuration = 60.0
    public static let imageDurationStep = 1.0
    public static let defaultImageDuration = 5.0
    /// Finger points that move the cursor across one eye.
    public static let cursorSensitivity = 420.0
    public static let flickSpeed = 1100.0
    public static let flickDistance = 90.0
    /// Finger points of horizontal two-finger drag that seek the whole duration.
    public static let seekPointsForFullDuration = 640.0
}

public func stepped(_ value: Double, delta: Double, min lower: Double, max upper: Double) -> Double {
    let scaled = ((value + delta) * 1000).rounded() / 1000
    return clamped(scaled, min: lower, max: upper)
}

public func time(forFraction fraction: Double, duration: Double) -> Double {
    guard duration.isFinite, duration > 0 else { return 0 }
    return clamped(fraction, min: 0, max: 1) * duration
}

public func time(current: Double, duration: Double, fractionDelta: Double) -> Double {
    guard duration.isFinite, duration > 0 else { return max(0, current.isFinite ? current : 0) }
    let base = current.isFinite ? current : 0
    return clamped(base + duration * fractionDelta, min: 0, max: duration)
}

public func imageShouldAdvance(elapsed: Double, displayDuration: Double, paused: Bool) -> Bool {
    !paused && displayDuration > 0 && elapsed.isFinite && elapsed >= displayDuration
}

public func shouldSkipFailedItem(itemCount: Int, consecutiveFailures: Int) -> Bool {
    itemCount > 1 && consecutiveFailures < itemCount
}

public struct GIFTimeline: Equatable, Sendable {
    public let frameDurations: [Double]

    public init(rawDelays: [Double]) {
        if rawDelays.isEmpty {
            frameDurations = []
            return
        }
        frameDurations = rawDelays.map { delay in
            if !delay.isFinite || delay < 0.02 { return 0.1 }
            return delay
        }
    }

    public var loopDuration: Double {
        frameDurations.reduce(0, +)
    }

    public func frameIndex(at elapsed: Double) -> Int {
        guard !frameDurations.isEmpty else { return 0 }
        let loop = loopDuration
        guard loop > 0 else { return 0 }
        var time = elapsed.isFinite ? elapsed.truncatingRemainder(dividingBy: loop) : 0
        if time < 0 { time += loop }
        if time < 0.000_000_1 || (loop - time) < 0.000_000_1 { time = 0 }
        var remaining = time
        for (index, duration) in frameDurations.enumerated() {
            let last = index == frameDurations.count - 1
            if last || remaining + 0.000_000_1 < duration {
                return index
            }
            remaining -= duration
        }
        return 0
    }
}
