import Foundation

public enum AdvanceReason: Equatable, Sendable {
    case natural
    case manual
}

public struct Playhead: Equatable, Sendable {
    public var count: Int
    public var index: Int
    public var order: [Int]
    public var loopOne: Bool
    public var repeatAll: Bool

    public init(count: Int, index: Int, order: [Int], loopOne: Bool, repeatAll: Bool) {
        self.count = count
        self.index = index
        self.order = order
        self.loopOne = loopOne
        self.repeatAll = repeatAll
    }

    /// `direction` is +1 for next and -1 for previous.
    /// Loop-one holds the index only when playback ends by itself. Manual skips still move.
    /// `nil` means playback should stop (or, for a manual previous at the start, stay put).
    public func advanced(by direction: Int, reason: AdvanceReason) -> Int? {
        guard count > 0, !order.isEmpty, direction != 0 else { return nil }
        if reason == .natural && loopOne, (0..<count).contains(index) {
            return index
        }
        guard let position = order.firstIndex(of: index) else {
            return order.first
        }
        let nextPosition = position + direction
        if order.indices.contains(nextPosition) {
            return order[nextPosition]
        }
        if repeatAll {
            return direction > 0 ? order[0] : order[order.count - 1]
        }
        return nil
    }
}

public enum Shuffle {
    public static func order(count: Int, anchor: Int, rng: inout some RandomNumberGenerator) -> [Int] {
        guard count > 0 else { return [] }
        let safeAnchor = (0..<count).contains(anchor) ? anchor : 0
        var rest = Array(0..<count)
        rest.removeAll { $0 == safeAnchor }
        if rest.count > 1 {
            for index in stride(from: rest.count - 1, through: 1, by: -1) {
                let swapIndex = Int.random(in: 0...index, using: &rng)
                rest.swapAt(index, swapIndex)
            }
        }
        return [safeAnchor] + rest
    }
}
