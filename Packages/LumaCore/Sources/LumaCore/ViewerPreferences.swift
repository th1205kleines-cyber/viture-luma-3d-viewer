import Foundation

public struct MediaItem: Codable, Equatable, Identifiable, Sendable {
    public var id: UUID
    public var relativePath: String
    public var title: String
    public var kind: MediaKind
    public var stereo: StereoMode
    public var pixelWidth: Double
    public var pixelHeight: Double
    public var dualVideoTracks: Bool
    public var spatialVideo: Bool
    public var note: MediaNote

    public init(
        id: UUID = UUID(),
        relativePath: String,
        title: String,
        kind: MediaKind,
        stereo: StereoMode,
        pixelWidth: Double,
        pixelHeight: Double,
        dualVideoTracks: Bool = false,
        spatialVideo: Bool = false,
        note: MediaNote = .none
    ) {
        self.id = id
        self.relativePath = relativePath
        self.title = title
        self.kind = kind
        self.stereo = stereo
        self.pixelWidth = pixelWidth
        self.pixelHeight = pixelHeight
        self.dualVideoTracks = dualVideoTracks
        self.spatialVideo = spatialVideo
        self.note = note
    }

    private enum CodingKeys: String, CodingKey {
        case id, relativePath, title, kind, stereo, pixelWidth, pixelHeight
        case dualVideoTracks, spatialVideo, note
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decode(UUID.self, forKey: .id)
        relativePath = try container.decode(String.self, forKey: .relativePath)
        title = try container.decode(String.self, forKey: .title)
        kind = try container.decode(MediaKind.self, forKey: .kind)
        stereo = try container.decode(StereoMode.self, forKey: .stereo)
        pixelWidth = try container.decodeIfPresent(Double.self, forKey: .pixelWidth) ?? 0
        pixelHeight = try container.decodeIfPresent(Double.self, forKey: .pixelHeight) ?? 0
        dualVideoTracks = try container.decodeIfPresent(Bool.self, forKey: .dualVideoTracks) ?? false
        spatialVideo = try container.decodeIfPresent(Bool.self, forKey: .spatialVideo) ?? false
        note = try container.decodeIfPresent(MediaNote.self, forKey: .note) ?? .none
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(id, forKey: .id)
        try container.encode(relativePath, forKey: .relativePath)
        try container.encode(title, forKey: .title)
        try container.encode(kind, forKey: .kind)
        try container.encode(stereo, forKey: .stereo)
        try container.encode(pixelWidth, forKey: .pixelWidth)
        try container.encode(pixelHeight, forKey: .pixelHeight)
        try container.encode(dualVideoTracks, forKey: .dualVideoTracks)
        try container.encode(spatialVideo, forKey: .spatialVideo)
        try container.encode(note, forKey: .note)
    }
}

public struct ViewerPreferences: Codable, Equatable, Sendable {
    public var items: [MediaItem]
    public var currentIndex: Int
    public var loopOne: Bool
    public var repeatAll: Bool
    public var shuffle: Bool
    public var order: [Int]
    public var imageDuration: Double
    public var swapEyes: Bool
    public var convergence: Double
    public var brightness: Double
    public var didSeeGuide: Bool

    public init(
        items: [MediaItem] = [],
        currentIndex: Int = 0,
        loopOne: Bool = true,
        repeatAll: Bool = true,
        shuffle: Bool = false,
        order: [Int] = [],
        imageDuration: Double = ViewerTuning.defaultImageDuration,
        swapEyes: Bool = false,
        convergence: Double = 0,
        brightness: Double = 1,
        didSeeGuide: Bool = false
    ) {
        self.items = items
        self.currentIndex = currentIndex
        self.loopOne = loopOne
        self.repeatAll = repeatAll
        self.shuffle = shuffle
        self.order = order
        self.imageDuration = imageDuration
        self.swapEyes = swapEyes
        self.convergence = convergence
        self.brightness = brightness
        self.didSeeGuide = didSeeGuide
    }

    public static let empty = ViewerPreferences()

    public var currentItem: MediaItem? {
        guard items.indices.contains(currentIndex) else { return nil }
        return items[currentIndex]
    }

    public func playhead() -> Playhead {
        Playhead(
            count: items.count,
            index: currentIndex,
            order: order.isEmpty ? Array(0..<items.count) : order,
            loopOne: loopOne,
            repeatAll: repeatAll
        )
    }

    public func repaired() -> ViewerPreferences {
        var copy = self
        copy.imageDuration = clamped(
            copy.imageDuration,
            min: ViewerTuning.minImageDuration,
            max: ViewerTuning.maxImageDuration
        )
        copy.convergence = clamped(copy.convergence, min: ViewerTuning.minConvergence, max: ViewerTuning.maxConvergence)
        copy.brightness = clamped(copy.brightness, min: ViewerTuning.minBrightness, max: ViewerTuning.maxBrightness)
        guard !copy.items.isEmpty else {
            copy.currentIndex = 0
            copy.order = []
            return copy
        }
        if !copy.items.indices.contains(copy.currentIndex) {
            copy.currentIndex = min(max(copy.currentIndex, 0), copy.items.count - 1)
        }
        let expected = Set(0..<copy.items.count)
        if Set(copy.order) != expected || copy.order.count != copy.items.count {
            copy.order = Array(0..<copy.items.count)
            copy.shuffle = false
        }
        return copy
    }

    public func removingMissing(existing relativePaths: Set<String>) -> ViewerPreferences {
        var copy = self
        copy.items.removeAll { !relativePaths.contains($0.relativePath) }
        return copy.repaired()
    }

    private enum CodingKeys: String, CodingKey {
        case items, currentIndex, loopOne, repeatAll, shuffle, order
        case imageDuration, swapEyes, convergence, brightness, didSeeGuide
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        items = try container.decodeIfPresent([MediaItem].self, forKey: .items) ?? []
        currentIndex = try container.decodeIfPresent(Int.self, forKey: .currentIndex) ?? 0
        loopOne = try container.decodeIfPresent(Bool.self, forKey: .loopOne) ?? true
        repeatAll = try container.decodeIfPresent(Bool.self, forKey: .repeatAll) ?? true
        shuffle = try container.decodeIfPresent(Bool.self, forKey: .shuffle) ?? false
        order = try container.decodeIfPresent([Int].self, forKey: .order) ?? []
        imageDuration = try container.decodeIfPresent(Double.self, forKey: .imageDuration) ?? ViewerTuning.defaultImageDuration
        swapEyes = try container.decodeIfPresent(Bool.self, forKey: .swapEyes) ?? false
        convergence = try container.decodeIfPresent(Double.self, forKey: .convergence) ?? 0
        brightness = try container.decodeIfPresent(Double.self, forKey: .brightness) ?? 1
        didSeeGuide = try container.decodeIfPresent(Bool.self, forKey: .didSeeGuide) ?? false
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(items, forKey: .items)
        try container.encode(currentIndex, forKey: .currentIndex)
        try container.encode(loopOne, forKey: .loopOne)
        try container.encode(repeatAll, forKey: .repeatAll)
        try container.encode(shuffle, forKey: .shuffle)
        try container.encode(order, forKey: .order)
        try container.encode(imageDuration, forKey: .imageDuration)
        try container.encode(swapEyes, forKey: .swapEyes)
        try container.encode(convergence, forKey: .convergence)
        try container.encode(brightness, forKey: .brightness)
        try container.encode(didSeeGuide, forKey: .didSeeGuide)
    }
}

public extension ViewerPreferences {
    mutating func append(_ item: MediaItem) {
        let newIndex = items.count
        items.append(item)
        if shuffle, Set(order) == Set(0..<newIndex) {
            order.append(newIndex)
        } else {
            order = Array(0..<items.count)
        }
    }

    mutating func remove(id: UUID) {
        guard let index = items.firstIndex(where: { $0.id == id }) else { return }
        let removingCurrent = index == currentIndex
        items.remove(at: index)
        if shuffle {
            order.removeAll { $0 == index }
            order = order.map { $0 > index ? $0 - 1 : $0 }
            if Set(order) != Set(0..<items.count) {
                order = Array(0..<items.count)
                shuffle = false
            }
        } else {
            order = Array(0..<items.count)
        }
        if items.isEmpty {
            currentIndex = 0
        } else if removingCurrent {
            currentIndex = min(index, items.count - 1)
        } else if currentIndex > index {
            currentIndex -= 1
        }
    }

    mutating func move(fromOffsets offsets: IndexSet, toOffset destination: Int) {
        guard !offsets.isEmpty else { return }
        let currentID = currentItem?.id
        let moving = offsets.sorted().map { items[$0] }
        for index in offsets.sorted().reversed() {
            items.remove(at: index)
        }
        let insertAt = destination - offsets.filter { $0 < destination }.count
        let safeIndex = min(max(insertAt, 0), items.count)
        items.insert(contentsOf: moving, at: safeIndex)
        if let currentID, let newIndex = items.firstIndex(where: { $0.id == currentID }) {
            currentIndex = newIndex
        }
        order = Array(0..<items.count)
        shuffle = false
    }

    mutating func setShuffle(_ enabled: Bool, rng: inout some RandomNumberGenerator) {
        shuffle = enabled
        guard enabled, !items.isEmpty else {
            order = Array(0..<items.count)
            return
        }
        let anchor = items.indices.contains(currentIndex) ? currentIndex : 0
        order = Shuffle.order(count: items.count, anchor: anchor, rng: &rng)
    }
}
