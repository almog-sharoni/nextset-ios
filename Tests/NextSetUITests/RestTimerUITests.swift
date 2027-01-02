import XCTest

/// The service behind the rest (docs/SPEC.md, "Rest timer"): the end of a rest, a relaunch in the middle of a rest, the timer of a workout that is discarded, the hint in Settings when notifications are
/// refused, and, with the real services, the permission prompt, the notification and the Live Activity.
///
/// The timer is started and shown through the seam gallery (in the settings, `-uiTestingGallery`), which calls the same
/// `services.restTimer` as the workout screen. The tests in the middle look at the rest on the screen of the workout itself: its window, its line, and what happens when it ends.
final class RestTimerUITests: XCTestCase {
    /// The launch argument that turns on the real notification centre and the real Live Activity.
    private static let systemAlerts = ["-uiTestingTimerAlerts", "system"]

    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    // MARK: Helpers

    /// Launches with the seam gallery and opens it.
    @MainActor
    private func openSeams(_ launch: UITestLaunch) -> XCUIApplication? {
        var launch = launch
        launch.showsGallery = true
        let app = launchApp(launch)
        guard require(app.tabBars.firstMatch, in: app, "tab bar", timeout: Self.launchTimeout) else { return nil }
        return openSeams(in: app) ? app : nil
    }

    /// Opens the seam gallery behind the settings of a running app.
    @MainActor
    private func openSeams(in app: XCUIApplication) -> Bool {
        XCTAssertTrue(app.openScreen(.seams), "The seam gallery opens")
        return require(app.element("screen.seams"), in: app, "seam gallery")
    }

    /// Taps a control of the gallery, scrolling to it first.
    @MainActor
    private func tapGallery(_ identifier: String, in app: XCUIApplication) -> Bool {
        let control = app.element(identifier)
        guard reveal(control, in: app, identifier) else { return false }
        control.tap()
        return true
    }

    /// Asks the gallery what the system holds for the rest timer, until it says `expected`.
    @MainActor
    private func restNotificationStatus(in app: XCUIApplication, containing expected: String) -> String {
        let row = app.element("seams.restTimer.notification")
        guard reveal(row, in: app, "notification status row") else { return "no status row" }
        for _ in 0..<5 {
            row.tap()
            Thread.sleep(forTimeInterval: 1)
            if row.label.contains(expected) { break }
        }
        return row.label
    }

    /// Scrolls until `element` can be tapped: down the list first, then back up.
    @MainActor
    private func reveal(_ element: XCUIElement, in app: XCUIApplication, _ what: String) -> Bool {
        if element.waitForExistence(timeout: 2), element.isHittable { return true }
        if app.scrollUp(to: element, maxSwipes: 6) { return true }
        var swipes = 0
        while !(element.exists && element.isHittable) && swipes < 8 {
            app.swipeDown(velocity: .slow)
            swipes += 1
        }
        return require(element, in: app, what) && element.isHittable
    }

    private func value(of element: XCUIElement) -> String {
        element.value as? String ?? ""
    }

    /// The seconds in "1 minute, 30 seconds", "2 minutes" or "45 seconds".
    private func seconds(in words: String) -> TimeInterval {
        words.components(separatedBy: ", ").reduce(0) { total, part in
            let number = TimeInterval(part.prefix { $0.isNumber }) ?? 0
            return total + (part.contains("minute") ? number * 60 : number)
        }
    }

    /// Saves a line of text in the test result (exported by CI as `<name>.txt`).
    private func attachNote(_ text: String, named name: String) {
        let attachment = XCTAttachment(string: text)
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
        print("NOTE \(name): \(text)")
    }

    /// Answers the system's notification prompt when it is on screen.
    /// - Returns: `true` when the prompt was there.
    @MainActor
    private func allowNotifications(_ springboard: XCUIApplication, timeout: TimeInterval) -> Bool {
        let alert = springboard.alerts.firstMatch
        guard alert.waitForExistence(timeout: timeout) else { return false }
        attachReducedScreenshot(named: "resttimer-system-permission-prompt")
        let allow = alert.buttons["Allow"].firstMatch
        if allow.exists {
            allow.tap()
        } else {
            // Another system language: the button that allows is the last one.
            alert.buttons.element(boundBy: alert.buttons.count - 1).tap()
        }
        return true
    }

    // MARK: The timer

    /// With the real clock the bar counts down, and a running rest is still there after a relaunch.
    @MainActor
    func testCountsDownAndSurvivesARelaunch() throws {
        guard let app = openSeams(UITestLaunch(language: .english)) else { return }
        guard tapGallery("seams.restTimer.start", in: app) else { return }
        let remaining = app.element("restTimer.remaining")
        guard require(remaining, in: app, "time left") else { return }
        let first = value(of: remaining)
        let changed = XCTNSPredicateExpectation(
            predicate: NSPredicate { _, _ in (remaining.value as? String ?? "") != first },
            object: nil
        )
        XCTAssertEqual(XCTWaiter().wait(for: [changed], timeout: 10), .completed, "The time left changes: \(first)")
        XCTAssertFalse(value(of: remaining).contains("30 seconds"), "Less than 1:30 is left: \(value(of: remaining))")

        // +30 in the middle of the rest: more than 1:30 again.
        app.buttons["restTimer.extend"].firstMatch.tap()
        let extended = value(of: remaining)
        let readAt = Date()
        XCTAssertTrue(extended.contains("1 minute"), "After +30: \(extended)")

        guard let relaunched = openSeams(UITestLaunch(language: .english, keepsData: true)) else { return }
        guard require(relaunched.element("restTimer.bar"), in: relaunched, "rest timer bar after a relaunch") else { return }
        // The rest went on while the app was closed: what is left is what the clock says. (Measured, not
        // assumed: a slow simulator needs a minute for the relaunch.)
        let afterRelaunch = value(of: relaunched.element("restTimer.remaining"))
        let expected = seconds(in: extended) - Date().timeIntervalSince(readAt)
        XCTAssertEqual(seconds(in: afterRelaunch), expected, accuracy: 6, "Before: \(extended), after a relaunch: \(afterRelaunch)")
        relaunched.buttons["restTimer.skip"].firstMatch.tap()
        XCTAssertTrue(relaunched.element("restTimer.bar").waitForNonExistence(timeout: 5))

        // A skipped rest does not come back.
        guard let again = openSeams(UITestLaunch(language: .english, keepsData: true)) else { return }
        XCTAssertFalse(again.element("restTimer.bar").exists, "No bar after a skip and a relaunch")
    }

    /// A rest that runs to its end in front of the user: the bar says "Rest over" and goes away by
    /// itself after a few seconds. Nothing is left after a relaunch.
    @MainActor
    func testRestEndsAndTheMessageGoesAwayByItself() throws {
        guard let app = openSeams(UITestLaunch(language: .english)) else { return }
        let bar = app.element("restTimer.bar")
        guard tapGallery("seams.restTimer.short", in: app) else { return }
        guard require(bar, in: app, "rest timer bar") else { return }

        let over = app.element("restTimer.over")
        guard require(over, in: app, "rest over message after four seconds", timeout: 15) else { return }
        XCTAssertFalse(app.buttons["restTimer.skip"].firstMatch.exists)
        XCTAssertTrue(bar.waitForNonExistence(timeout: 25), "\"Rest over\" leaves after a few seconds")

        // The next rest starts as usual.
        guard tapGallery("seams.restTimer.start", in: app) else { return }
        guard require(app.element("restTimer.remaining"), in: app, "time left of the next rest") else { return }
        app.buttons["restTimer.skip"].firstMatch.tap()
        XCTAssertTrue(bar.waitForNonExistence(timeout: 5))

        // A rest that ended while the app was closed leaves no old message.
        guard tapGallery("seams.restTimer.short", in: app) else { return }
        guard require(bar, in: app, "rest timer bar") else { return }
        app.terminate()
        Thread.sleep(forTimeInterval: 5)
        guard let relaunched = openSeams(UITestLaunch(language: .english, keepsData: true)) else { return }
        XCTAssertFalse(relaunched.element("restTimer.bar").exists, "No old \"Rest over\" after a relaunch")
    }

    /// The rest of a workout goes when that workout is discarded, whoever discards it.
    @MainActor
    func testTimerGoesWithItsWorkout() throws {
        var launch = UITestLaunch(language: .english, data: .openWorkout)
        launch.showsGallery = true
        let app = launchApp(launch)
        guard require(app.element("screen.workout"), in: app, "open workout at launch", timeout: Self.launchTimeout) else { return }
        WorkoutPage(app).hideWorkout()
        guard require(app.tabBars.firstMatch, in: app, "tab bar") else { return }
        guard openSeams(in: app) else { return }

        let bar = app.element("restTimer.bar")
        guard tapGallery("seams.restTimer.startForWorkout", in: app) else { return }
        guard require(bar, in: app, "rest timer bar of the open workout") else { return }
        attachReducedScreenshot(named: "resttimer-en-light-with-workout")

        guard tapGallery("seams.workout.discard", in: app) else { return }
        XCTAssertTrue(bar.waitForNonExistence(timeout: 8), "The timer goes with its workout")

        // A rest that belongs to no workout stays when nothing is open.
        guard tapGallery("seams.restTimer.start", in: app) else { return }
        guard require(bar, in: app, "rest timer bar without a workout") else { return }
        app.buttons["restTimer.skip"].firstMatch.tap()
    }

    // MARK: Languages, appearance, text size

    // MARK: Settings

    /// Settings say so when notifications are refused, in both languages; without that there is no hint.
    @MainActor
    func testSettingsHintWhenNotificationsAreRefused() throws {
        let plain = launchApp(UITestLaunch(language: .english))
        guard require(plain.tabBars.firstMatch, in: plain, "tab bar", timeout: Self.launchTimeout) else { return }
        guard plain.openScreen(.settings) else { return XCTFail("Settings did not open") }
        XCTAssertTrue(plain.scrollUp(to: plain.switches["settings.haptics"].firstMatch))
        XCTAssertFalse(plain.element("settings.timerNotificationsOff").exists, "No hint while nothing is refused")
        XCTAssertFalse(plain.element("settings.timerAlerts.openSettings").exists)

        let expected: [(UITestLanguage, String, String)] = [
            (.english, "Notifications are off", "Turn on in iPhone Settings"),
            (.hebrew, "ההתראות כבויות", "הפעלה בהגדרות ה-iPhone"),
        ]
        for (language, title, button) in expected {
            let app = launchApp(UITestLaunch(language: language, extraArguments: ["-uiTestingTimerAlerts", "denied"]))
            guard require(app.tabBars.firstMatch, in: app, "tab bar", timeout: Self.launchTimeout) else { return }
            guard app.openScreen(.settings) else { return XCTFail("Settings did not open") }
            let open = app.buttons["settings.timerAlerts.openSettings"].firstMatch
            XCTAssertTrue(app.scrollUp(to: open), "The button under the hint can be reached (\(language.code))")
            let hint = app.element("settings.timerNotificationsOff")
            guard require(hint, in: app, "hint that notifications are off") else { return }
            XCTAssertTrue(hint.label.contains(title), "hint (\(language.code)): \(hint.label)")
            XCTAssertTrue(open.label.contains(button), "button (\(language.code)): \(open.label)")
            XCTAssertGreaterThanOrEqual(open.frame.height, 44)
            XCTAssertFalse(app.element("settings.timerLiveActivitiesOff").exists)
            attachScreenshot(named: "resttimer-settings-hint-\(language.code)")
        }
    }

    /// "Ring like an alarm" is off by default, is saved when switched and kept over a relaunch; when
    /// alarms are refused, Settings say so (Hebrew).
    @MainActor
    func testLoudAlertSwitch() throws {
        let app = launchApp(UITestLaunch(language: .english))
        guard require(app.tabBars.firstMatch, in: app, "tab bar", timeout: Self.launchTimeout) else { return }
        guard app.openScreen(.settings) else { return XCTFail("Settings did not open") }
        let toggle = app.switches["settings.timerLoudAlert"].firstMatch
        XCTAssertTrue(app.scrollUp(to: toggle), "The loud alert switch can be reached")
        XCTAssertEqual(toggle.value as? String, "0", "Off by default")
        XCTAssertTrue(toggle.label.contains("Ring like an alarm"), "label: \(toggle.label)")
        XCTAssertGreaterThanOrEqual(toggle.frame.height, 44)
        XCTAssertEqual(app.flipSwitch("settings.timerLoudAlert"), "1")
        XCTAssertFalse(app.element("settings.timerAlarmsOff").exists, "No hint while alarms are allowed")
        attachScreenshot(named: "resttimer-settings-loud-alert-en")

        let relaunched = launchApp(UITestLaunch(language: .english, keepsData: true))
        guard require(relaunched.tabBars.firstMatch, in: relaunched, "tab bar", timeout: Self.launchTimeout) else { return }
        guard relaunched.openScreen(.settings) else { return XCTFail("Settings did not open") }
        let kept = relaunched.switches["settings.timerLoudAlert"].firstMatch
        XCTAssertTrue(relaunched.scrollUp(to: kept))
        XCTAssertEqual(kept.value as? String, "1", "The switch is kept over a relaunch")
        XCTAssertEqual(relaunched.flipSwitch("settings.timerLoudAlert"), "0")

        // Alarms refused: the wish stays and a hint says what is missing.
        let refused = launchApp(UITestLaunch(language: .hebrew, extraArguments: ["-uiTestingTimerAlerts", "denied"]))
        guard require(refused.tabBars.firstMatch, in: refused, "tab bar", timeout: Self.launchTimeout) else { return }
        guard refused.openScreen(.settings) else { return XCTFail("Settings did not open") }
        let hebrew = refused.switches["settings.timerLoudAlert"].firstMatch
        XCTAssertTrue(refused.scrollUp(to: hebrew))
        XCTAssertTrue(hebrew.label.contains("צלצול כמו שעון מעורר"), "label: \(hebrew.label)")
        XCTAssertFalse(refused.element("settings.timerAlarmsOff").exists, "No hint about alarms while the switch is off")
        XCTAssertEqual(refused.flipSwitch("settings.timerLoudAlert"), "1")
        let hint = refused.element("settings.timerAlarmsOff")
        guard require(hint, in: refused, "hint that alarms are not allowed") else { return }
        XCTAssertTrue(hint.label.contains("אין הרשאה לשעון מעורר"), "hint: \(hint.label)")
        refused.scrollUp(to: refused.buttons["settings.timerAlerts.openSettings"].firstMatch)
        attachScreenshot(named: "resttimer-settings-loud-alert-refused-he")
    }

    // MARK: The real services

    /// With the real notification centre and ActivityKit: nothing is asked before the first rest, the
    /// first rest shows the system's prompt, and the timer runs on whatever the answer is. Leaving the
    /// app shows the Live Activity; a rest that ends meanwhile is "over" when the user comes back.
    ///
    /// What the simulator shows outside the app (Dynamic Island, Lock Screen, notification banner) is
    /// saved as screenshots and notes; the assertions are about the app.
    @MainActor
    func testFirstRestAsksForNotificationsAndTheRestEndsOutsideTheApp() throws {
        let springboard = XCUIApplication(bundleIdentifier: "com.apple.springboard")
        guard let app = openSeams(UITestLaunch(language: .english, extraArguments: Self.systemAlerts)) else { return }
        XCTAssertFalse(springboard.alerts.firstMatch.waitForExistence(timeout: 3), "Nothing is asked before the first rest")

        let bar = app.element("restTimer.bar")
        guard tapGallery("seams.restTimer.start", in: app) else { return }
        let wasAsked = allowNotifications(springboard, timeout: 8)
        attachNote(wasAsked ? "prompt shown and allowed" : "no prompt (already answered on this simulator)", named: "resttimer-system-prompt")
        guard require(bar, in: app, "rest timer bar after the prompt") else { return }
        XCTAssertTrue(app.element("restTimer.remaining").exists, "The rest runs whatever the answer")
        XCTAssertFalse(springboard.alerts.firstMatch.exists)
        // The system holds one notification, for the end of this rest.
        let scheduled = restNotificationStatus(in: app, containing: "pending 1,")
        attachNote(scheduled, named: "resttimer-system-notification-pending")
        XCTAssertTrue(scheduled.contains("pending 1,"), scheduled)

        // Outside the app: the Dynamic Island.
        XCUIDevice.shared.press(.home)
        let island = springboard.otherElements
            .matching(NSPredicate(format: "identifier CONTAINS %@", "WidgetRenderer-Activities")).firstMatch
        let hasActivity = island.waitForExistence(timeout: 10)
        // The widget extension draws the island a moment after the system made room for it.
        Thread.sleep(forTimeInterval: 5)
        attachScreenshot(named: "resttimer-system-island-compact")
        attachHierarchy(of: springboard, named: "resttimer-system-springboard-running")
        attachNote(
            hasActivity ? "the system shows a Live Activity in the island, frame \(island.frame)" : "no Live Activity in the island",
            named: "resttimer-system-island"
        )

        // Back in the app the rest still runs; a second rest asks nothing.
        app.activate()
        guard require(bar, in: app, "rest timer bar after coming back") else { return }
        app.buttons["restTimer.skip"].firstMatch.tap()
        XCTAssertTrue(bar.waitForNonExistence(timeout: 5))
        let afterSkip = restNotificationStatus(in: app, containing: "pending 0,")
        XCTAssertTrue(afterSkip.contains("pending 0,"), afterSkip)

        // A short rest that ends while the app is in the background.
        guard tapGallery("seams.restTimer.short", in: app) else { return }
        XCTAssertFalse(springboard.alerts.firstMatch.waitForExistence(timeout: 1), "The second rest asks nothing")
        XCUIDevice.shared.press(.home)
        // The Live Activity is asked for after the notification: seeing it says both were on time.
        let shortRestActivity = island.waitForExistence(timeout: 1.5)
        let restOver = springboard.descendants(matching: .any)
            .matching(NSPredicate(format: "label CONTAINS[c] %@", "Rest over")).firstMatch
        // The simulator of CI delivers late at times: waited for long, and only noted.
        let pressedHome = Date()
        let sawRestOver = restOver.waitForExistence(timeout: 45)
        attachScreenshot(named: "resttimer-system-over-outside")
        attachHierarchy(of: springboard, named: "resttimer-system-springboard-over")
        var outside = sawRestOver
            ? "springboard shows 'Rest over': \(restOver.elementType.rawValue) \(restOver.identifier)"
            : "springboard shows no 'Rest over'"
        outside += "; Live Activity of the short rest in the island before its end: \(shortRestActivity)"
        if !sawRestOver {
            // No banner was seen: is the notification in Notification Centre?
            let top = springboard.coordinate(withNormalizedOffset: CGVector(dx: 0.2, dy: 0.0))
            top.press(forDuration: 0.1, thenDragTo: springboard.coordinate(withNormalizedOffset: CGVector(dx: 0.2, dy: 0.85)))
            let listed = restOver.waitForExistence(timeout: 4)
            attachScreenshot(named: "resttimer-system-notification-centre")
            outside += "; in Notification Centre: \(listed)"
            XCUIDevice.shared.press(.home)
        }
        outside += "; looked for \(Int(Date().timeIntervalSince(pressedHome))) s"
        attachNote(outside, named: "resttimer-system-over-outside")

        // Back in the app: "Rest over" for a few seconds, then nothing.
        app.activate()
        guard require(app.element("restTimer.over"), in: app, "rest over message after coming back") else { return }
        attachReducedScreenshot(named: "resttimer-system-over-in-app")
        XCTAssertTrue(bar.waitForNonExistence(timeout: 25), "\"Rest over\" leaves after a few seconds")
    }

    // MARK: The rest on the screen of the workout

    /// The window: times, fifteen seconds, only now or always, and a time that has passed already (contract 4.6).
    @MainActor
    func testTheWindowOfTheRest() throws {
        guard let page = openWorkoutPage() else { return }
        tapDial(page)
        answer(page, 2)
        XCTAssertEqual(left(page), 150)
        page.clock.tap()
        guard require(page.restTime(150), in: page.app, "the window") else { return }
        XCTAssertTrue(page.restTime(150).isSelected)
        XCTAssertFalse(page.startNow.exists && page.startNow.isHittable && page.startNow.frame.intersects(page.restTime(60).frame))
        page.restTime(180).tap()
        XCTAssertTrue(comesTrue { self.left(page) == 180 }, spokenValue(page.clock))
        page.longerRest.tap()
        XCTAssertTrue(comesTrue { self.left(page) == 195 }, spokenValue(page.clock))
        page.shorterRest.tap()
        page.shorterRest.tap()
        XCTAssertTrue(comesTrue { self.left(page) == 165 }, spokenValue(page.clock))
        page.always.tap()
        XCTAssertTrue(comesTrue { page.always.isSelected })
        Thread.sleep(forTimeInterval: 0.5)
        attachReducedScreenshot(named: "rest-window-always")
        XCTAssertTrue(page.undoToast.exists, "Rest changed")
        XCTAssertLessThanOrEqual(page.undoToast.frame.maxY, page.restTime(60).frame.minY, "The message covers none of the times")
        // A tap beside it closes it.
        page.app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.985)).tap()
        XCTAssertTrue(page.restTime(60).waitForNonExistence(timeout: 5))
        XCTAssertTrue(page.clock.exists, "Only the window closed")

        // For good: the next set of this exercise rests as long.
        goOn(page)
        tapDial(page)
        guard waitForKeys(page) else { return }
        XCTAssertEqual(left(page), 165)

        // Seventy seconds later a minute is long over.
        var later = workoutLaunch(now: "2026-03-15T09:31:10Z")
        later.data = .examplePlan
        later.keepsData = true
        later.extraArguments = []
        let after = WorkoutPage(launchApp(later))
        guard require(after.clock, in: after.app, "the rest", timeout: Self.launchTimeout) else { return }
        Thread.sleep(forTimeInterval: 1)
        after.clock.tap()
        guard require(after.restTime(60), in: after.app, "the window again") else { return }
        after.restTime(60).tap()
        XCTAssertTrue(after.dial.waitForExistence(timeout: 5), "That rest is over")
        XCTAssertTrue(after.dial.label.hasPrefix("Done, set 3"), after.dial.label)
    }

    /// Twenty minutes after the last set: when did this one end? (4.5)
    @MainActor
    func testDidItEarlier() throws {
        guard let page = openWorkoutPage() else { return }
        tapDial(page)
        answer(page, 2)
        var later = workoutLaunch(now: "2026-03-15T09:50:00Z")
        later.data = .examplePlan
        later.keepsData = true
        // With a clock that stands still the rest would never be over.
        later.extraArguments = ["-uiTestingClockRuns"]
        let after = WorkoutPage(launchApp(later))
        guard require(after.dial, in: after.app, "the next set", timeout: Self.launchTimeout) else { return }
        XCTAssertTrue(spokenLabel(after.status).hasPrefix("Waiting 17 min"), spokenLabel(after.status))
        Thread.sleep(forTimeInterval: 1)
        tapDial(after)
        let keep = after.app.element("workout.line.keep")
        guard require(keep, in: after.app, "the line") else { return }
        Thread.sleep(forTimeInterval: 0.6)
        attachReducedScreenshot(named: "rest-line-late")
        let before = spokenValue(after.clock)
        keep.tap()
        XCTAssertTrue(comesTrue { self.spokenValue(after.clock) != before || !after.clock.exists }, before)
        XCTAssertTrue(keep.waitForNonExistence(timeout: 5))
        // Three minutes ago: its rest of two and a half is over, and the page of the next set comes by itself.
        XCTAssertTrue(after.dial.waitForExistence(timeout: 5), "the rest is over")
        XCTAssertTrue(after.dial.label.hasPrefix("Done, set 3"), after.dial.label)
        attachReducedScreenshot(named: "rest-line-late-taken")
    }

    /// Chest Press, Pulldown, Chest Press: they take turns, it is said once, and Stop ends it (4.5, 4.14).
    @MainActor
    func testTakingTurnsAndTheOtherRest() throws {
        guard let page = openWorkoutPage() else { return }
        let first = spokenLabel(page.exerciseName)
        tapDial(page)
        answer(page, 2)
        XCTAssertTrue(page.openList())
        page.row(2).tap()
        XCTAssertTrue(page.waitForListToClose())
        guard require(page.dial, in: page.app, "the other exercise") else { return }
        XCTAssertNotEqual(spokenLabel(page.exerciseName), first)
        XCTAssertEqual(spokenLabel(page.status), "Chest Press Machine, rest 2:30")
        Thread.sleep(forTimeInterval: 0.8)
        attachReducedScreenshot(named: "rest-other-exercise")
        // The line leads back, and the rest stands there as it was.
        page.status.tap()
        guard require(page.clock, in: page.app, "the rest again") else { return }
        XCTAssertEqual(spokenLabel(page.exerciseName), first)
        XCTAssertEqual(spokenLabel(page.chosenAnswer), "Could do 2 more")
        goOn(page)

        XCTAssertTrue(page.openList())
        page.row(2).tap()
        XCTAssertTrue(page.waitForListToClose())
        Thread.sleep(forTimeInterval: 0.8)
        tapDial(page)
        guard require(page.clock, in: page.app, "the rest of the second exercise") else { return }
        answer(page, 2)
        // Back to the first one: from this set on they take turns.
        XCTAssertTrue(page.openList())
        page.row(1).tap()
        XCTAssertTrue(page.waitForListToClose())
        guard require(page.dial, in: page.app, "the first exercise") else { return }
        XCTAssertEqual(spokenLabel(page.exerciseName), first)
        Thread.sleep(forTimeInterval: 0.8)
        tapDial(page)
        let stop = page.app.element("workout.line.stop")
        guard require(stop, in: page.app, "Taking turns") else { return }
        Thread.sleep(forTimeInterval: 0.8)
        attachReducedScreenshot(named: "rest-line-turns")
        let news = page.app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH 'Taking turns'")).firstMatch
        XCTAssertEqual(spokenLabel(news), "Taking turns with Wide Grip Lat Pulldown.", "It names the other one")
        stop.tap()
        XCTAssertTrue(stop.waitForNonExistence(timeout: 5))
    }

    // MARK: What is open or held when the rest ends (contract 4.8)

    /// A rest of a minute with so many seconds left on a clock that runs. They count from the launch of the app.
    @MainActor
    private func restNearItsEnd(_ seconds: Int, answered: Bool = true) -> WorkoutPage? {
        guard let page = openWorkoutPage() else { return nil }
        tapDial(page)
        if answered { answer(page, 2) }
        guard require(page.clock, in: page.app, "the rest") else { return nil }
        Thread.sleep(forTimeInterval: 0.6)
        page.clock.tap()
        guard require(page.restTime(60), in: page.app, "the window") else { return nil }
        page.restTime(60).tap()
        XCTAssertTrue(comesTrue { self.spokenValue(page.clock) == "1 minute" }, spokenValue(page.clock))
        var later = workoutLaunch(now: String(format: "2026-03-15T09:30:%02dZ", 60 - seconds), ["-uiTestingClockRuns"])
        later.data = .examplePlan
        later.keepsData = true
        later.extraArguments = ["-uiTestingClockRuns"]
        let after = WorkoutPage(launchApp(later))
        guard require(after.clock, in: after.app, "the rest after the launch", timeout: Self.launchTimeout) else { return nil }
        return after
    }

    /// The seconds that the clock shows.
    @MainActor
    private func left(_ page: WorkoutPage) -> TimeInterval { seconds(in: spokenValue(page.clock)) }

    @MainActor
    private func expectSecondSet(_ page: WorkoutPage, _ when: String, file: StaticString = #filePath, line: UInt = #line) {
        XCTAssertTrue(page.dial.waitForExistence(timeout: 6), when, file: file, line: line)
        XCTAssertTrue(page.dial.label.hasPrefix("Done, set 2"), page.dial.label, file: file, line: line)
        XCTAssertFalse(page.clock.exists, when, file: file, line: line)
    }

    @MainActor
    func testRestEndsByItselfAndWithTheWindowOpen() throws {
        guard let page = restNearItsEnd(25) else { return }
        page.clock.tap()
        guard require(page.restTime(60), in: page.app, "the window") else { return }
        XCTAssertTrue(page.dial.waitForExistence(timeout: 40))
        expectSecondSet(page, "the window closes at the end")
        XCTAssertTrue(page.restTime(60).waitForNonExistence(timeout: 3))
        attachReducedScreenshot(named: "rest-end-by-itself")
    }

    @MainActor
    func testRestEndsUnderAFingerOnAKey() throws {
        guard let page = restNearItsEnd(30, answered: false), waitForKeys(page) else { return }
        page.answer(3).press(forDuration: left(page) + 3)
        expectSecondSet(page, "the next set comes when the finger leaves")
        // The lift counted.
        page.marks.tap()
        guard require(page.changeSet, in: page.app, "change a set") else { return }
        XCTAssertTrue(comesTrue { page.app.element("answer.3").isSelected }, "The answer was stored")
    }

    @MainActor
    func testRestEndsUnderAFingerOnTheNumber() throws {
        guard let page = restNearItsEnd(30) else { return }
        let number = reps(page.number)
        let middle = page.number.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
        middle.press(
            forDuration: 0.1, thenDragTo: middle.withOffset(CGVector(dx: page.app.frame.width / 2 - 40, dy: 0)), withVelocity: 300,
            thenHoldForDuration: left(page) + 3
        )
        expectSecondSet(page, "the next set comes when the finger leaves")
        XCTAssertEqual(page.marks.value as? String, "\(number - 1)", "The number of the moment the finger left")
    }

    /// A longer rest by the finger that waited: it goes on.
    @MainActor
    func testRestEndsUnderAFingerOnPlus() throws {
        guard let page = restNearItsEnd(35) else { return }
        page.clock.tap()
        guard require(page.longerRest, in: page.app, "plus") else { return }
        page.longerRest.press(forDuration: 0.1)
        XCTAssertTrue(comesTrue { self.left(page) > 20 }, spokenValue(page.clock))
        // Minus held until nothing is left, then the finger goes: the rest is over.
        page.shorterRest.press(forDuration: 2.5)
        expectSecondSet(page, "over when minus is let go")
    }

    @MainActor
    func testRestEndsBehindTheList() throws {
        guard let page = restNearItsEnd(30) else { return }
        let seconds = left(page)
        XCTAssertTrue(page.openList())
        Thread.sleep(forTimeInterval: seconds + 3)
        XCTAssertTrue(page.list.exists, "What is open stays open")
        page.closeSheet.tap()
        XCTAssertTrue(page.waitForListToClose())
        expectSecondSet(page, "the next set stands behind the list")
    }

    // MARK: Outside the app

    /// The rest of a real workout outside the app: picture, name and next set in the colour of the workout, in the
    /// island, held down, and on the Lock Screen (drawings 73 and 74). What the system shows is saved as pictures.
    @MainActor
    func testTheRestOfAWorkoutOutsideTheApp() throws {
        let springboard = XCUIApplication(bundleIdentifier: "com.apple.springboard")
        var launch = UITestLaunch(language: .english, data: .history)
        launch.extraArguments = Self.systemAlerts + ["-uiTestingOpenWorkout"]
        let app = launchApp(launch)
        let main = WorkoutPage(app).dial
        guard require(main, in: app, "the dial", timeout: Self.launchTimeout) else { return }
        main.tap()
        _ = allowNotifications(springboard, timeout: 8)
        guard require(app.element("workout.rest"), in: app, "rest") else { return }

        XCUIDevice.shared.press(.home)
        let island = springboard.otherElements
            .matching(NSPredicate(format: "identifier CONTAINS %@", "WidgetRenderer-Activities")).firstMatch
        let isShown = island.waitForExistence(timeout: 10)
        Thread.sleep(forTimeInterval: 4)
        attachReducedScreenshot(named: "resttimer-workout-island")
        if isShown {
            island.press(forDuration: 1.2)
            Thread.sleep(forTimeInterval: 1.5)
            attachReducedScreenshot(named: "resttimer-workout-island-held")
            let skip = springboard.buttons["Skip rest"].firstMatch
            // A busy simulator opens the island first and draws what is in it several seconds later.
            XCTAssertTrue(skip.waitForExistence(timeout: 15), "The held island shows its buttons")
            springboard.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.9)).tap()
            Thread.sleep(forTimeInterval: 1)
        }
        XCUIDevice.shared.press(.home)
        let top = springboard.coordinate(withNormalizedOffset: CGVector(dx: 0.2, dy: 0.0))
        top.press(forDuration: 0.1, thenDragTo: springboard.coordinate(withNormalizedOffset: CGVector(dx: 0.2, dy: 0.85)))
        Thread.sleep(forTimeInterval: 2)
        attachReducedScreenshot(named: "resttimer-workout-lock-screen")
        attachNote("island: \(isShown)", named: "resttimer-workout-outside")

        XCUIDevice.shared.press(.home)
        app.activate()
        XCTAssertTrue(app.element("workout.rest").waitForExistence(timeout: 8), "The rest goes on in the workout")
    }

    /// "Ring like an alarm" with the real alarm service (AlarmKit): switching it on is the moment the
    /// system asks about alarms, and a rest then ends with an alarm.
    ///
    /// What the system does (its prompt, the alarm on screen) differs between simulators and cannot be
    /// asserted: it is saved as notes and screenshots. The assertions are about the app.
    @MainActor
    func testLoudAlertWithTheRealAlarmService() throws {
        let launch = UITestLaunch(language: .english, data: .history, extraArguments: Self.systemAlerts)
        guard let app = openSeams(launch) else { return }
        let springboard = XCUIApplication(bundleIdentifier: "com.apple.springboard")
        XCTAssertFalse(springboard.alerts.firstMatch.waitForExistence(timeout: 2), "Nothing is asked at launch")

        // Settings: switching the loud alert on asks for the permission.
        guard app.openScreen(.settings) else { return XCTFail("Settings did not open") }
        let toggle = app.switches["settings.timerLoudAlert"].firstMatch
        XCTAssertTrue(app.scrollUp(to: toggle), "The loud alert switch can be reached")
        XCTAssertEqual(toggle.value as? String, "0", "Off by default")
        XCTAssertEqual(app.flipSwitch("settings.timerLoudAlert"), "1")
        let prompt = springboard.alerts.firstMatch
        if prompt.waitForExistence(timeout: 8) {
            let buttons = prompt.buttons.allElementsBoundByIndex.map(\.label).joined(separator: " | ")
            let texts = prompt.staticTexts.allElementsBoundByIndex.map(\.label).joined(separator: " / ")
            attachNote("alarm prompt: \(prompt.label) / \(texts) / buttons: \(buttons)", named: "resttimer-system-alarm-prompt")
            attachReducedScreenshot(named: "resttimer-system-alarm-prompt")
            let allow = prompt.buttons["Allow"].firstMatch
            if allow.exists {
                allow.tap()
            } else {
                prompt.buttons.element(boundBy: prompt.buttons.count - 1).tap()
            }
        } else {
            attachNote("no alarm prompt (already answered on this simulator, or the system shows none)", named: "resttimer-system-alarm-prompt")
        }
        XCTAssertTrue(toggle.waitForExistence(timeout: 5))
        XCTAssertEqual(toggle.value as? String, "1", "The switch is on whatever the answer")
        let refused = app.element("settings.timerAlarmsOff").waitForExistence(timeout: 3)
        attachNote(refused ? "alarms are NOT allowed after the prompt: the hint is shown" : "alarms are allowed: no hint", named: "resttimer-system-alarm-permission")
        attachReducedScreenshot(named: "resttimer-system-alarm-settings")

        // A short rest: it ends with the alarm (or, when alarms are refused, like every rest).
        guard openSeams(in: app) else { return }
        guard tapGallery("seams.restTimer.short", in: app) else { return }
        _ = allowNotifications(springboard, timeout: 2)
        let over = app.element("restTimer.over")
        let bar = app.element("restTimer.bar")
        let sawOver = over.waitForExistence(timeout: 20)
        Thread.sleep(forTimeInterval: 1)
        attachScreenshot(named: "resttimer-system-alarm-at-the-end")
        attachHierarchy(of: springboard, named: "resttimer-system-alarm-springboard")
        let alarmText = springboard.descendants(matching: .any)
            .matching(NSPredicate(format: "label CONTAINS[c] %@", "Rest over")).firstMatch
        attachNote(
            "app says rest over: \(sawOver); the system shows 'Rest over': \(alarmText.exists ? "yes, \(alarmText.elementType.rawValue) \(alarmText.identifier)" : "no")",
            named: "resttimer-system-alarm-at-the-end"
        )

        // The message leaves by itself, and the alarm with it.
        let left = bar.waitForNonExistence(timeout: 40)
        Thread.sleep(forTimeInterval: 1)
        attachScreenshot(named: "resttimer-system-alarm-after")
        attachNote(
            "bar left by itself: \(left); the system still shows 'Rest over': \(alarmText.exists)",
            named: "resttimer-system-alarm-after"
        )

        // Switching the loud alert off removes whatever alarm is left.
        app.activate()
        guard app.openScreen(.settings) else { return XCTFail("Settings did not open") }
        let again = app.switches["settings.timerLoudAlert"].firstMatch
        XCTAssertTrue(app.scrollUp(to: again))
        XCTAssertEqual(app.flipSwitch("settings.timerLoudAlert"), "0")
        XCTAssertFalse(app.element("settings.timerAlarmsOff").exists, "No hint about alarms while the switch is off")
    }
}
