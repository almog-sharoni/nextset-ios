import Foundation
import LiftCore
import LiftData
import Testing
@testable import NextSet

/// What the app writes for its widgets, on a real store.
@MainActor
struct WidgetSnapshotTests {
    private let calendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Asia/Jerusalem")!
        return calendar
    }()

    /// Sunday, 2026-03-15, 09:00 in Israel: Upper A of the example plan is due.
    private let sunday = Date(timeIntervalSince1970: 1_773_558_000)

    private func services() throws -> AppServices {
        let defaults = try #require(UserDefaults(suiteName: "WidgetSnapshotTests.\(UUID().uuidString)"))
        let container = try ModelContainerFactory.make(inMemory: true)
        let services = AppServices(
            container: container, settings: SharedSettings(defaults: defaults), clock: .fixed(sunday)
        )
        try services.seed.install(examplePlan: true)
        return services
    }

    private func folder() -> URL {
        FileManager.default.temporaryDirectory.appendingPathComponent("widgets-\(UUID().uuidString)", isDirectory: true)
    }

    @Test func thePlanBecomesDaysWithPictures() throws {
        let services = try services()
        let pictures = folder()
        let snapshot = try WidgetSnapshotWriter.snapshot(services, calendar: calendar, pictureFolder: pictures)

        #expect(snapshot.days.map(\.name) == ["Upper A", "Lower A", "Upper B", "Lower B"])
        #expect(snapshot.open == nil)
        #expect(snapshot.finished.isEmpty)
        for day in snapshot.days {
            #expect(day.exercises > 0)
            #expect(day.sets > 0)
            let picture = try #require(day.picture)
            for dark in [false, true] {
                let file = pictures.appendingPathComponent(WidgetSnapshotFile.pictureFile(picture, dark: dark))
                #expect(FileManager.default.fileExists(atPath: file.path))
            }
        }
        let page = WidgetDay(snapshot, at: sunday, calendar: calendar)
        guard case let .due(day) = page.state else {
            Issue.record("expected a training day, got \(page.state)")
            return
        }
        #expect(day.name == "Upper A")
    }

    @Test func anOpenWorkoutAndAFinishedOneArriveInTheSnapshot() throws {
        let services = try services()
        let day = try #require(try services.plans.activePlan()?.orderedDays.first)
        let workout = try services.workouts.start(planDay: day.id, now: services.now())
        var snapshot = try WidgetSnapshotWriter.snapshot(services, calendar: calendar, pictureFolder: nil)
        let open = try #require(snapshot.open)
        #expect(open.name == "Upper A")
        #expect(open.setsDone == 0)
        #expect(open.setsAll == workout.countedSetCount)

        let set = try #require(workout.exercises.first?.sets.first { $0.type != .warmup })
        try services.workouts.logSet(set.id, in: workout.id, rest: nil, now: services.now())
        snapshot = try WidgetSnapshotWriter.snapshot(services, calendar: calendar, pictureFolder: nil)
        #expect(snapshot.open?.setsDone == 1)

        _ = try services.workouts.finish(workout.id, now: services.now())
        snapshot = try WidgetSnapshotWriter.snapshot(services, calendar: calendar, pictureFolder: nil)
        #expect(snapshot.open == nil)
        #expect(snapshot.finished.map(\.sets) == [1])
        #expect(WidgetDay(snapshot, at: sunday, calendar: calendar).doneCount == 1)
    }

    @Test func theFileIsWrittenOnceAndReadBack() throws {
        let file = WidgetSnapshotFile(folder: folder())
        #expect(file.read() == .missing)
        let snapshot = WidgetSnapshot(language: "he", firstWeekday: 1, days: [], finished: [], open: nil)
        #expect(try file.write(snapshot))
        #expect(try !file.write(snapshot))
        #expect(file.read() == .snapshot(snapshot))
        let values = try file.url.resourceValues(forKeys: [.isExcludedFromBackupKey])
        #expect(values.isExcludedFromBackup == true)
        // Bytes that are no snapshot count as nothing written.
        try Data("x".utf8).write(to: file.url)
        #expect(file.read() == .missing)
    }

    @Test func theLinksOfTheWidgetsAreLinksOfTheApp() throws {
        #expect(DeepLink(url: try #require(WidgetLinks.today)) == .tab(.today))
        #expect(DeepLink(url: try #require(WidgetLinks.start)) == .startTodaysWorkout)
        #expect(DeepLink(url: try #require(WidgetLinks.workout)) == .activeWorkout)
    }
}
