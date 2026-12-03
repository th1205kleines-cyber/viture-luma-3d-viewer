import Foundation

public enum ControlID: String, Equatable, CaseIterable, Sendable {
    case playPause
    case previous
    case next
    case seek
    case loopOne
    case stereo
    case openMenu
    case titleBar
    case swapEyes
    case convergenceMinus
    case convergencePlus
    case brightnessMinus
    case brightnessPlus
    case shuffle
    case repeatAll
    case durationMinus
    case durationPlus
    case zoomReset
    case closeMenu
}

public struct ControlSpec: Equatable, Identifiable, Sendable {
    public var id: ControlID
    public var rect: LRect
    public var title: String
    public var symbol: String

    public init(id: ControlID, rect: LRect, title: String, symbol: String) {
        self.id = id
        self.rect = rect
        self.title = title
        self.symbol = symbol
    }
}

public enum ClickContext: Equatable, Sendable {
    case chromeHidden
    case chromeVisible
    case menuVisible
}

public enum ClickResult: Equatable, Sendable {
    case showChrome
    case hideChrome
    case consume
    case activate(ControlID)
}

public enum OverlayLayout {
    public static let chrome: [ControlSpec] = [
        ControlSpec(id: .previous, rect: LRect(x: 0.03, y: 0.88, width: 0.08, height: 0.09), title: "前へ", symbol: "backward.fill"),
        ControlSpec(id: .playPause, rect: LRect(x: 0.12, y: 0.88, width: 0.08, height: 0.09), title: "再生", symbol: "play.fill"),
        ControlSpec(id: .next, rect: LRect(x: 0.21, y: 0.88, width: 0.08, height: 0.09), title: "次へ", symbol: "forward.fill"),
        ControlSpec(id: .seek, rect: LRect(x: 0.31, y: 0.88, width: 0.28, height: 0.09), title: "シーク", symbol: "timeline.selection"),
        ControlSpec(id: .loopOne, rect: LRect(x: 0.61, y: 0.88, width: 0.10, height: 0.09), title: "ループ", symbol: "repeat.1"),
        ControlSpec(id: .stereo, rect: LRect(x: 0.72, y: 0.88, width: 0.14, height: 0.09), title: "方式", symbol: "square.split.2x1"),
        ControlSpec(id: .openMenu, rect: LRect(x: 0.87, y: 0.88, width: 0.10, height: 0.09), title: "メニュー", symbol: "ellipsis"),
        ControlSpec(id: .titleBar, rect: LRect(x: 0.04, y: 0.02, width: 0.92, height: 0.07), title: "", symbol: ""),
    ]

    public static let menuPanel = LRect(x: 0.08, y: 0.10, width: 0.84, height: 0.78)

    public static let menu: [ControlSpec] = makeMenu()

    public static var seekRect: LRect {
        chrome.first { $0.id == .seek }?.rect ?? LRect(x: 0.31, y: 0.88, width: 0.28, height: 0.09)
    }

    private static func makeMenu() -> [ControlSpec] {
        func row(_ index: Int) -> (y: Double, height: Double) {
            (0.18 + Double(index) * 0.074, 0.062)
        }
        func full(_ index: Int, id: ControlID, title: String, symbol: String) -> ControlSpec {
            let line = row(index)
            return ControlSpec(id: id, rect: LRect(x: 0.12, y: line.y, width: 0.76, height: line.height), title: title, symbol: symbol)
        }
        func split(_ index: Int, left: (ControlID, String, String), right: (ControlID, String, String)) -> [ControlSpec] {
            let line = row(index)
            return [
                ControlSpec(id: left.0, rect: LRect(x: 0.12, y: line.y, width: 0.36, height: line.height), title: left.1, symbol: left.2),
                ControlSpec(id: right.0, rect: LRect(x: 0.52, y: line.y, width: 0.36, height: line.height), title: right.1, symbol: right.2),
            ]
        }
        return [
            full(0, id: .stereo, title: "立体方式", symbol: "square.split.2x1"),
            full(1, id: .swapEyes, title: "左右入替", symbol: "arrow.left.arrow.right"),
        ] + split(2, left: (.convergenceMinus, "手前へ", "minus"), right: (.convergencePlus, "奥へ", "plus"))
            + split(3, left: (.brightnessMinus, "暗く", "sun.min"), right: (.brightnessPlus, "明るく", "sun.max"))
            + [
                full(4, id: .shuffle, title: "シャッフル", symbol: "shuffle"),
                full(5, id: .repeatAll, title: "リストをリピート", symbol: "repeat"),
                full(7, id: .zoomReset, title: "ズームをリセット", symbol: "arrow.counterclockwise"),
                full(8, id: .closeMenu, title: "閉じる", symbol: "xmark"),
            ]
            + split(6, left: (.durationMinus, "表示 −", "minus"), right: (.durationPlus, "表示 ＋", "plus"))
    }
}

public func hitTest(point: LPoint, targets: [ControlSpec]) -> ControlID? {
    for target in targets where target.rect.contains(point) {
        return target.id
    }
    return nil
}

public func seekFraction(at point: LPoint, seekRect: LRect) -> Double {
    guard seekRect.width > 0 else { return 0 }
    return clamped((point.x - seekRect.x) / seekRect.width, min: 0, max: 1)
}

public func resolveClick(
    point: LPoint,
    context: ClickContext,
    chrome: [ControlSpec] = OverlayLayout.chrome,
    menu: [ControlSpec] = OverlayLayout.menu,
    menuPanel: LRect = OverlayLayout.menuPanel
) -> ClickResult {
    switch context {
    case .chromeHidden:
        return .showChrome
    case .menuVisible:
        if let id = hitTest(point: point, targets: menu) {
            return .activate(id)
        }
        if menuPanel.contains(point) {
            return .consume
        }
        return .activate(.closeMenu)
    case .chromeVisible:
        if let id = hitTest(point: point, targets: chrome) {
            return id == .titleBar ? .consume : .activate(id)
        }
        return .hideChrome
    }
}
