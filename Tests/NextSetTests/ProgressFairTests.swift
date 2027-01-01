import Foundation
import LiftCore
import Testing
@testable import NextSet

/// Which workouts Progress sets side by side (`Features/Progress/FairComparison.swift`) and the words it says about
/// them: an exercise done on a hard and an easy day does not go down every second time.
@MainActor
@Suite("Progress fair comparisons")
struct ProgressFairTests {
    /// 2026-03-15 09:30:00 UTC.
    private static let now = Date(timeIntervalSince1970: 1_773_567_000)
    private static let hardDay = ProgressSamples.id(901)
    private static let easyDay = ProgressSamples.id(902)

    private static var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC") ?? .gmt
        return calendar
    }

    private let squat = ProgressSamples.exercise(
        11, name: "Goblet Squat", muscleGroup: .quads, equipment: .dumbbell, loadType: .total, step: 2
    )
    private let help = ProgressSamples.exercise(
        12, name: "Assisted Pull-up", muscleGroup: .back, equipment: .machine, loadType: .assistance, step: 5
    )

    private struct Done {
        var daysAgo: Int
        var weight: Double
        var reps = 10
        var day: UUID?
        var isLight = false
        var isUnwell = false
    }

    private func history(_ done: [Done], of exercise: ExerciseRecord? = nil) -> [WorkoutRecord] {
        done.enumerated().map { index, entry in
            var workout = ProgressSamples.workout(
                700 + index, date: Self.now.addingTimeInterval(-Double(entry.daysAgo) * 86_400), isDeload: entry.isLight,
                exercise: exercise ?? squat, sets: [ProgressSamples.SetSpec(entry.weight, entry.reps, rir: 2)]
            )
            workout.planDayID = entry.day
            workout.notFeelingWell = entry.isUnwell
            return workout
        }
    }

    private func pair(_ done: [Done], of exercise: ExerciseRecord? = nil) -> FairComparison.Pair? {
        let exercise = exercise ?? squat
        return FairComparison.pair(History.sessions(of: exercise.id, in: history(done, of: exercise)), loadType: exercise.loadType)
    }

    private func chartValues(_ done: [Done], metric: ProgressMetric = .topWeight, of exercise: ExerciseRecord? = nil) -> [Double] {
        ExerciseProgress(exercise: exercise ?? squat, history: history(done, of: exercise))
            .chart(metric: metric, range: .all, unit: .kg, now: Self.now, calendar: Self.calendar)
            .points.map(\.value)
    }

    private func line(_ done: [Done], of exercise: ExerciseRecord? = nil, language: DisplayLanguage = .english) -> String {
        ChangeLine.text(
            of: exercise ?? squat, in: history(done, of: exercise), unit: .kg, now: Self.now, calendar: Self.calendar,
            language: language
        ).unicodeScalars.filter { !(0x2066...0x2069).contains($0.value) }.map(String.init).joined()
    }

    /// An easy and a hard day of the plan taking turns, the hard one last.
    private static let turns: [Done] = [
        Done(daysAgo: 18, weight: 12, day: easyDay), Done(daysAgo: 14, weight: 14, day: hardDay),
        Done(daysAgo: 11, weight: 12, day: easyDay), Done(daysAgo: 7, weight: 14, day: hardDay),
        Done(daysAgo: 4, weight: 12, day: easyDay), Done(daysAgo: 0, weight: 14, day: hardDay),
    ]

    @Test("A hard and an easy day in turns: no 'Down', no zigzag, not stronger by the order of the days")
    func turnsAreNotAChange() throws {
        #expect(line(Self.turns) == "Same as last time")
        #expect(line(Array(Self.turns.dropLast())) == "Same as last time", "The easy day is compared with the easy day")
        #expect(chartValues(Self.turns) == [14, 14, 14])
        // "Every workout" and the total lifted keep all of them.
        #expect(chartValues(Self.turns, metric: .volume).count == 6)
        #expect(ExerciseProgress(exercise: squat, history: history(Self.turns)).sessions.count == 6)
        let turns = try #require(pair(Self.turns))
        #expect(!turns.isUp)
        #expect(turns.before.topWeightKg(loadType: .total) == 14)
        #expect(turns.after.topWeightKg(loadType: .total) == 14)
    }

    @Test("The headline and the growth of eight weeks use the fair pair")
    func verdictAndGrowth() throws {
        let library = [squat.id: squat]
        let turns = history(Self.turns)
        let steady = ProgressVerdict.make(history: turns, exercises: library, now: Self.now)
        #expect(steady.kind == .steady)
        #expect(steady.compared == 1 && steady.up == 0)
        #expect(ProgressGrowth.best(history: turns, exercises: library, now: Self.now) == nil)

        let grown = history(Array(Self.turns.dropLast()) + [Done(daysAgo: 0, weight: 16, day: Self.hardDay)])
        let growth = try #require(ProgressGrowth.best(history: grown, exercises: library, now: Self.now))
        #expect(growth.fromKg == 14 && growth.toKg == 16)
        #expect(growth.fromDate == grown[1].startedAt, "The date of the session the weight comes from")
        let progress = ExerciseProgress(exercise: squat, history: grown)
        let change = ExerciseDetailView.change(progress, unit: .kg, now: Self.now, language: .english)
        #expect(change?.contains("Up ") == true && change?.contains("since ") == true)
        // Two days of the plan that differ: no change is claimed.
        let mixed = ExerciseProgress(
            exercise: squat,
            history: history([Done(daysAgo: 7, weight: 14, day: Self.hardDay), Done(daysAgo: 0, weight: 12, day: Self.easyDay)])
        )
        #expect(ExerciseDetailView.change(mixed, unit: .kg, now: Self.now, language: .english) == nil)
    }

    @Test("The seven days are counted back from the newest session: a last easy day stands with the hard one before it")
    func lastWindowIsWhole() {
        let earlier = Self.turns.map { Done(daysAgo: $0.daysAgo + 3, weight: $0.weight, day: $0.day) }
        let easyLast = earlier + [Done(daysAgo: 0, weight: 12, day: Self.easyDay)]
        #expect(chartValues(easyLast).last == 14)
        // Alone in its seven days the easy day is what was done.
        #expect(chartValues([Done(daysAgo: 9, weight: 14), Done(daysAgo: 0, weight: 12)]) == [14, 12])
    }

    @Test("Two and three sessions count only for the same workout of the plan, or none of the plan")
    func fewSessions() throws {
        #expect(pair([Done(daysAgo: 7, weight: 12, day: Self.easyDay)]) == nil)
        #expect(pair([Done(daysAgo: 7, weight: 12, day: Self.easyDay), Done(daysAgo: 0, weight: 14, day: Self.hardDay)]) == nil)
        let sameDay = try #require(pair([Done(daysAgo: 7, weight: 12, day: Self.easyDay), Done(daysAgo: 0, weight: 14, day: Self.easyDay)]))
        #expect(sameDay.isUp)
        let noPlan = try #require(pair([Done(daysAgo: 7, weight: 12), Done(daysAgo: 0, weight: 12, reps: 11)]))
        #expect(noPlan.isUp, "The same weight and more reps")
        let three = try #require(pair([
            Done(daysAgo: 9, weight: 14, day: Self.hardDay), Done(daysAgo: 5, weight: 12, day: Self.easyDay),
            Done(daysAgo: 1, weight: 16, day: Self.hardDay),
        ]))
        #expect(three.isUp)
    }

    @Test("From four sessions on, the better of the first two stands against the better of the last two")
    func fourSessions() throws {
        let up = try #require(pair([
            Done(daysAgo: 21, weight: 14, day: Self.hardDay), Done(daysAgo: 18, weight: 12, day: Self.easyDay),
            Done(daysAgo: 7, weight: 16, day: Self.hardDay), Done(daysAgo: 4, weight: 12, day: Self.easyDay),
        ]))
        #expect(up.before.topWeightKg(loadType: .total) == 14)
        #expect(up.after.topWeightKg(loadType: .total) == 16)
        #expect(up.isUp)
    }

    @Test("Lighter weeks and days of not feeling well are left out")
    func leftOut() {
        let done = [
            Done(daysAgo: 14, weight: 14), Done(daysAgo: 7, weight: 8, isUnwell: true),
            Done(daysAgo: 0, weight: 10, isLight: true),
        ]
        #expect(pair(done) == nil, "Only one session that counts")
        #expect(line(done) == "Done today", "A lighter week shows when it was, no change")
        #expect(line(done, language: .hebrew) == "בוצע היום")
        // A lighter week is drawn only when its seven days have nothing else.
        #expect(chartValues([Done(daysAgo: 8, weight: 14), Done(daysAgo: 2, weight: 10, isLight: true), Done(daysAgo: 0, weight: 8)]) == [14, 8])
        #expect(chartValues([Done(daysAgo: 14, weight: 14), Done(daysAgo: 0, weight: 10, isLight: true)]) == [14, 10])
        // The lighter week before is never what the next one is compared with.
        #expect(line([Done(daysAgo: 14, weight: 14), Done(daysAgo: 7, weight: 10, isLight: true), Done(daysAgo: 0, weight: 14)]) == "Same as last time")
    }

    @Test("For a machine that helps the least help is the best")
    func leastHelp() throws {
        let done = [Done(daysAgo: 9, weight: 30), Done(daysAgo: 2, weight: 25), Done(daysAgo: 0, weight: 35)]
        #expect(chartValues(done, of: help) == [30, 25])
        let less = try #require(pair([Done(daysAgo: 7, weight: 30), Done(daysAgo: 0, weight: 25)], of: help))
        #expect(less.isUp)
        #expect(line([Done(daysAgo: 7, weight: 30), Done(daysAgo: 0, weight: 25)], of: help) == "5 kg less help today")
    }

    @Test("The words of a change, in both languages")
    func words() {
        func reps(_ old: Int, _ new: Int, _ language: DisplayLanguage) -> String {
            line([Done(daysAgo: 7, weight: 12, reps: old), Done(daysAgo: 0, weight: 12, reps: new)], language: language)
        }
        #expect(reps(8, 10, .english) == "2 reps more than last time")
        #expect(reps(10, 8, .english) == "2 reps fewer than last time")
        #expect(reps(8, 9, .english) == "One rep more than last time")
        #expect(reps(9, 8, .hebrew) == "חזרה אחת פחות מהפעם הקודמת")
        #expect(reps(8, 10, .hebrew) == "2 חזרות יותר מהפעם הקודמת")
        let up = [Done(daysAgo: 7, weight: 12), Done(daysAgo: 3, weight: 14)]
        #expect(line(up) == "Up 2 kg on Thursday")
        #expect(line(up, language: .hebrew) == "עלייה של 2\u{00A0}ק״ג ביום חמישי")
        #expect(line([Done(daysAgo: 0, weight: 12)]) == "Done once")
    }

    @Test("What the big number of the results is")
    func valueWords() {
        func words(_ metric: ProgressMetric, _ loadType: LoadType = .total, _ language: DisplayLanguage = .english) -> String {
            ExerciseResultsView.valueWords(metric, loadType: loadType, unit: .kg, language: language)
                .unicodeScalars.filter { !(0x2066...0x2069).contains($0.value) }.map(String.init).joined()
        }
        #expect(words(.topWeight) == "kg, your best")
        #expect(words(.estimatedOneRepMax) == "kg, estimated")
        #expect(words(.volume) == "kg, most in one workout")
        #expect(words(.topWeight, .assistance) == "kg, least help")
        #expect(words(.topWeight, .total, .hebrew) == "ק״ג, השיא שלך")
        // With a shorter period chosen the heaviest weight is not the best ever.
        #expect(ExerciseResultsView.valueWords(.topWeight, loadType: .total, unit: .kg, isNarrowed: true, language: .english)
            .hasSuffix("heaviest in this time"))
        #expect(WeightCaption.text(.perHand, language: .english) == "per hand")
        #expect(WeightCaption.text(.total, language: .english) == nil)
        #expect(WeightCaption.text(.assistance, language: .english) == nil)
    }

    @Test("While there is little data the map names only the parts with sets")
    func mapParts() {
        let sets = BodyPart.sets([.chest: 3, .back: 2])
        #expect(BodyNumbers.shownParts(sets, hidesZeros: true) == [.chest, .back])
        #expect(BodyNumbers.shownParts(sets, hidesZeros: false) == BodyPart.allCases)
    }
}
