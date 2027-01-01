import UIKit

/// TEMPORARY diagnostic (branch diag/taps): what happens to a tap. Active only under `-uiTesting` with
/// `-uiTestingTapLog <file>`: every touch that reaches a window, the presentation state at that moment,
/// stalls of the main thread and the notes of the views.
enum TapLog {
    private static let queue = DispatchQueue(label: "nextset.taplog")
    private nonisolated(unsafe) static var handle: FileHandle?
    private nonisolated(unsafe) static var formatter = DateFormatter()

    static func note(_ text: @autoclosure () -> String) {
        guard handle != nil else { return }
        let line = text()
        let date = Date()
        queue.async {
            try? handle?.write(contentsOf: Data("\(formatter.string(from: date)) \(line)\n".utf8))
        }
    }

    @MainActor
    static func start() {
        let arguments = ProcessInfo.processInfo.arguments
        guard handle == nil, arguments.contains("-uiTesting"),
              let index = arguments.firstIndex(of: "-uiTestingTapLog"), index + 1 < arguments.count else { return }
        let path = arguments[index + 1]
        if !FileManager.default.fileExists(atPath: path) {
            FileManager.default.createFile(atPath: path, contents: nil)
        }
        handle = FileHandle(forWritingAtPath: path)
        _ = try? handle?.seekToEnd()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = TimeZone(identifier: "UTC")
        formatter.dateFormat = "HH:mm:ss.SSS"
        note("---- app started")

        if let original = class_getInstanceMethod(UIWindow.self, #selector(UIWindow.sendEvent(_:))),
           let logged = class_getInstanceMethod(UIWindow.self, #selector(UIWindow.tapLog_sendEvent(_:))) {
            method_exchangeImplementations(original, logged)
        }
        if let original = class_getInstanceMethod(UIApplication.self, #selector(UIApplication.sendEvent(_:))),
           let logged = class_getInstanceMethod(UIApplication.self, #selector(UIApplication.tapLog_sendEvent(_:))) {
            method_exchangeImplementations(original, logged)
        }
        for name in [UIApplication.willResignActiveNotification, UIApplication.didBecomeActiveNotification] {
            NotificationCenter.default.addObserver(forName: name, object: nil, queue: nil) { note in
                TapLog.note("app \(note.name.rawValue)")
            }
        }
        watchMainThread()
        if arguments.contains("-uiTestingStall") {
            // A slow machine on purpose: the main thread does nothing for 1.2 s of every 2.5 s.
            Timer.scheduledTimer(withTimeInterval: 2.5, repeats: true) { _ in
                TapLog.note("stall begins")
                Thread.sleep(forTimeInterval: 1.2)
                TapLog.note("stall ends")
            }
        }
    }

    private static func watchMainThread() {
        Thread.detachNewThread {
            while true {
                let answered = DispatchSemaphore(value: 0)
                let asked = ProcessInfo.processInfo.systemUptime
                DispatchQueue.main.async { answered.signal() }
                if answered.wait(timeout: .now() + 0.25) == .timedOut {
                    answered.wait()
                    TapLog.note("main thread was busy \(Int((ProcessInfo.processInfo.systemUptime - asked) * 1000)) ms")
                }
                Thread.sleep(forTimeInterval: 0.05)
            }
        }
    }

    @MainActor
    fileprivate static func touches(_ event: UIEvent, in window: UIWindow, delivered: Bool) {
        guard event.type == .touches else { return }
        for touch in event.allTouches ?? [] where touch.window === window || touch.window == nil {
            let phase: String
            switch touch.phase {
            case .began: phase = "began"
            case .ended: phase = "ended"
            case .cancelled: phase = "CANCELLED"
            default: continue
            }
            let point = touch.location(in: window)
            let late = Int((ProcessInfo.processInfo.systemUptime - touch.timestamp) * 1000)
            var line = "touch \(phase) \(delivered ? "delivered" : "arrived") \(ObjectIdentifier(touch).hashValue & 0xffff)"
            line += " at \(Int(point.x)),\(Int(point.y)) late=\(late)ms window=\(type(of: window))"
            if !delivered {
                line += " view=\(chain(touch.view ?? window.hitTest(point, with: nil)))"
                if phase == "began" { line += " screens=\(screens(window.rootViewController))" }
            }
            let recognizers = (touch.gestureRecognizers ?? []).map { recognizer in
                let name = recognizer.name.map { "(\($0))" } ?? ""
                return "\(type(of: recognizer))\(name):\(recognizer.state.rawValue)"
            }
            line += " gestures=[\(recognizers.joined(separator: " "))]"
            note(line)
        }
    }

    @MainActor
    private static func chain(_ view: UIView?) -> String {
        var names: [String] = []
        var current = view
        while let next = current, names.count < 4 {
            names.append(String(String(describing: type(of: next)).prefix(60)))
            current = next.superview
        }
        return names.joined(separator: "<")
    }

    /// The view controllers that matter: what is presented, and whether something is in transition.
    @MainActor
    private static func screens(_ controller: UIViewController?) -> String {
        guard let controller else { return "-" }
        var parts: [String] = []
        func walk(_ controller: UIViewController) {
            if let navigation = controller as? UINavigationController, navigation.viewIfLoaded?.window != nil {
                parts.append("nav(\(navigation.viewControllers.count)\(navigation.transitionCoordinator != nil ? ",moving" : ""))")
            }
            controller.children.forEach(walk)
        }
        var current: UIViewController? = controller
        while let shown = current {
            if shown !== controller {
                parts.append("presented(\(shown.isBeingPresented ? "coming" : shown.isBeingDismissed ? "going" : "up"))")
            }
            walk(shown)
            current = shown.presentedViewController
        }
        return parts.joined(separator: "+")
    }
}

extension UIWindow {
    @objc fileprivate func tapLog_sendEvent(_ event: UIEvent) {
        TapLog.touches(event, in: self, delivered: false)
        tapLog_sendEvent(event)
        TapLog.touches(event, in: self, delivered: true)
    }
}

extension UIApplication {
    @objc fileprivate func tapLog_sendEvent(_ event: UIEvent) {
        if event.type == .touches, let touch = event.allTouches?.first, touch.phase == .began || touch.phase == .ended {
            TapLog.note("application got a touch \(touch.phase == .began ? "began" : "ended") windows=\(touch.window.map { String(describing: type(of: $0)) } ?? "none")")
        }
        tapLog_sendEvent(event)
    }
}
