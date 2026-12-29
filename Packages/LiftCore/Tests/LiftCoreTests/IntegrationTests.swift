import Foundation
import Testing
@testable import LiftCore

/// Checks that the LiftCore modules agree with each other: one workout order, one range dash, and
/// the seeded data flowing through progression, schedule, records, backup and CSV.
@Suite("Integration: the modules together")
struct IntegrationTests {
    // MARK: Fixtures

    private static let calendar = TimeFixtures.jerusalem
    /// Sunday 2026-05-31, 18:00 in Israel.
    private static let sunday = TimeFixtures.local(2026, 5, 31, 18)
    private static let stamp = Fixed.now

    private static let library = SeedData.exerciseLibrary(updatedAt: stamp)
    private static let plan = SeedData.examplePlan(updatedAt: stamp)
    private static let exercisesByID = Dictionary(uniqueKeysWithValues: library.map { ($0.id, $0) })

    /// A finished workout of one day of the example plan: every planned set done with the same
    /// weight, the top of the rep range and the given RIR.
    private static func workout(
        of day: PlanDayRecord,
        startedAt: Date,
        weightKg: Double,
        rir: Double?,
        id: UUID = UUID()
    ) throws -> WorkoutRecord {
        let exercises = try day.orderedItems.map { item -> WorkoutExerciseRecord in
            let exercise = try #require(exercisesByID[item.exerciseID])
            let target = ProgressionTarget(exercise: exercise, planItem: item)
            return WorkoutExerciseRecord(
                exerciseID: exercise.id,
                order: item.order,
                plannedSets: target.plannedSets,
                repMin: target.repMin,
                repMax: target.repMax,
                restSeconds: exercise.restSeconds,
                stepKg: target.stepKg,
                isFromPlan: true,
                sets: (0..<target.plannedSets).map { index in
                    SetRecord(
                        order: index,
                        weightKg: weightKg,
                        reps: target.repMax,
                        rir: rir,
                        completedAt: startedAt.addingTimeInterval(Double(index + 1) * 180),
                        updatedAt: stamp
                    )
                },
                updatedAt: stamp
            )
        }
        return WorkoutRecord(
            id: id,
            planDayID: day.id,
            name: day.name,
            colorHex: day.colorHex,
            startedAt: startedAt,
            endedAt: startedAt.addingTimeInterval(3_600),
            status: .done,
            exercises: exercises,
            updatedAt: stamp
        )
    }

    private static func bareWorkout(_ number: Int, startedAt: Date, endedAt: Date?) -> WorkoutRecord {
        WorkoutRecord(
            id: Fixed.uuid(number),
            name: "W\(number)",
            colorHex: SeedData.PlateColorHex.red,
            startedAt: startedAt,
            endedAt: endedAt,
            status: endedAt == nil ? .open : .done,
            updatedAt: stamp
        )
    }

    // MARK: One workout order

    @Test func workoutOrderIsStartThenEndThenID() {
        let start = Self.sunday
        let early = Self.bareWorkout(9, startedAt: start.addingTimeInterval(-60), endedAt: start)
        let open = Self.bareWorkout(8, startedAt: start, endedAt: nil)
        let shortB = Self.bareWorkout(3, startedAt: start, endedAt: start.addingTimeInterval(600))
        let shortA = Self.bareWorkout(2, startedAt: start, endedAt: start.addingTimeInterval(600))
        let long = Self.bareWorkout(1, startedAt: start, endedAt: start.addingTimeInterval(7_200))
        let expected = [early, open, shortA, shortB, long].map(\.id)

        for input in [[long, shortB, shortA, open, early], [shortB, early, long, open, shortA]] {
            #expect(input.sorted(by: History.isOrderedBefore).map(\.id) == expected)
        }
        // Irreflexive, as a sort predicate must be.
        #expect(!History.isOrderedBefore(long, long))
        #expect(History.isOrderedBefore(shortA, shortB) && !History.isOrderedBefore(shortB, shortA))
    }

    @Test func historyScheduleAndCSVListWorkoutsInTheSameOrder() {
        let start = Self.sunday
        // Same start; the id order (1 < 2 < 3) differs from the end-time order (3, 2, 1).
        let first = Self.bareWorkout(3, startedAt: start, endedAt: start.addingTimeInterval(600))
        let second = Self.bareWorkout(2, startedAt: start, endedAt: start.addingTimeInterval(1_200))
        let third = Self.bareWorkout(1, startedAt: start, endedAt: start.addingTimeInterval(1_800))
        let input = [second, third, first]
        let expected = [first, second, third].map(\.id)

        #expect(History.chronological(input).map(\.id) == expected)

        let today = DayKey(start, calendar: Self.calendar)
        #expect(Schedule.workouts(input, on: today, calendar: Self.calendar).map(\.id) == expected)
        let week = Schedule.week(containing: start, calendar: Self.calendar)
        #expect(Schedule.workouts(input, in: week, calendar: Self.calendar).map(\.id) == expected)

        // One set per workout so that each gives one CSV row; the "Workout" column is the name.
        let withSets = input.map { workout -> WorkoutRecord in
            var workout = workout
            workout.exercises = [
                WorkoutExerciseRecord(
                    exerciseID: SeedData.ExerciseID.legPress, order: 0, plannedSets: 1, repMin: 10, repMax: 12,
                    restSeconds: 120, stepKg: 5, isFromPlan: false,
                    sets: [SetRecord(order: 0, weightKg: 100, reps: 10, updatedAt: Self.stamp)],
                    updatedAt: Self.stamp
                ),
            ]
            return workout
        }
        let rows = SetsCSV.rows(workouts: withSets, exercises: Self.library, calendar: Self.calendar)
        #expect(rows.map { $0[1] } == ["W3", "W2", "W1"])
        #expect(rows.allSatisfy { $0[2] == "Leg Press" })
    }

    // MARK: One range dash

    @Test func rirAndRepRangesShareTheRangeSeparator() {
        #expect(RIR.display(2.5) == "2\(Formatting.rangeSeparator)3")
        #expect(Formatting.repRange(10, 12) == "10\(Formatting.rangeSeparator)12")
        #expect(RIR.displayTokens.filter { $0.contains(Formatting.rangeSeparator) }.count == 4)
    }

    // MARK: Seed → progression

    @Test func everySeededPlanItemStartsWithoutAWeight() throws {
        for day in Self.plan.orderedDays {
            let targets = try day.orderedItems.map { item in
                ProgressionTarget(exercise: try #require(Self.exercisesByID[item.exerciseID]), planItem: item)
            }
            let suggestions = ProgressionEngine.suggestions(
                for: targets, planDayID: day.id, history: [], before: Self.sunday
            )
            #expect(suggestions.count == day.items.count)
            for (suggestion, target) in zip(suggestions, targets) {
                #expect(suggestion.kind == .firstTime)
                #expect(suggestion.reason == .noHistory)
                #expect(suggestion.weightKg == nil)
                #expect(suggestion.alternativeWeightKg == nil)
                #expect(suggestion.repsLow == target.repMin)
                #expect(suggestion.repsHigh == target.repMax)
            }
        }
    }

    @Test func aFullSeededWorkoutEarnsAtMostTwoRecommendedIncreases() throws {
        let upperA = try #require(Self.plan.orderedDays.first)
        let lastWeek = try Self.workout(
            of: upperA, startedAt: Self.sunday.addingTimeInterval(-7 * 86_400), weightKg: 20, rir: 3
        )
        let targets = try upperA.orderedItems.map { item in
            ProgressionTarget(exercise: try #require(Self.exercisesByID[item.exerciseID]), planItem: item)
        }
        let suggestions = ProgressionEngine.suggestions(
            for: targets, planDayID: upperA.id, history: [lastWeek], before: Self.sunday
        )
        // Every exercise earned its step (all sets at the top with RIR 3)…
        #expect(suggestions.allSatisfy { $0.kind == .increase && $0.comparedSameDay })
        for (suggestion, target) in zip(suggestions, targets) {
            #expect(suggestion.weightKg == 20 + target.stepKg)
            #expect(suggestion.basedOnWorkoutID == lastWeek.id)
        }
        // …and rule 7 recommends only the first two.
        #expect(suggestions.map(\.exceedsRecommendedIncreases) == [false, false, true, true, true, true, true])
    }

    @Test func aBlankRIRInASeededWorkoutHoldsTheWeight() throws {
        let upperA = try #require(Self.plan.orderedDays.first)
        let lastWeek = try Self.workout(
            of: upperA, startedAt: Self.sunday.addingTimeInterval(-7 * 86_400), weightKg: 20, rir: nil
        )
        let item = try #require(upperA.orderedItems.first)
        let target = ProgressionTarget(exercise: try #require(Self.exercisesByID[item.exerciseID]), planItem: item)
        let suggestion = ProgressionEngine.suggest(
            for: target, planDayID: upperA.id, history: [lastWeek], before: Self.sunday
        )
        #expect(suggestion.kind == .hold)
        #expect(suggestion.weightKg == 20)
        #expect(suggestion.reason == .missingRIR(missing: target.plannedSets, sets: target.plannedSets))
    }

    // MARK: Seed → schedule

    @Test func theSeededPlanIsDueOnItsWeekdays() throws {
        // 2026-05-31 is a Sunday: Upper A is due and Lower A (Monday) is next.
        let today = Schedule.today(plan: Self.plan, workouts: [], now: Self.sunday, calendar: Self.calendar)
        #expect(today.today.string == "2026-05-31")
        #expect(today.kind == .workoutDue)
        #expect(today.due?.planDay.id == SeedData.PlanID.upperA)
        #expect(today.next?.planDay.id == SeedData.PlanID.lowerA)
        #expect(today.next?.daysFromToday == 1)
        #expect(today.block == nil)

        let done = try Self.workout(
            of: try #require(Self.plan.orderedDays.first),
            startedAt: Self.sunday.addingTimeInterval(-3_600), weightKg: 20, rir: 2
        )
        let after = Schedule.today(plan: Self.plan, workouts: [done], now: Self.sunday, calendar: Self.calendar)
        #expect(after.kind == .workoutDone)
        #expect(after.due == nil)
        #expect(after.doneCount == 1)
    }

    // MARK: Seed → records and volume

    @Test func recordsAndVolumeUseTheSeededLoadTypes() throws {
        let upperA = try #require(Self.plan.orderedDays.first)
        let first = try Self.workout(
            of: upperA, startedAt: Self.sunday.addingTimeInterval(-7 * 86_400), weightKg: 20, rir: 2
        )
        let second = try Self.workout(of: upperA, startedAt: Self.sunday, weightKg: 22.5, rir: 2)
        let loadTypes = LoadType.table(for: Self.library)
        #expect(loadTypes.count == Self.library.count)

        // The first workout of an exercise sets no records; the heavier second one does.
        #expect(PersonalRecords.newRecords(in: first, history: [], loadTypes: loadTypes).isEmpty)
        let events = PersonalRecords.newRecords(in: second, history: [first], loadTypes: loadTypes)
        let heaviest = events.filter { $0.kind == .heaviestWeight }
        #expect(Set(heaviest.map(\.exerciseID)) == Set(upperA.items.map(\.exerciseID)))
        #expect(heaviest.allSatisfy { $0.oldValue == 20 && $0.newValue == 22.5 })

        let all = PersonalRecords.allRecords(in: [first, second], loadTypes: loadTypes)
        #expect(all[SeedData.ExerciseID.chestPressMachine]?.heaviestWeight?.value == 22.5)

        // One-Arm DB Row is logged per hand, so its volume counts both hands.
        let row = try #require(second.exercises.first { $0.exerciseID == SeedData.ExerciseID.oneArmDBRow })
        let rowLoadType = try #require(loadTypes[row.exerciseID])
        #expect(rowLoadType == .perHand)
        let perHand = try #require(Volume.volume(of: row, loadType: rowLoadType))
        let asTotal = try #require(Volume.volume(of: row, loadType: .total))
        #expect(perHand == 2 * asTotal)
        #expect(Volume.volume(of: second, loadTypes: loadTypes) > 0)
        #expect(Volume.setCounts(of: second).working == upperA.items.map(\.plannedSets).reduce(0, +))
    }

    // MARK: Seed → backup

    @Test func aSeededInstallSurvivesBackupAndRestore() throws {
        let workout = try Self.workout(
            of: try #require(Self.plan.orderedDays.first),
            startedAt: Self.sunday, weightKg: 20, rir: 2.5, id: Fixed.uuid(77)
        )
        var withSuggestions = workout
        withSuggestions.exercises = workout.exercises.enumerated().map { index, exercise in
            var exercise = exercise
            exercise.suggestion = Suggestion(
                kind: .hold, weightKg: 20, repsLow: exercise.repMin, repsHigh: exercise.repMax,
                reason: Fixtures.allReasons[index % Fixtures.allReasons.count]
            )
            return exercise
        }
        let contents = BackupContents(
            exercises: Self.library,
            plans: [Self.plan],
            workouts: [withSuggestions],
            settings: ["weightUnit": WeightUnit.kg.rawValue]
        )
        let document = BackupDocument(exportedAt: Self.stamp, appVersion: "1.0", contents: contents)

        let data = try BackupCoder.encode(document)
        let restored = try BackupCoder.decode(data)
        #expect(restored.canonicalized() == document.canonicalized())
        #expect(try BackupCoder.encode(restored) == data)

        // Into an empty store everything is new; a second restore changes nothing.
        let intoEmpty = MergePlan.make(document: restored, existing: BackupContents())
        #expect(intoEmpty.summary[.exercise].new == 36)
        #expect(intoEmpty.summary[.plan].new == 1)
        #expect(intoEmpty.summary[.planDay].new == 4)
        #expect(intoEmpty.summary[.planItem].new == 26)
        #expect(intoEmpty.summary[.workout].new == 1)
        #expect(intoEmpty.summary[.setting].new == 1)
        let store = intoEmpty.applying(to: BackupContents())
        #expect(store == contents.canonicalized())
        #expect(!MergePlan.make(document: restored, existing: store).hasChanges)

        // Seeding again over the restored store adds nothing: the seeded ids are stable.
        #expect(SeedData.exercisesMissing(from: Set(store.exercises.map(\.id)), updatedAt: Self.stamp).isEmpty)
    }

    // MARK: Seed → plates

    @Test func theSeededPlateLoadedMachineUsesPlatesOnlyMode() throws {
        let legPress = try #require(Self.exercisesByID[SeedData.ExerciseID.inclineLegPress45])
        #expect(legPress.loadType == .platesOnly)
        // One step up from 100 kg on the 45° leg press, loaded without a bar.
        let target = try #require(
            ProgressionEngine.increasedWeight(from: 100, stepKg: legPress.stepKg, loadType: legPress.loadType)
        )
        let result = PlateCalculator.platesOnly(target: target, plates: PlateCalculator.standardPlates(for: .kg))
        #expect(result.barWeight == 0)
        let load = try #require(result.closest)
        #expect(load.total == 2 * load.perSideWeight)
        #expect(abs(load.total - target) <= 1.25)
    }
}

/// The shared date arithmetic behind ``DayKey`` and ``BackupDate``.
@Suite("CivilDate: shared Gregorian arithmetic")
struct CivilDateTests {
    @Test func knownDays() {
        #expect(CivilDate.daysFromCivil(year: 1970, month: 1, day: 1) == 0)
        #expect(CivilDate.daysFromCivil(year: 2001, month: 1, day: 1) == 11_323)
        #expect(CivilDate.daysFromCivil(year: 2024, month: 2, day: 29) == 19_782)
        #expect(CivilDate.daysFromCivil(year: 1, month: 1, day: 1) == -719_162)
        #expect(CivilDate.daysFromCivil(year: 9999, month: 12, day: 31) == 2_932_896)
        let leapDay = CivilDate.civilFromDays(19_782)
        #expect(leapDay.year == 2024 && leapDay.month == 2 && leapDay.day == 29)
        let yearZero = CivilDate.civilFromDays(CivilDate.daysFromCivil(year: 0, month: 3, day: 1) - 1)
        #expect(yearZero.year == 0 && yearZero.month == 2 && yearZero.day == 29)
    }

    @Test func leapYearsAndMonthLengths() {
        #expect(CivilDate.isLeapYear(2024) && CivilDate.isLeapYear(2000) && CivilDate.isLeapYear(0))
        #expect(!CivilDate.isLeapYear(2023) && !CivilDate.isLeapYear(1900) && !CivilDate.isLeapYear(2100))
        #expect((1...12).map { CivilDate.daysInMonth($0, year: 2023) } == [31, 28, 31, 30, 31, 30, 31, 31, 30, 31, 30, 31])
        #expect(CivilDate.daysInMonth(2, year: 2024) == 29)
        #expect((1...12).map { CivilDate.daysInMonth($0, year: 2024) }.reduce(0, +) == 366)
    }

    @Test func flooringDivisionAndRemainder() {
        #expect(CivilDate.floorDivide(7, 2) == 3)
        #expect(CivilDate.floorDivide(-7, 2) == -4)
        #expect(CivilDate.floorDivide(-8, 2) == -4)
        #expect(CivilDate.floorDivide(Int64(-1), 86_400) == -1)
        #expect(CivilDate.floorMod(-1, 7) == 6)
        #expect(CivilDate.floorMod(14, 7) == 0)
        #expect(CivilDate.floorMod(-14, 7) == 0)
        for value in -50...50 {
            #expect(CivilDate.floorDivide(value, 7) * 7 + CivilDate.floorMod(value, 7) == value)
            #expect((0..<7).contains(CivilDate.floorMod(value, 7)))
        }
    }

    @Test func zeroPadding() {
        #expect(CivilDate.padded(7, width: 2) == "07")
        #expect(CivilDate.padded(0, width: 4) == "0000")
        #expect(CivilDate.padded(12_345, width: 4) == "12345")
        #expect(CivilDate.padded(UInt64(125), width: 9) == "000000125")
    }

    @Test func dayKeyAndBackupDateAgreeOnEveryDay() throws {
        // The day key of a UTC noon and the date part of its backup text are the same text.
        let utc = TimeFixtures.utcCalendar
        var day = TimeFixtures.key("1999-12-25")
        for _ in 0..<2_000 {
            let noon = day.startDate(in: utc).addingTimeInterval(12 * 3_600)
            let text = try #require(BackupDate.string(from: noon))
            #expect(text == day.string + "T12:00:00.000Z")
            #expect(DayKey(try #require(BackupDate.date(from: text)), calendar: utc) == day)
            day = day.adding(days: 7)
        }
    }
}
