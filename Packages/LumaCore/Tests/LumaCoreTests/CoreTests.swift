import XCTest
@testable import LumaCore

final class FrameLayoutTests: XCTestCase {
    func testFullSBSSplitsAWideCanvasIntoMatchingEyes() {
        let frame = FrameLayout.make(LayoutParameters(
            canvas: LSize(width: 3840, height: 1080),
            source: LSize(width: 3840, height: 1080),
            mode: .fullSBS
        ))
        XCTAssertEqual(frame.left.viewport, LRect(x: 0, y: 0, width: 1920, height: 1080))
        XCTAssertEqual(frame.right.viewport, LRect(x: 1920, y: 0, width: 1920, height: 1080))
        XCTAssertEqual(frame.left.crop, LRect(x: 0, y: 0, width: 0.5, height: 1))
        XCTAssertEqual(frame.right.crop, LRect(x: 0.5, y: 0, width: 0.5, height: 1))
        assertClose(frame.left.mediaFrame, LRect(x: 0, y: 0, width: 3840, height: 1080))
        assertClose(frame.right.mediaFrame, LRect(x: -1920, y: 0, width: 3840, height: 1080))
    }

    func testHalfSBSUnsqueezesByStretchingTheFullFrame() {
        let frame = FrameLayout.make(LayoutParameters(
            canvas: LSize(width: 3840, height: 1080),
            source: LSize(width: 1920, height: 1080),
            mode: .halfSBS
        ))
        XCTAssertEqual(FrameLayout.contentAspect(mode: .halfSBS, source: LSize(width: 1920, height: 1080)), 1920.0 / 1080.0, accuracy: 0.0001)
        assertClose(frame.left.mediaFrame, LRect(x: 0, y: 0, width: 3840, height: 1080))
    }

    func testOverUnderUsesVerticalHalves() {
        let frame = FrameLayout.make(LayoutParameters(
            canvas: LSize(width: 3840, height: 1080),
            source: LSize(width: 1920, height: 1080),
            mode: .overUnder
        ))
        XCTAssertEqual(frame.left.crop, LRect(x: 0, y: 0, width: 1, height: 0.5))
        XCTAssertEqual(frame.right.crop, LRect(x: 0, y: 0.5, width: 1, height: 0.5))
        assertClose(frame.left.mediaFrame, LRect(x: 0, y: 0, width: 1920, height: 2160))
        assertClose(frame.right.mediaFrame, LRect(x: 0, y: -1080, width: 1920, height: 2160))
    }

    func testMonoLetterboxesInsideANarrowEye() {
        let frame = FrameLayout.make(LayoutParameters(
            canvas: LSize(width: 1920, height: 1080),
            source: LSize(width: 1920, height: 1080),
            mode: .mono
        ))
        assertClose(frame.left.mediaFrame, LRect(x: 0, y: 270, width: 960, height: 540))
        assertClose(frame.right.mediaFrame, LRect(x: 0, y: 270, width: 960, height: 540))
        XCTAssertEqual(frame.left.crop, LRect(x: 0, y: 0, width: 1, height: 1))
        XCTAssertEqual(frame.right.crop, frame.left.crop)
    }

    func testZoomScalesAroundTheEyeCenter() {
        let frame = FrameLayout.make(LayoutParameters(
            canvas: LSize(width: 1920, height: 1080),
            source: LSize(width: 1920, height: 1080),
            mode: .mono,
            zoom: 2
        ))
        assertClose(frame.left.mediaFrame, LRect(x: -480, y: 0, width: 1920, height: 1080))
    }

    func testPositiveConvergencePushesTheImageBack() {
        let frame = FrameLayout.make(LayoutParameters(
            canvas: LSize(width: 3840, height: 1080),
            source: LSize(width: 3840, height: 1080),
            mode: .fullSBS,
            convergence: 1
        ))
        assertClose(frame.left.mediaFrame, LRect(x: -230.4, y: 0, width: 3840, height: 1080))
        assertClose(frame.right.mediaFrame, LRect(x: -1689.6, y: 0, width: 3840, height: 1080))
    }

    func testSwapEyesExchangesCropsOnly() {
        let frame = FrameLayout.make(LayoutParameters(
            canvas: LSize(width: 3840, height: 1080),
            source: LSize(width: 3840, height: 1080),
            mode: .fullSBS,
            swapEyes: true
        ))
        XCTAssertEqual(frame.left.crop.x, 0.5, accuracy: 0.0001)
        XCTAssertEqual(frame.right.crop.x, 0, accuracy: 0.0001)
        assertClose(frame.left.mediaFrame, LRect(x: -1920, y: 0, width: 3840, height: 1080))
        XCTAssertEqual(frame.left.viewport.x, 0, accuracy: 0.0001)
        XCTAssertEqual(frame.right.viewport.x, 1920, accuracy: 0.0001)
    }

    func testOddCanvasStillTiles() {
        let parts = FrameLayout.split(canvas: LSize(width: 101, height: 40))
        XCTAssertEqual(parts.left.width + parts.right.width, 101, accuracy: 0.0001)
        XCTAssertEqual(parts.right.x, parts.left.width, accuracy: 0.0001)
        XCTAssertEqual(parts.left.width, 50, accuracy: 0.0001)
    }

    func testCoverZoomForATallEye() {
        let zoom = FrameLayout.coverZoom(contentAspect: 16.0 / 9.0, viewport: LSize(width: 960, height: 1080))
        XCTAssertEqual(zoom, 2, accuracy: 0.0001)
    }

    func testOutputModeLabel() {
        XCTAssertEqual(outputModeLabel(pixelWidth: 3840, pixelHeight: 1080), "フル幅SBS出力")
        XCTAssertEqual(outputModeLabel(pixelWidth: 1920, pixelHeight: 1080), "左右分割出力")
        XCTAssertEqual(outputModeLabel(pixelWidth: 0, pixelHeight: 0), "出力サイズ不明")
    }

    private func assertClose(_ actual: LRect, _ expected: LRect, file: StaticString = #filePath, line: UInt = #line) {
        XCTAssertEqual(actual.x, expected.x, accuracy: 0.01, file: file, line: line)
        XCTAssertEqual(actual.y, expected.y, accuracy: 0.01, file: file, line: line)
        XCTAssertEqual(actual.width, expected.width, accuracy: 0.01, file: file, line: line)
        XCTAssertEqual(actual.height, expected.height, accuracy: 0.01, file: file, line: line)
    }
}

final class PlaylistTests: XCTestCase {
    func testNaturalEndRespectsLoopOneAndRepeat() {
        let head = Playhead(count: 3, index: 1, order: [0, 1, 2], loopOne: true, repeatAll: true)
        XCTAssertEqual(head.advanced(by: 1, reason: .natural), 1)
        XCTAssertEqual(head.advanced(by: 1, reason: .manual), 2)
        XCTAssertEqual(head.advanced(by: -1, reason: .manual), 0)
    }

    func testRepeatWrapsAndStopDoesNot() {
        let wrapping = Playhead(count: 3, index: 2, order: [0, 1, 2], loopOne: false, repeatAll: true)
        XCTAssertEqual(wrapping.advanced(by: 1, reason: .natural), 0)
        XCTAssertEqual(wrapping.advanced(by: -1, reason: .manual), 1)
        let atStart = Playhead(count: 3, index: 0, order: [0, 1, 2], loopOne: false, repeatAll: true)
        XCTAssertEqual(atStart.advanced(by: -1, reason: .manual), 2)

        let stopping = Playhead(count: 3, index: 2, order: [0, 1, 2], loopOne: false, repeatAll: false)
        XCTAssertNil(stopping.advanced(by: 1, reason: .natural))
        let stay = Playhead(count: 3, index: 0, order: [0, 1, 2], loopOne: false, repeatAll: false)
        XCTAssertNil(stay.advanced(by: -1, reason: .manual))
    }

    func testShuffleOrderIsFollowed() {
        let head = Playhead(count: 3, index: 2, order: [2, 0, 1], loopOne: false, repeatAll: true)
        XCTAssertEqual(head.advanced(by: 1, reason: .manual), 0)
        let second = Playhead(count: 3, index: 0, order: [2, 0, 1], loopOne: false, repeatAll: true)
        XCTAssertEqual(second.advanced(by: 1, reason: .manual), 1)
    }

    func testEmptyAndUnknownIndex() {
        let empty = Playhead(count: 0, index: 0, order: [], loopOne: true, repeatAll: true)
        XCTAssertNil(empty.advanced(by: 1, reason: .manual))
        let missing = Playhead(count: 2, index: 5, order: [0, 1], loopOne: false, repeatAll: false)
        XCTAssertEqual(missing.advanced(by: 1, reason: .manual), 0)
    }

    func testShuffleIsStableAndAnchored() {
        var first = LCG(state: 7)
        var second = LCG(state: 7)
        let order = Shuffle.order(count: 6, anchor: 2, rng: &first)
        XCTAssertEqual(order, Shuffle.order(count: 6, anchor: 2, rng: &second))
        XCTAssertEqual(order.first, 2)
        XCTAssertEqual(Set(order), Set(0..<6))
        XCTAssertEqual(Shuffle.order(count: 0, anchor: 0, rng: &first), [])
    }

    func testFailureSkipStopsAfterAFullCycle() {
        XCTAssertTrue(shouldSkipFailedItem(itemCount: 3, consecutiveFailures: 1))
        XCTAssertFalse(shouldSkipFailedItem(itemCount: 3, consecutiveFailures: 3))
        XCTAssertFalse(shouldSkipFailedItem(itemCount: 1, consecutiveFailures: 0))
    }
}

final class GestureTests: XCTestCase {
    func testPointerMovesAndClamps() {
        var pad = TrackpadReducer(cursor: CursorState(x: 0.2, y: 0.2), sensitivity: 100)
        let moved = pad.handle(.pointerDelta(dx: 50, dy: 0))
        let gain = pointerGain(50)
        XCTAssertEqual(gain, 60, accuracy: 0.0001)
        guard case let .cursor(cursor) = moved.first else {
            return XCTFail("expected cursor")
        }
        XCTAssertEqual(cursor.x, 0.8, accuracy: 0.0001)
        _ = pad.handle(.pointerDelta(dx: 500, dy: -500))
        XCTAssertEqual(pad.cursor.x, 1, accuracy: 0.0001)
        XCTAssertEqual(pad.cursor.y, 0, accuracy: 0.0001)
    }

    func testTapDoubleTapAndLongPress() {
        var pad = TrackpadReducer()
        guard case let .click(point) = pad.handle(.tap).first else {
            return XCTFail("expected click")
        }
        XCTAssertEqual(point, LPoint(x: 0.5, y: 0.5))
        XCTAssertEqual(pad.handle(.doubleTap), [.playPause])
        XCTAssertEqual(pad.handle(.longPress), [.toggleMenu])
    }

    func testPinchClampsZoom() {
        var pad = TrackpadReducer(zoom: 1)
        XCTAssertEqual(pad.handle(.pinch(incrementalScale: 1.5)), [.zoom(1.5)])
        XCTAssertEqual(pad.handle(.pinch(incrementalScale: 4)), [.zoom(4)])
        XCTAssertEqual(pad.handle(.pinch(incrementalScale: 0.1)), [.zoom(1)])
        XCTAssertEqual(pad.handle(.pinch(incrementalScale: 0)), [])
        XCTAssertEqual(pad.handle(.pinch(incrementalScale: .nan)), [])
    }

    func testHorizontalDragSeeksAndFlickChangesItem() {
        var pad = TrackpadReducer(flickSpeed: 1100, flickDistance: 90, seekPointsForFullDuration: 640)
        XCTAssertEqual(pad.handle(.twoFingerBegan), [])
        XCTAssertEqual(
            pad.handle(.twoFingerChanged(translationX: 64, translationY: 4, velocityX: 20, velocityY: 0)),
            [.seekFractionDelta(0.1)]
        )
        XCTAssertEqual(
            pad.handle(.twoFingerChanged(translationX: 96, translationY: 4, velocityX: 20, velocityY: 0)),
            [.seekFractionDelta(0.05)]
        )
        XCTAssertEqual(
            pad.handle(.twoFingerEnded(translationX: 96, translationY: 4, velocityX: 20, velocityY: 0)),
            []
        )

        var flick = TrackpadReducer(flickSpeed: 1100, flickDistance: 90)
        _ = flick.handle(.twoFingerBegan)
        XCTAssertEqual(
            flick.handle(.twoFingerChanged(translationX: -40, translationY: 0, velocityX: -2000, velocityY: 0)),
            []
        )
        XCTAssertEqual(
            flick.handle(.twoFingerEnded(translationX: -200, translationY: 10, velocityX: -1500, velocityY: 0)),
            [.next]
        )
        XCTAssertEqual(
            flick.handle(.twoFingerEnded(translationX: 200, translationY: 0, velocityX: 1500, velocityY: 0)),
            [.previous]
        )
        XCTAssertEqual(
            flick.handle(.twoFingerEnded(translationX: 8, translationY: 200, velocityX: 0, velocityY: 1500)),
            [.next]
        )
        XCTAssertEqual(
            flick.handle(.twoFingerEnded(translationX: 0, translationY: -200, velocityX: 0, velocityY: -1500)),
            [.previous]
        )
    }
}

final class ControlTests: XCTestCase {
    func testChromeAndMenuHitTesting() {
        XCTAssertEqual(
            resolveClick(point: LPoint(x: 0.15, y: 0.90), context: .chromeHidden),
            .showChrome
        )
        XCTAssertEqual(
            resolveClick(point: LPoint(x: 0.15, y: 0.90), context: .chromeVisible),
            .activate(.playPause)
        )
        XCTAssertEqual(
            resolveClick(point: LPoint(x: 0.01, y: 0.50), context: .chromeVisible),
            .hideChrome
        )
        XCTAssertEqual(
            resolveClick(point: LPoint(x: 0.50, y: 0.04), context: .chromeVisible),
            .consume
        )
        XCTAssertEqual(
            resolveClick(point: LPoint(x: 0.50, y: 0.21), context: .menuVisible),
            .activate(.stereo)
        )
        XCTAssertEqual(
            resolveClick(point: LPoint(x: 0.50, y: 0.12), context: .menuVisible),
            .consume
        )
        XCTAssertEqual(
            resolveClick(point: LPoint(x: 0.01, y: 0.01), context: .menuVisible),
            .activate(.closeMenu)
        )
        XCTAssertEqual(seekFraction(at: LPoint(x: 0.45, y: 0.9), seekRect: OverlayLayout.seekRect), 0.5, accuracy: 0.0001)
    }

    func testTargetsStayInsideTheEye() {
        for spec in OverlayLayout.chrome + OverlayLayout.menu {
            XCTAssertGreaterThan(spec.rect.width, 0)
            XCTAssertGreaterThan(spec.rect.height, 0)
            XCTAssertGreaterThanOrEqual(spec.rect.x, 0)
            XCTAssertGreaterThanOrEqual(spec.rect.y, 0)
            XCTAssertLessThanOrEqual(spec.rect.x + spec.rect.width, 1.001)
            XCTAssertLessThanOrEqual(spec.rect.y + spec.rect.height, 1.001)
        }
    }
}

final class MediaLogicTests: XCTestCase {
    func testGIFTimeline() {
        let timeline = GIFTimeline(rawDelays: [0.01, 0.5])
        XCTAssertEqual(timeline.frameDurations, [0.1, 0.5])
        XCTAssertEqual(timeline.loopDuration, 0.6, accuracy: 0.0001)
        XCTAssertEqual(timeline.frameIndex(at: 0), 0)
        XCTAssertEqual(timeline.frameIndex(at: 0.099), 0)
        XCTAssertEqual(timeline.frameIndex(at: 0.1), 1)
        XCTAssertEqual(timeline.frameIndex(at: 0.6), 0)
        XCTAssertEqual(timeline.frameIndex(at: 0.7), 1)
        XCTAssertEqual(GIFTimeline(rawDelays: []).frameIndex(at: 3), 0)
    }

    func testStereoDetector() {
        XCTAssertEqual(detectStereoMode(filename: "clip.full-sbs.mp4", pixelWidth: 1920, pixelHeight: 1080), .fullSBS)
        XCTAssertEqual(detectStereoMode(filename: "clip_HSBS.mp4", pixelWidth: 3840, pixelHeight: 1080), .halfSBS)
        XCTAssertEqual(detectStereoMode(filename: "movie.sbs.mp4", pixelWidth: 1920, pixelHeight: 1080), .halfSBS)
        XCTAssertEqual(detectStereoMode(filename: "movie.sbs.mp4", pixelWidth: 3840, pixelHeight: 1080), .fullSBS)
        XCTAssertEqual(detectStereoMode(filename: "wide.mp4", pixelWidth: 3840, pixelHeight: 1080), .fullSBS)
        XCTAssertEqual(detectStereoMode(filename: "photo.ou.jpg", pixelWidth: 1920, pixelHeight: 1080), .overUnder)
        XCTAssertEqual(detectStereoMode(filename: "house.jpg", pixelWidth: 1920, pixelHeight: 1080), .mono)
        XCTAssertEqual(detectStereoMode(filename: "pair.full-ou.png", pixelWidth: 100, pixelHeight: 100), .fullOverUnder)
        XCTAssertEqual(StereoMode.fullSBS.cycled(), .halfSBS)
        XCTAssertEqual(StereoMode.mono.cycled(), .fullSBS)
    }

    func testPlaybackMath() {
        XCTAssertEqual(time(forFraction: 0.25, duration: 80), 20, accuracy: 0.0001)
        XCTAssertEqual(time(current: 10, duration: 80, fractionDelta: 0.1), 18, accuracy: 0.0001)
        XCTAssertEqual(time(current: 78, duration: 80, fractionDelta: 0.1), 80, accuracy: 0.0001)
        XCTAssertTrue(imageShouldAdvance(elapsed: 5, displayDuration: 5, paused: false))
        XCTAssertFalse(imageShouldAdvance(elapsed: 5, displayDuration: 5, paused: true))
        XCTAssertEqual(stepped(0.2, delta: 0.05, min: 0, max: 1), 0.25, accuracy: 0.0001)
        XCTAssertEqual(outputModeLabel(pixelWidth: 3840, pixelHeight: 1080), "フル幅SBS出力")
    }

    func testPreferencesRoundTripAndEdits() throws {
        let first = MediaItem(relativePath: "a.mp4", title: "A", kind: .video, stereo: .fullSBS, pixelWidth: 3840, pixelHeight: 1080)
        let second = MediaItem(relativePath: "b.jpg", title: "B", kind: .image, stereo: .mono, pixelWidth: 1000, pixelHeight: 500)
        let third = MediaItem(relativePath: "c.gif", title: "C", kind: .gif, stereo: .halfSBS, pixelWidth: 640, pixelHeight: 360)
        var prefs = ViewerPreferences(items: [first, second, third], currentIndex: 2, order: [0, 1, 2], convergence: 0.2, brightness: 0.8)
        let data = try JSONEncoder().encode(prefs)
        let decoded = try JSONDecoder().decode(ViewerPreferences.self, from: data)
        XCTAssertEqual(decoded, prefs)

        let legacy = Data(#"{"items":[],"currentIndex":4}"#.utf8)
        let repaired = try JSONDecoder().decode(ViewerPreferences.self, from: legacy).repaired()
        XCTAssertEqual(repaired.currentIndex, 0)
        XCTAssertEqual(repaired.imageDuration, ViewerTuning.defaultImageDuration)
        XCTAssertTrue(repaired.loopOne)

        prefs.remove(id: second.id)
        XCTAssertEqual(prefs.items.map(\.title), ["A", "C"])
        XCTAssertEqual(prefs.currentIndex, 1)

        prefs.append(second)
        XCTAssertEqual(prefs.items.count, 3)
        prefs.move(fromOffsets: IndexSet(integer: 0), toOffset: 2)
        XCTAssertEqual(prefs.items.map(\.title), ["C", "A", "B"])
        XCTAssertEqual(prefs.currentItem?.title, "C")
        XCTAssertFalse(prefs.shuffle)

        let kept = prefs.removingMissing(existing: ["b.jpg"])
        XCTAssertEqual(kept.items.map(\.title), ["B"])

        var rng = LCG(state: 3)
        var shuffled = ViewerPreferences(items: [first, second, third], currentIndex: 1, order: [0, 1, 2])
        shuffled.setShuffle(true, rng: &rng)
        XCTAssertEqual(shuffled.order.first, 1)
        XCTAssertEqual(Set(shuffled.order), Set(0..<3))
        shuffled.setShuffle(false, rng: &rng)
        XCTAssertEqual(shuffled.order, [0, 1, 2])
    }
}

private struct LCG: RandomNumberGenerator {
    var state: UInt64
    mutating func next() -> UInt64 {
        state = state &* 6364136223846793005 &+ 1
        return state
    }
}
