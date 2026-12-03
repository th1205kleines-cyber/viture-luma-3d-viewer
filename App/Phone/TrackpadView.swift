import LumaCore
import SwiftUI
import UIKit

struct TrackpadView: View {
    @EnvironmentObject private var model: AppModel

    var body: some View {
        ZStack(alignment: .topLeading) {
            TrackpadSurface { event in
                model.handleTrackpad(event)
            }
            .ignoresSafeArea()
            VStack(alignment: .leading, spacing: 10) {
                Text(model.preferences.currentItem?.title ?? "トラックパッド")
                    .lineLimit(1)
                Text("グラスに表示中 · 画面をタッチして操作")
                Button {
                    model.showLibrary = true
                } label: {
                    Text("ライブラリ")
                        .padding(.horizontal, 12)
                        .padding(.vertical, 8)
                        .background(Color.white.opacity(0.08), in: Capsule())
                }
                .buttonStyle(.plain)
            }
            .font(.system(size: 13, weight: .medium, design: .rounded))
            .foregroundStyle(Color.white.opacity(0.28))
            .padding(.top, 18)
            .padding(.leading, 18)
        }
        .background(Color.black)
    }
}

struct TrackpadSurface: UIViewRepresentable {
    var onEvent: (TrackpadEvent) -> Void

    func makeUIView(context: Context) -> TrackpadUIView {
        let view = TrackpadUIView()
        view.onEvent = onEvent
        return view
    }

    func updateUIView(_ uiView: TrackpadUIView, context: Context) {
        uiView.onEvent = onEvent
    }
}

final class TrackpadUIView: UIView, UIGestureRecognizerDelegate {
    var onEvent: ((TrackpadEvent) -> Void)?
    private var lastPinch: CGFloat = 1
    private var pinchActive = false

    override init(frame: CGRect) {
        super.init(frame: frame)
        isMultipleTouchEnabled = true
        backgroundColor = .black
        let pan = UIPanGestureRecognizer(target: self, action: #selector(handlePan(_:)))
        pan.minimumNumberOfTouches = 1
        pan.maximumNumberOfTouches = 1
        pan.delegate = self
        let two = UIPanGestureRecognizer(target: self, action: #selector(handleTwo(_:)))
        two.minimumNumberOfTouches = 2
        two.maximumNumberOfTouches = 2
        two.delegate = self
        let tap = UITapGestureRecognizer(target: self, action: #selector(handleTap))
        let doubleTap = UITapGestureRecognizer(target: self, action: #selector(handleDouble))
        doubleTap.numberOfTapsRequired = 2
        tap.require(toFail: doubleTap)
        let pinch = UIPinchGestureRecognizer(target: self, action: #selector(handlePinch(_:)))
        pinch.delegate = self
        let longPress = UILongPressGestureRecognizer(target: self, action: #selector(handleLong(_:)))
        longPress.minimumPressDuration = 0.45
        longPress.allowableMovement = 14
        [pan, two, tap, doubleTap, pinch, longPress].forEach(addGestureRecognizer)
    }

    required init?(coder: NSCoder) { nil }

    func gestureRecognizer(
        _ gestureRecognizer: UIGestureRecognizer,
        shouldRecognizeSimultaneouslyWith other: UIGestureRecognizer
    ) -> Bool {
        let pair = [gestureRecognizer, other]
        let pinch = pair.contains { $0 is UIPinchGestureRecognizer }
        let twoFingerPan = pair.contains { ($0 as? UIPanGestureRecognizer)?.minimumNumberOfTouches == 2 }
        return pinch && twoFingerPan
    }

    @objc private func handlePan(_ gesture: UIPanGestureRecognizer) {
        if gesture.state == .began {
            gesture.setTranslation(.zero, in: self)
            return
        }
        let translation = gesture.translation(in: self)
        onEvent?(.pointerDelta(dx: translation.x, dy: translation.y))
        gesture.setTranslation(.zero, in: self)
    }

    @objc private func handleTwo(_ gesture: UIPanGestureRecognizer) {
        if gesture.state == .began {
            gesture.setTranslation(.zero, in: self)
            onEvent?(.twoFingerBegan)
            return
        }
        if pinchActive { return }
        let translation = gesture.translation(in: self)
        let velocity = gesture.velocity(in: self)
        if gesture.state == .ended || gesture.state == .cancelled || gesture.state == .failed {
            onEvent?(.twoFingerEnded(
                translationX: translation.x,
                translationY: translation.y,
                velocityX: velocity.x,
                velocityY: velocity.y
            ))
        } else {
            onEvent?(.twoFingerChanged(
                translationX: translation.x,
                translationY: translation.y,
                velocityX: velocity.x,
                velocityY: velocity.y
            ))
        }
    }

    @objc private func handlePinch(_ gesture: UIPinchGestureRecognizer) {
        switch gesture.state {
        case .began:
            lastPinch = gesture.scale
            pinchActive = true
        case .changed:
            let incremental = gesture.scale / max(lastPinch, 0.0001)
            lastPinch = gesture.scale
            if incremental > 0 {
                onEvent?(.pinch(incrementalScale: incremental))
            }
        default:
            pinchActive = false
        }
    }

    @objc private func handleTap() {
        onEvent?(.tap)
    }

    @objc private func handleDouble() {
        onEvent?(.doubleTap)
    }

    @objc private func handleLong(_ gesture: UILongPressGestureRecognizer) {
        if gesture.state == .began {
            onEvent?(.longPress)
        }
    }
}
