import Foundation
import LiftCore
import LiftData
import Testing
@testable import NextSet

/// The rules of changing a past workout (`Features/History/PastWorkoutRules.swift`) and what the list says about records.
@MainActor
@Suite("Changing a past workout")
struct PastWorkoutRulesTests {
    /// 2026-03-09 18:00 UTC.
    private static let start = Date(timeIntervalSince1970: 1_773_079_200)
    private static let hour: TimeInterval = 3600
    private static let now = start.addingTimeInterval(6 * 86_400)

    private static var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC") ?? .gmt
        return calendar
    }

    private static func end(_ hours: Double, start: Date = start, now: Date = now) -> Date {
        PastWorkoutRules.end(at: Self.start.addingTimeInterval(hours * hour), start: start, now: now, calendar: calendar)
    }

    @Test("The end is on the day of the start, or the next day past midnight")
    func endOfDay() {
        #expect(Self.end(1) == Self.start.addingTimeInterval(Self.hour))
        // Whatever day the wheel carries, only its time of day counts.
        #expect(Self.end(25) == Self.start.addingTimeInterval(Self.hour))
        #expect(Self.end(-24 * 3 + 2) == Self.start.addingTimeInterval(2 * Self.hour))
        // Half past midnight, picked on the day of the start: the night after it.
        #expect(Self.end(-17.5) == Self.start.addingTimeInterval(6.5 * Self.hour))
        // A little before the start is a slip, not a workout of 23 hours.
        #expect(Self.end(-0.5) == Self.start)
    }

    @Test("Nothing starts or ends in the future")
    func noFuture() {
        let now = Self.start.addingTimeInterval(0.5 * Self.hour)
        #expect(Self.end(2, now: now) == now)
        #expect(Self.end(-17.5, now: now) == Self.start, "Tonight has not come yet")

        let workout = WorkoutRecord(
            name: "Upper A", colorHex: SeedData.PlateColorHex.red, startedAt: Self.start,
            endedAt: Self.start.addingTimeInterval(Self.hour), status: .done, updatedAt: Self.start
        )
        let earlier = PastWorkoutRules.times(movingStartOf: workout, to: Self.start.addingTimeInterval(-86_400), now: Self.now)
        #expect(earlier == .init(start: Self.start.addingTimeInterval(-86_400), end: Self.start.addingTimeInterval(-86_400 + Self.hour)))
        let late = PastWorkoutRules.times(movingStartOf: workout, to: Self.now.addingTimeInterval(-600), now: Self.now)
        #expect(late == .init(start: Self.now.addingTimeInterval(-600), end: Self.now))
        let future = PastWorkoutRules.times(movingStartOf: workout, to: Self.now.addingTimeInterval(600), now: Self.now)
        #expect(future == .init(start: Self.now, end: Self.now))
    }

    @Test("A tick that comes back keeps the time of the set; an emptied exercise goes, one that was empty stays")
    func ticksAndEmptyExercises() throws {
        let world = try StoreWorld()
        let workout = try world.logSession(at: Sample.base, ids: IDSource())
        let entry = try #require(workout.orderedExercises.first)
        let set = try #require(entry.orderedSets.first)
        #expect(PastWorkoutRules.tickTime(of: set.id, original: workout, workout: workout, now: Self.now) == set.completedAt)
        #expect(PastWorkoutRules.tickTime(of: UUID(), original: workout, workout: workout, now: Self.now) == workout.endedAt)
        #expect(!PastWorkoutRules.isNothingLeft(of: workout))
        #expect(PastWorkoutRules.emptied(in: workout, original: workout).isEmpty)

        var changed = workout
        for index in changed.exercises.indices where changed.exercises[index].id == entry.id { changed.exercises[index].sets = [] }
        #expect(PastWorkoutRules.emptied(in: changed, original: workout) == [entry.id])
        #expect(PastWorkoutRules.emptied(in: changed, original: changed).isEmpty)

        for index in changed.exercises.indices { changed.exercises[index].sets = [] }
        #expect(PastWorkoutRules.isNothingLeft(of: changed))
        changed.cardio = [CardioRecord(workoutID: changed.id, date: Sample.base, type: "walk", updatedAt: Sample.base)]
        #expect(!PastWorkoutRules.isNothingLeft(of: changed), "A walk alone is worth keeping")
    }

    @Test("Only the newest workout with a heaviest weight says so, and a workout lasts at least a minute")
    func listWords() {
        let exercise = ProgressSamples.exercise(
            7, name: "Leg Press", muscleGroup: .quads, equipment: .machine, loadType: .total, step: 5
        )
        func workout(_ number: Int, day: Double, kilograms: Double) -> WorkoutRecord {
            ProgressSamples.workout(
                number, date: Self.start.addingTimeInterval(day * 86_400), exercise: exercise, sets: [.init(kilograms, 10)]
            )
        }
        func newest(_ history: [WorkoutRecord]) -> UUID? {
            HistoryIndex.build(
                history: history, cardio: [], loadTypes: [exercise.id: .total], calendar: Self.calendar
            ).newestHeaviestID
        }
        let first = workout(1, day: 0, kilograms: 40), second = workout(2, day: 7, kilograms: 45)
        let third = workout(3, day: 14, kilograms: 50), fourth = workout(4, day: 21, kilograms: 50)
        #expect(newest([first]) == nil, "The first time beats nothing")
        #expect(newest([first, second]) == second.id)
        #expect(newest([first, second, third, fourth]) == third.id, "The same weight again is no record")

        #expect(HistoryText.minutes(20) == 1)
        #expect(HistoryText.minutes(2_880) == 48)
        #expect(HistoryText.day(Self.start, now: Self.now, calendar: Self.calendar, language: .english) == "Monday, March 9")
        #expect(HistoryText.day(Self.start, now: Self.now.addingTimeInterval(365 * 86_400), calendar: Self.calendar, language: .english).contains("2026"))
    }
}
