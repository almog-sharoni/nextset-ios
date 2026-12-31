import Foundation
import LiftCore
import Testing
@testable import NextSet

/// How the Progress screens lay out their chips, read a session aloud and read a real store.
@MainActor
@Suite("Progress screens and store")
struct ProgressTextTests {
    /// 2026-03-15 09:30:00 UTC, the frozen clock of the UI tests.
    static let now = Date(timeIntervalSince1970: 1_773_567_000)

    static var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC") ?? .gmt
        return calendar
    }

    private func hasHebrewLetters(_ text: String) -> Bool {
        text.unicodeScalars.contains { (0x05D0...0x05EA).contains($0.value) }
    }




    // MARK: Layout

    @Test("Chips wrap to a new row when the next one does not fit")
    func chipRows() {
        let chip = CGSize(width: 100, height: 44)
        let one = ChipFlow.rows(of: [chip, chip, chip], width: 320, spacing: 8)
        #expect(one.map(\.indices) == [[0, 1, 2]])
        #expect(one.first?.width == 316)
        let two = ChipFlow.rows(of: [chip, chip, chip], width: 300, spacing: 8)
        #expect(two.map(\.indices) == [[0, 1], [2]])
        #expect(two.map(\.height) == [44, 44])
        // A chip wider than the container is a row of its own, as wide as the container.
        let wide = ChipFlow.rows(of: [CGSize(width: 500, height: 60), chip], width: 300, spacing: 8)
        #expect(wide.map(\.indices) == [[0], [1]])
        #expect(wide.first?.width == 300)
        #expect(ChipFlow.rows(of: [], width: 300, spacing: 8).isEmpty)
        // Without a limit everything is one row.
        #expect(ChipFlow.rows(of: [chip, chip, chip, chip], width: .infinity, spacing: 8).count == 1)
    }

    @Test("A session of the set history reads its day, workout and sets")
    func spokenSession() throws {
        let sample = ProgressSamples.year(now: Self.now)
        let progress = ExerciseProgress(exercise: sample.exercise, history: sample.history)
        let last = try #require(progress.sessions.first)
        let english = SessionRow.spoken(last, now: Self.now, unit: .kg, calendar: Self.calendar, language: .english)
        #expect(english.hasPrefix("Yesterday, Lower B, "))
        #expect(english.contains("102.5 kilograms"))
        #expect(english.contains("Warm-up"))
        #expect(!english.contains("RIR"), "The app says \"2 more possible\", not RIR")
        let hebrew = SessionRow.spoken(last, now: Self.now, unit: .lb, calendar: Self.calendar, language: .hebrew)
        #expect(hasHebrewLetters(hebrew))
        #expect(!hebrew.contains("%"))
        let light = try #require(progress.sessions.first { $0.isDeload })
        #expect(SessionRow.spoken(light, now: Self.now, unit: .kg, calendar: Self.calendar, language: .english).contains("Lighter week"))
    }

    // MARK: Store

    private static func overview(of world: StoreWorld, now: Date) throws -> ProgressOverview {
        ProgressOverview(
            history: try world.workouts.history(),
            exercises: Dictionary(uniqueKeysWithValues: try world.exercises.exercises(includingArchived: true).map { ($0.id, $0) }),
            now: now
        )
    }

    @Test("The screens read the exercise, its series and the list from the store")
    func readsTheStore() throws {
        let world = try StoreWorld()
        let ids = IDSource()
        let first = try world.logSession(at: Sample.base, ids: ids, weight: 40, reps: 8)
        let second = try world.logSession(at: Sample.base.addingTimeInterval(week), ids: ids, weight: 42.5, reps: 8)
        let now = Sample.base.addingTimeInterval(week + 86_400)
        let exerciseID = try #require(second.orderedExercises.first?.exerciseID)

        let progress = try #require(try ExerciseDetailView.progress(of: exerciseID, exercises: world.exercises, workouts: world.workouts))
        #expect(progress.exercise.id == exerciseID)
        #expect(progress.series.map(\.workoutID) == [first.id, second.id])
        #expect(progress.sessions.map(\.workoutID) == [second.id, first.id])
        #expect(!progress.records.isEmpty)
        let chart = progress.chart(metric: .topWeight, range: .all, unit: .kg, now: now, calendar: Self.calendar)
        #expect(chart.points.count == 2)
        #expect(chart.points.map(\.id) == [first.id, second.id])
        #expect((chart.change ?? 0) >= 0)

        let missing = try ExerciseDetailView.progress(of: Sample.id(987_654), exercises: world.exercises, workouts: world.workouts)
        #expect(missing?.exercise.id == nil)

        let overview = try Self.overview(of: world, now: now)
        #expect(overview.rows.count == second.orderedExercises.count)
        #expect(overview.rows.allSatisfy { $0.sessionCount == 2 && $0.lastDate == second.startedAt })
        #expect(overview.rows.contains { $0.id == exerciseID })
        #expect(!overview.muscleGroups.isEmpty)

        // Without history there is nothing to list.
        let empty = try StoreWorld()
        let nothing = try Self.overview(of: empty, now: now)
        #expect(nothing.rows.isEmpty)
        let unused = try #require(try empty.library().first)
        let untouched = try #require(try ExerciseDetailView.progress(of: unused.id, exercises: empty.exercises, workouts: empty.workouts))
        #expect(untouched.sessions.isEmpty)
        #expect(untouched.metrics == [.topWeight])
    }
}
