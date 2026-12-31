import Foundation
import LiftCore
import LiftData
import SwiftData
import SwiftUI
import Testing
@testable import NextSet

/// The router, the active-workout coordinator (with the real `WorkoutStore`) and the Undo toast texts.
@MainActor
@Suite("Shell navigation")
struct ShellNavigationTests {
    // MARK: Deep links

    @Test("Every deep link has a URL that parses back to itself", arguments: [
        DeepLink.tab(.today), .tab(.plan), .tab(.progress),
        .screen(.history), .screen(.body), .screen(.library), .screen(.settings), .screen(.reminders), .screen(.backup), .screen(.about),
        .activeWorkout, .startTodaysWorkout, .logBodyWeight, .weighIn,
    ])
    func deepLinkRoundTrip(link: DeepLink) {
        #expect(DeepLink(url: link.url) == link)
        #expect(link.url.scheme == "nextset")
    }

    @Test("Deep link URLs are the documented ones", arguments: [
        ("nextset://today", DeepLink.tab(.today) as DeepLink?),
        ("nextset://plan", .tab(.plan)),
        // The links of the app with five tabs go on working.
        ("nextset://history", .screen(.history)),
        ("nextset://body", .screen(.body)),
        ("nextset://more", .screen(.settings)),
        ("nextset://more/plan", .tab(.plan)),
        ("nextset://more/library", .screen(.library)),
        ("NEXTSET://More/Settings", .screen(.settings)),
        ("nextset://more/backup", .screen(.backup)),
        ("nextset://more/history", nil),
        ("nextset://settings", nil),
        ("nextset://workout", .activeWorkout),
        ("nextset://today/start", .startTodaysWorkout),
        ("nextset://body/log-weight", .logBodyWeight),
        ("nextset://today/weigh-in", .weighIn),
        ("nextset://more/reminders", .screen(.reminders)),
        ("nextset://more/unknown", nil),
        ("nextset://more/settings/extra", nil),
        ("nextset://nowhere", nil),
        ("nextset://today/unknown", nil),
        ("https://today", nil),
        ("nextset://", nil),
    ])
    func deepLinkParsing(text: String, expected: DeepLink?) throws {
        let url = try #require(URL(string: text))
        #expect(DeepLink(url: url) == expected)
    }

    @Test("The screens that are not a tab have stable identifiers and a place")
    func destinations() {
        #expect(AppDestination.allCases.map(\.rawValue) == ["history", "body", "library", "settings", "reminders", "backup", "about"])
        #expect(AppDestination.settings.entryAccessibilityIdentifier == "open.settings")
        #expect(AppDestination.settings.screenAccessibilityIdentifier == "screen.settings")
        #expect(Set(AppDestination.allCases.map(\.systemImage)).count == AppDestination.allCases.count)
        #expect(AppDestination.allCases.map(\.tab) == [.progress, .progress, .plan, .today, .today, .today, .today])
        #expect(AppDestination.backup.path == [.settings, .backup])
        #expect(AppDestination.history.path == [.history])
    }

    // MARK: Router

    @Test("The router starts on Today with empty paths")
    func routerStart() {
        let router = AppRouter()
        #expect(router.selectedTab == .today)
        #expect(router.pendingLink == nil)
        for tab in AppTab.allCases {
            #expect(router[path: tab].isEmpty)
        }
    }

    @Test("Opening a tab link selects the tab and keeps its path")
    func openTab() {
        let router = AppRouter()
        router.open(.screen(.settings))
        router.open(.tab(.progress))
        #expect(router.selectedTab == .progress)
        #expect(router[path: .today].count == 1)
        #expect(router.pendingLink == nil)
    }

    @Test("Opening a screen selects its tab and shows exactly that screen, with the settings below backup and about")
    func openDestination() {
        let router = AppRouter()
        router.open(.screen(.history))
        #expect(router.selectedTab == .progress)
        #expect(router[path: .progress].count == 1)
        router.open(.screen(.about))
        #expect(router.selectedTab == .today)
        #expect(router[path: .today].count == 2)
        router.open(.screen(.settings))
        #expect(router[path: .today].count == 1)
        router.popToRoot(.today)
        #expect(router[path: .today].isEmpty)
        #expect(router[path: .progress].count == 1, "The other tabs keep their place")
    }

    @Test("A link for a feature selects its tab and stays pending until it is consumed")
    func pendingLinks() {
        let router = AppRouter()
        router.open(.logBodyWeight)
        #expect(router.selectedTab == .progress)
        #expect(router[path: .progress].count == 1, "The body weight is open behind the sheet")
        #expect(router.pendingLink == .logBodyWeight)
        #expect(!router.consume(.startTodaysWorkout))
        #expect(router.pendingLink == .logBodyWeight)
        #expect(router.consume(.logBodyWeight))
        #expect(router.pendingLink == nil)
        #expect(!router.consume(.logBodyWeight))

        router.open(.activeWorkout)
        #expect(router.selectedTab == .progress, "The open workout does not belong to a tab")
        #expect(router.pendingLink == .activeWorkout)

        router.open(.startTodaysWorkout)
        #expect(router.selectedTab == .today)
        #expect(router.pendingLink == .startTodaysWorkout)
    }

    @Test("Opening a URL reports whether it was a link of the app")
    func openURL() throws {
        let router = AppRouter()
        #expect(router.open(url: try #require(URL(string: "nextset://progress"))))
        #expect(router.selectedTab == .progress)
        #expect(!router.open(url: try #require(URL(string: "https://example.com/progress"))))
        #expect(!router.open(url: try #require(URL(string: "nextset://nowhere"))))
        #expect(router.selectedTab == .progress)
    }

    // MARK: Active workout

    private struct FixedFinder: OpenWorkoutFinding {
        var result: Result<UUID?, ModelContainerError>
        func openWorkoutID() throws -> UUID? { try result.get() }
    }

    @Test("Open, minimise, restore and close")
    func coordinatorStates() {
        let coordinator = ActiveWorkoutCoordinator()
        #expect(!coordinator.hasOpenWorkout)
        #expect(!coordinator.isPresented)
        #expect(!coordinator.isMinimised)

        coordinator.restore()
        #expect(!coordinator.isPresented, "Nothing to restore without an open workout")

        let id = UUID()
        coordinator.open(workoutID: id)
        #expect(coordinator.openWorkoutID == id)
        #expect(coordinator.hasOpenWorkout)
        #expect(coordinator.isPresented)
        #expect(!coordinator.isMinimised)

        coordinator.minimise()
        #expect(coordinator.hasOpenWorkout)
        #expect(!coordinator.isPresented)
        #expect(coordinator.isMinimised)

        coordinator.restore()
        #expect(coordinator.isPresented)
        #expect(!coordinator.isMinimised)

        coordinator.close()
        #expect(coordinator.openWorkoutID == nil)
        #expect(!coordinator.isPresented)
        #expect(!coordinator.isMinimised)
    }

    @Test("An open workout found at launch is presented; none closes; an error changes nothing")
    func coordinatorRestoresFromFinder() {
        let coordinator = ActiveWorkoutCoordinator()
        let id = UUID()
        #expect(coordinator.restoreOpenWorkout(using: FixedFinder(result: .success(id))))
        #expect(coordinator.openWorkoutID == id)
        #expect(coordinator.isPresented)

        coordinator.minimise()
        #expect(coordinator.restoreOpenWorkout(using: FixedFinder(result: .success(id))))
        #expect(coordinator.isMinimised, "Finding the same workout again does not bring it to the front")

        #expect(!coordinator.restoreOpenWorkout(using: FixedFinder(result: .failure(.storeUnavailable(reason: "x")))))
        #expect(coordinator.openWorkoutID == id)

        #expect(!coordinator.restoreOpenWorkout(using: FixedFinder(result: .success(nil))))
        #expect(coordinator.openWorkoutID == nil)
        #expect(!coordinator.isPresented)
    }

    @Test("WorkoutStore is the finder: it returns the open workout and ignores finished ones")
    func storeFinder() throws {
        let store = try TestStore()
        let workouts = WorkoutStore(context: store.context)
        #expect(try workouts.openWorkoutID() == nil)

        try SeedStore(context: store.context).install(examplePlan: true)
        let day = try #require(try store.records.planRecords().first?.orderedDays.first)
        let first = try workouts.start(planDay: day.id, now: Sample.base)
        try workouts.finish(first.id, now: Sample.base.addingTimeInterval(3600))
        #expect(try workouts.openWorkoutID() == nil)

        let open = try workouts.start(planDay: day.id, now: Sample.base.addingTimeInterval(86_400))
        #expect(try workouts.openWorkoutID() == open.id)

        let coordinator = ActiveWorkoutCoordinator()
        #expect(coordinator.restoreOpenWorkout(using: workouts))
        #expect(coordinator.openWorkoutID == open.id)
        #expect(coordinator.isPresented)
    }

    @Test("Following the store: a new open workout is presented, a vanished one closes only when minimised")
    func coordinatorFollowsStore() {
        let coordinator = ActiveWorkoutCoordinator()
        let first = UUID()
        let second = UUID()

        coordinator.followStore(using: FixedFinder(result: .success(nil)))
        #expect(!coordinator.hasOpenWorkout)

        coordinator.followStore(using: FixedFinder(result: .success(first)))
        #expect(coordinator.openWorkoutID == first)
        #expect(coordinator.isPresented, "A workout that became open is brought in front")

        coordinator.minimise()
        coordinator.followStore(using: FixedFinder(result: .success(first)))
        #expect(coordinator.isMinimised, "An edit of the same workout does not bring it in front")

        coordinator.followStore(using: FixedFinder(result: .failure(.storeUnavailable(reason: "x"))))
        #expect(coordinator.openWorkoutID == first, "A store that cannot be read changes nothing")

        coordinator.restore()
        coordinator.followStore(using: FixedFinder(result: .success(nil)))
        #expect(coordinator.openWorkoutID == first, "The screen in front closes itself after its success state")
        #expect(coordinator.isPresented)

        coordinator.minimise()
        coordinator.followStore(using: FixedFinder(result: .success(nil)))
        #expect(!coordinator.hasOpenWorkout, "A minimised workout that is gone loses its mini bar")

        coordinator.open(workoutID: first)
        coordinator.minimise()
        coordinator.followStore(using: FixedFinder(result: .success(second)))
        #expect(coordinator.openWorkoutID == second)
        #expect(coordinator.isPresented)
    }

    @Test("Discarding the open workout and undoing it: the coordinator follows the store both ways")
    func discardAndUndo() throws {
        let store = try TestStore()
        try SeedStore(context: store.context).install(examplePlan: true)
        let workouts = WorkoutStore(context: store.context)
        let undo = UndoService()
        let day = try #require(try store.records.planRecords().first?.orderedDays.first)
        let open = try workouts.start(planDay: day.id, now: Sample.base)

        let coordinator = ActiveWorkoutCoordinator()
        coordinator.followStore(using: workouts)
        #expect(coordinator.openWorkoutID == open.id)

        // The workout screen discards and closes itself; the toast offers the undo.
        let counter = workouts.changes.openWorkout
        try workouts.discard(open.id, now: Sample.base.addingTimeInterval(60), undo: undo)
        coordinator.close()
        #expect(workouts.changes.openWorkout > counter)
        coordinator.followStore(using: workouts)
        #expect(!coordinator.hasOpenWorkout)
        #expect(undo.pending?.kind == .discardedWorkout)

        try undo.performUndo(now: Sample.base.addingTimeInterval(62))
        coordinator.followStore(using: workouts)
        #expect(coordinator.openWorkoutID == open.id, "The undone discard is the open workout again")
        #expect(coordinator.isPresented)
        #expect(try workouts.openWorkout()?.exercises.count == open.exercises.count)
    }

    // MARK: Undo toast

    @Test("Every kind of undo has a toast text, and its English is the key LiftData names", arguments: UndoKind.allCases)
    func toastMessages(kind: UndoKind) {
        #expect(kind.toastMessage.key == kind.messageKey)
        #expect(!String(localized: kind.toastMessage).isEmpty)
    }

    @Test("The toast texts are in the String Catalog with a Hebrew translation", arguments: UndoKind.allCases)
    func toastMessagesAreTranslated(kind: UndoKind) throws {
        let path = try #require(Bundle.main.path(forResource: "he", ofType: "lproj"))
        let hebrew = try #require(Bundle(path: path))
        let translated = hebrew.localizedString(forKey: kind.messageKey, value: "\u{1}missing", table: nil)
        #expect(translated != "\u{1}missing", "No Hebrew for \(kind.messageKey)")
        #expect(translated != kind.messageKey)
    }
}
