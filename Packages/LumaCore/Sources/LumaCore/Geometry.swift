import Foundation

public struct LPoint: Equatable, Codable, Sendable {
    public var x: Double
    public var y: Double

    public init(x: Double, y: Double) {
        self.x = x
        self.y = y
    }

    public static let zero = LPoint(x: 0, y: 0)
}

public struct LSize: Equatable, Codable, Sendable {
    public var width: Double
    public var height: Double

    public init(width: Double, height: Double) {
        self.width = width
        self.height = height
    }

    public static let zero = LSize(width: 0, height: 0)

    public var isEmpty: Bool { width <= 0 || height <= 0 }
}

public struct LRect: Equatable, Codable, Sendable {
    public var x: Double
    public var y: Double
    public var width: Double
    public var height: Double

    public init(x: Double, y: Double, width: Double, height: Double) {
        self.x = x
        self.y = y
        self.width = width
        self.height = height
    }

    public var midX: Double { x + width / 2 }
    public var midY: Double { y + height / 2 }

    public func contains(_ point: LPoint) -> Bool {
        point.x >= x && point.y >= y && point.x < x + width && point.y < y + height
    }
}

func clamped(_ value: Double, min lower: Double, max upper: Double) -> Double {
    if value.isNaN { return lower }
    return Swift.min(upper, Swift.max(lower, value))
}

public func pointerGain(_ delta: Double) -> Double {
    if delta == 0 || delta.isNaN { return 0 }
    let sign: Double = delta < 0 ? -1 : 1
    let magnitude = abs(delta)
    return sign * (magnitude + 0.004 * magnitude * magnitude)
}
