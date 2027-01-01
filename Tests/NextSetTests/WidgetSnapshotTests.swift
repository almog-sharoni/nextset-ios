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

    private func read(_ services: AppServices) throws -> WidgetSnapshot {
        var jobs: [WidgetSnapshotWriter.PictureJob] = []
        return try WidgetSnapshotWriter.snapshot(services, calendar: calendar, pictureFolder: nil, jobs: &jobs)
    }

    private func folder() -> URL {
        FileManager.default.temporaryDirectory.appendingPathComponent("widgets-\(UUID().uuidString)", isDirectory: true)
    }

    @Test func thePlanBecomesDaysWithPictures() throws {
        let services = try services()
        let pictures = folder()
        var jobs: [WidgetSnapshotWriter.PictureJob] = []
        let snapshot = try WidgetSnapshotWriter.snapshot(
            services, calendar: calendar, pictureFolder: pictures, jobs: &jobs
        )
        WidgetSnapshotWriter.render(jobs)

        #expect(snapshot.days.map(\.name) == ["Upper A", "Lower A", "Upper B", "Lower B"])
        #expect(snapshot.open == nil)
        #expect(snapshot.finished.isEmpty)
        #expect(snapshot.neverTrained == true)
        #expect(snapshot.firstWorkoutAt == nil)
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
        var snapshot = try read(services)
        let open = try #require(snapshot.open)
        #expect(open.name == "Upper A")
        #expect(open.setsDone == 0)
        #expect(open.setsAll == workout.countedSetCount)

        let set = try #require(workout.exercises.first?.sets.first { $0.type != .warmup })
        try services.workouts.logSet(set.id, in: workout.id, rest: nil, now: services.now())
        snapshot = try read(services)
        #expect(snapshot.open?.setsDone == 1)

        _ = try services.workouts.finish(workout.id, now: services.now())
        snapshot = try read(services)
        #expect(snapshot.open == nil)
        #expect(snapshot.finished.map(\.sets) == [1])
        #expect(snapshot.neverTrained == false)
        #expect(snapshot.firstWorkoutAt == snapshot.finished.first?.startedAt)
        #expect(WidgetDay(snapshot, at: sunday, calendar: calendar).doneCount == 1)
    }

    @Test func aLoggedSetUpdatesOnlyTheOpenWorkout() throws {
        let services = try services()
        let day = try #require(try services.plans.activePlan()?.orderedDays.first)
        let workout = try services.workouts.start(planDay: day.id, now: services.now())
        var before = try read(services)
        // Marks what a full read would throw away.
        before.finished = [WidgetSnapshot.Finished(
            planDayID: nil, name: "Kept", colorHex: "", startedAt: sunday, sets: 1, minutes: nil
        )]
        let set = try #require(workout.exercises.flatMap(\.sets).first { $0.type != .warmup })
        try services.workouts.logSet(set.id, in: workout.id, rest: nil, now: services.now())

        var jobs: [WidgetSnapshotWriter.PictureJob] = []
        let after = try #require(
            try WidgetSnapshotWriter.updatingOpen(before, services, pictureFolder: nil, jobs: &jobs)
        )
        #expect(after.open?.setsDone == 1)
        #expect(after.finished == before.finished)
        #expect(after.open?.setsAll == (try read(services)).open?.setsAll)

        _ = try services.workouts.finish(workout.id, now: services.now())
        #expect(try WidgetSnapshotWriter.updatingOpen(before, services, pictureFolder: nil, jobs: &jobs) == nil)
    }

    @Test func picturesOfAnEarlierInstallationAreRemoved() async throws {
        let services = try services()
        let file = WidgetSnapshotFile(folder: folder())
        try FileManager.default.createDirectory(at: file.pictureFolder, withIntermediateDirectories: true)
        let old = file.pictureFolder.appendingPathComponent("v1-leg-press-C8202F-light.png")
        try Data("x".utf8).write(to: old)
        #expect(await WidgetSnapshotWriter.refresh(services, file: file))
        #expect(!FileManager.default.fileExists(atPath: old.path))
        guard case let .snapshot(snapshot) = file.read() else {
            Issue.record("no snapshot was written")
            return
        }
        let picture = try #require(snapshot.days.first?.picture)
        let drawn = file.pictureFolder.appendingPathComponent(WidgetSnapshotFile.pictureFile(picture, dark: true))
        #expect(FileManager.default.fileExists(atPath: drawn.path))
    }

    /// The gallery draws the widgets with the app's words, the phone with the extension's: both catalogs have
    /// to say the same.
    @Test(arguments: ["en", "he"]) func theWidgetsSayTheSameAsTheirGallery(code: String) throws {
        let plugIns = try #require(Bundle.main.builtInPlugInsURL)
        let appex = try #require(Bundle(url: plugIns.appendingPathComponent("NextSetWidgets.appex")))
        func words(_ bundle: Bundle) throws -> WidgetWords {
            let path = try #require(bundle.path(forResource: code, ofType: "lproj"))
            return WidgetWords(code: code, bundle: try #require(Bundle(path: path)))
        }
        func all(_ w: WidgetWords) -> [String] {
            let day = WidgetSnapshot.Day(
                id: UUID(), name: "Upper A", colorHex: "", weekday: 1, sortOrder: 0, exercises: 7, sets: 17,
                minutes: 50, picture: nil
            )
            let finished = { (minutes: Int?) in
                w.finished(WidgetSnapshot.Finished(
                    planDayID: nil, name: "Upper A", colorHex: "", startedAt: Date(timeIntervalSince1970: 0), sets: 17,
                    minutes: minutes
                ))
            }
            return [
                w.workout, w.restDay, w.doneForToday, w.weekDone, w.noPlan, w.chooseOne, w.whatTraining, w.choosePlan,
                w.start, w.carryOn, w.thisWeek, w.done, w.notDoneYet, w.todaysWorkout, w.yourWeek, w.today,
                w.openNow, w.anyDay, w.openApp, w.unlock, w.exercises(1), w.exercises(7), w.sets(1), w.sets(17),
                w.minutes(1), w.minutes(50), w.aboutMinutes(50), w.size(exercises: 7, minutes: 50), w.setsOf(5, 17),
                w.setsOfDone(5, 17), w.setNumber(6, 17), w.count(2, 4), w.countThisWeek(2, 4), w.nameToday("Upper A"),
                w.next(WidgetDay.Next(day: day, weekday: 1, isTomorrow: true)),
                w.next(WidgetDay.Next(day: day, weekday: 1, isTomorrow: false)), finished(48), finished(nil),
                w.spoken(WidgetDay.WeekItem(
                    day: day, isDone: true, isOpen: false, isToday: false, isMissed: false
                )),
            ]
        }
        let app = all(try words(.main))
        let widgets = all(try words(appex))
        #expect(app == widgets)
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
