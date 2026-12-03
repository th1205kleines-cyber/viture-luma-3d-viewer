import Foundation

public struct CursorState: Equatable, Sendable {
    public var x: Double
    public var y: Double

    public init(x: Double, y: Double) {
        self.x = x
        self.y = y
    }

    public static let center = CursorState(x: 0.5, y: 0.5)

    public var point: LPoint { LPoint(x: x, y: y) }
}

public enum TrackpadEvent: Equatable, Sendable {
    case pointerDelta(dx: Double, dy: Double)
    case tap
    case doubleTap
    case longPress
    case pinch(incrementalScale: Double)
    case twoFingerBegan
    case twoFingerChanged(translationX: Double, translationY: Double, velocityX: Double, velocityY: Double)
    case twoFingerEnded(translationX: Double, translationY: Double, velocityX: Double, velocityY: Double)
}

public enum TrackpadCommand: Equatable, Sendable {
    case cursor(CursorState)
    case click(at: LPoint)
    case playPause
    case seekFractionDelta(Double)
    case next
    case previous
    case zoom(Double)
    case toggleMenu
}

public struct TrackpadReducer: Sendable {
    public var cursor: CursorState
    public var zoom: Double
    public var sensitivity: Double
    public var flickSpeed: Double
    public var flickDistance: Double
    public var seekPointsForFullDuration: Double
    public var minZoom: Double
    public var maxZoom: Double
    private var twoFingerX: Double
    private var twoFingerY: Double

    public init(
        cursor: CursorState = .center,
        zoom: Double = 1,
        sensitivity: Double = ViewerTuning.cursorSensitivity,
        flickSpeed: Double = ViewerTuning.flickSpeed,
        flickDistance: Double = ViewerTuning.flickDistance,
        seekPointsForFullDuration: Double = ViewerTuning.seekPointsForFullDuration,
        minZoom: Double = ViewerTuning.minZoom,
        maxZoom: Double = ViewerTuning.maxZoom
    ) {
        self.cursor = cursor
        self.zoom = zoom
        self.sensitivity = sensitivity
        self.flickSpeed = flickSpeed
        self.flickDistance = flickDistance
        self.seekPointsForFullDuration = seekPointsForFullDuration
        self.minZoom = minZoom
        self.maxZoom = maxZoom
        self.twoFingerX = 0
        self.twoFingerY = 0
    }

    public mutating func handle(_ event: TrackpadEvent) -> [TrackpadCommand] {
        switch event {
        case let .pointerDelta(dx, dy):
            let divisor = max(sensitivity, 1)
            cursor.x = clamped(cursor.x + pointerGain(dx) / divisor, min: 0, max: 1)
            cursor.y = clamped(cursor.y + pointerGain(dy) / divisor, min: 0, max: 1)
            return [.cursor(cursor)]
        case .tap:
            return [.click(at: cursor.point)]
        case .doubleTap:
            return [.playPause]
        case .longPress:
            return [.toggleMenu]
        case let .pinch(scale):
            guard scale.isFinite, scale > 0 else { return [] }
            zoom = clamped(zoom * scale, min: minZoom, max: maxZoom)
            return [.zoom(zoom)]
        case .twoFingerBegan:
            twoFingerX = 0
            twoFingerY = 0
            return []
        case let .twoFingerChanged(translationX, translationY, velocityX, _):
            let dx = translationX - twoFingerX
            twoFingerX = translationX
            twoFingerY = translationY
            let horizontal = abs(translationX) >= abs(translationY)
            if horizontal, abs(velocityX) < flickSpeed {
                let fraction = dx / max(seekPointsForFullDuration, 1)
                return [.seekFractionDelta(fraction)]
            }
            return []
        case let .twoFingerEnded(translationX, translationY, velocityX, velocityY):
            twoFingerX = 0
            twoFingerY = 0
            let distance = hypot(translationX, translationY)
            let speed = hypot(velocityX, velocityY)
            guard speed >= flickSpeed, distance >= flickDistance else { return [] }
            if abs(translationX) >= abs(translationY) {
                return [translationX < 0 ? .next : .previous]
            }
            return [translationY > 0 ? .next : .previous]
        }
    }
}
