import Foundation
import LiftCore
import LiftData
import SwiftData
import SwiftUI
import Testing
@testable import NextSet

/// The router, the active-workout coordinator and the Undo toast center.
@MainActor
@Suite("Shell navigation")
struct ShellNavigationTests {
    // MARK: Deep links

    @Test("Every deep link has a URL that parses back to itself", arguments: [
        DeepLink.tab(.today), .tab(.history), .tab(.progress), .tab(.body), .tab(.more),
        .more(.plan), .more(.library), .more(.settings), .more(.backup), .more(.about),
        .activeWorkout, .startTodaysWorkout, .logBodyWeight,
    ])
    func deepLinkRoundTrip(link: DeepLink) {
        #expect(DeepLink(url: link.url) == link)
        #expect(link.url.scheme == "nextset")
    }

    @Test("Deep link URLs are the documented ones", arguments: [
        ("nextset://today", DeepLink.tab(.today) as DeepLink?),
        ("nextset://more", .tab(.more)),
        ("NEXTSET://More/Settings", .more(.settings)),
        ("nextset://more/backup", .more(.backup)),
        ("nextset://workout", .activeWorkout),
        ("nextset://today/start", .startTodaysWorkout),
        ("nextset://body/log-weight", .logBodyWeight),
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

    @Test("More destinations have stable raw values and identifiers")
    func moreDestinations() {
        #expect(MoreDestination.allCases.map(\.rawValue) == ["plan", "library", "settings", "backup", "about"])
        #expect(MoreDestination.settings.rowAccessibilityIdentifier == "more.settings")
        #expect(MoreDestination.settings.screenAccessibilityIdentifier == "screen.more.settings")
        #expect(Set(MoreDestination.allCases.map(\.systemImage)).count == MoreDestination.allCases.count)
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
        router.open(.more(.settings))
        router.open(.tab(.history))
        #expect(router.selectedTab == .history)
        #expect(router[path: .more].count == 1)
        #expect(router.pendingLink == nil)
    }

    @Test("Opening a More destination selects More and shows exactly that screen")
    func openMoreDestination() {
        let router = AppRouter()
        router.open(.more(.settings))
        #expect(router.selectedTab == .more)
        #expect(router[path: .more].count == 1)
        router.open(.more(.about))
        #expect(router[path: .more].count == 1)
        router.popToRoot(.more)
        #expect(router[path: .more].isEmpty)
        #expect(router.selectedTab == .more)
    }

    @Test("A link for a feature selects its tab and stays pending until it is consumed")
    func pendingLinks() {
        let router = AppRouter()
        router.open(.logBodyWeight)
        #expect(router.selectedTab == .body)
        #expect(router.pendingLink == .logBodyWeight)
        #expect(!router.consume(.startTodaysWorkout))
        #expect(router.pendingLink == .logBodyWeight)
        #expect(router.consume(.logBodyWeight))
        #expect(router.pendingLink == nil)
        #expect(!router.consume(.logBodyWeight))

        router.open(.activeWorkout)
        #expect(router.selectedTab == .body, "The open workout does not belong to a tab")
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

    @Test("The store finder returns the open workout and ignores finished ones")
    func storeFinder() throws {
        let store = try TestStore()
        let finder = StoreOpenWorkoutFinder(context: store.context)
        #expect(try finder.openWorkoutID() == nil)

        try SeedStore(context: store.context).install(examplePlan: true)
        let day = try #require(try store.records.planRecords().first?.orderedDays.first)
        var done = WorkoutBuilder.start(
            planDay: day,
            exercises: try store.records.exerciseRecords(),
            history: [],
            now: Sample.base
        )
        done.status = .done
        done.endedAt = Sample.base.addingTimeInterval(3600)
        try store.records.upsert(done)
        #expect(try finder.openWorkoutID() == nil)

        let open = WorkoutBuilder.start(
            planDay: day,
            exercises: try store.records.exerciseRecords(),
            history: [done],
            now: Sample.base.addingTimeInterval(86_400)
        )
        try store.records.upsert(open)
        #expect(try finder.openWorkoutID() == open.id)

        let coordinator = ActiveWorkoutCoordinator()
        #expect(coordinator.restoreOpenWorkout(using: finder))
        #expect(coordinator.openWorkoutID == open.id)
    }

    // MARK: Undo toast

    /// Collects what the undo closures did.
    @MainActor
    private final class UndoLog {
        var entries: [String] = []
    }

    @Test("A toast is shown, undone once and removed")
    func toastUndo() {
        let center = UndoToastCenter()
        let log = UndoLog()
        #expect(center.current == nil)
        center.show("Set deleted") { log.entries.append("set") }
        #expect(center.current?.message == "Set deleted")
        center.undoCurrent()
        #expect(log.entries == ["set"])
        #expect(center.current == nil)
        center.undoCurrent()
        #expect(log.entries == ["set"])
    }

    @Test("A newer toast replaces the older one, and the older timer cannot remove it")
    func toastReplacement() throws {
        let center = UndoToastCenter()
        let log = UndoLog()
        center.show("First") { log.entries.append("first") }
        let firstID = try #require(center.current?.id)
        center.show("Second") { log.entries.append("second") }
        let secondID = try #require(center.current?.id)
        #expect(firstID != secondID)

        center.dismiss(id: firstID)
        #expect(center.current?.id == secondID)
        center.undoCurrent()
        #expect(log.entries == ["second"])

        center.show("Third") { log.entries.append("third") }
        center.dismiss()
        #expect(center.current == nil)
        #expect(log.entries == ["second"])
    }

    @Test("A toast stays at least five seconds, longer with VoiceOver")
    func toastDurations() {
        #expect(UndoToastCenter.displayDuration >= .seconds(5))
        #expect(UndoToastCenter.voiceOverDisplayDuration > UndoToastCenter.displayDuration)
    }
}
