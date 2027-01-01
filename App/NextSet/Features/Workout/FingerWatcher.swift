import SwiftUI
import UIKit
import UIKit.UIGestureRecognizerSubclass

/// Tells whether a finger is on the workout screen, whatever it touches, and where it came down. It takes no touch away
/// from anything.
///
/// A rest that ends by itself waits for the finger (contract 4.8), and the window of the rest closes when somebody touches
/// something else. A sheet on top has its own fingers: they do not count.
struct FingerWatcher: UIViewRepresentable {
    /// A finger came down at this point of the view.
    let onTouch: (CGPoint) -> Void
    let onChange: (Bool) -> Void

    func makeUIView(context: Context) -> WatchView {
        let view = WatchView()
        view.isUserInteractionEnabled = false
        return view
    }

    func updateUIView(_ view: WatchView, context: Context) {
        view.finger.onTouch = onTouch
        view.finger.onChange = onChange
    }

    static func dismantleUIView(_ view: WatchView, coordinator: ()) { view.detach() }

    final class WatchView: UIView {
        let finger = Finger()

        override func didMoveToWindow() {
            super.didMoveToWindow()
            detach()
            guard window != nil else { return }
            finger.place = self
            // The view of the whole screen: a sheet on top of it has another one.
            var responder: UIResponder? = next
            while let current = responder, !(current is UIViewController) { responder = current.next }
            var controller = responder as? UIViewController
            while let parent = controller?.parent { controller = parent }
            (controller?.view ?? superview)?.addGestureRecognizer(finger)
        }

        func detach() {
            finger.view?.removeGestureRecognizer(finger)
            finger.forget()
        }
    }

    /// It never recognises anything, so nothing waits for it and nothing ends it.
    final class Finger: UIGestureRecognizer, UIGestureRecognizerDelegate {
        weak var place: UIView?
        var onTouch: (CGPoint) -> Void = { _ in }
        var onChange: (Bool) -> Void = { _ in }
        private var fingers: Set<UITouch> = []

        init() {
            super.init(target: nil, action: nil)
            cancelsTouchesInView = false
            delaysTouchesBegan = false
            delaysTouchesEnded = false
            delegate = self
        }

        override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent) {
            let isFirst = fingers.isEmpty
            fingers.formUnion(touches)
            if let place, let touch = touches.first { onTouch(touch.location(in: place)) }
            if isFirst { onChange(true) }
        }

        override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent) { lift(touches) }
        override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent) { lift(touches) }

        override func reset() {
            super.reset()
            lift(fingers)
        }

        private func lift(_ touches: Set<UITouch>) {
            guard !fingers.isEmpty else { return }
            fingers.subtract(touches)
            if fingers.isEmpty {
                onChange(false)
                if state == .possible { state = .failed }
            }
        }

        func forget() {
            guard !fingers.isEmpty else { return }
            fingers = []
            onChange(false)
        }

        override func canPrevent(_ other: UIGestureRecognizer) -> Bool { false }
        override func canBePrevented(by other: UIGestureRecognizer) -> Bool { false }

        func gestureRecognizer(_ recognizer: UIGestureRecognizer, shouldRecognizeSimultaneouslyWith other: UIGestureRecognizer) -> Bool { true }
    }
}
