import Foundation
@testable import LiftCore

// Synthetic data for the Backup tests. Nothing here is real training history: every name, weight,
// note and time stamp is generated from a seed.

enum BackupFixtures {
    /// 2025-01-01T00:00:00Z: the start of the synthetic history.
    static let historyStart = Date(timeIntervalSince1970: 1_735_689_600)
    static let day: TimeInterval = 86_400

    /// Notes that stress the writers: Hebrew, commas, quotes, line breaks, tabs, a backslash.
    static let awkwardNotes: [String] = [
        "",
        "Synthetic note",
        "הערה סינתטית",
        "הערה, עם פסיק",
        "He said \"one more\", then stopped",
        "Line one\nLine two",
        "Windows line\r\nbreak",
        "Tab\there and a back\\slash",
        "  padded with spaces  ",
        "שורה ראשונה\nשורה \"שנייה\", עם פסיק",
        "=SUM(1,2)",
        "50% / 2 sets",
    ]

    /// A large synthetic document: about 2 700 sets in 150 workouts plus every other kind of record.
    static func largeDocument(seed: UInt64 = 2026, workoutCount: Int = 150) -> BackupDocument {
        var random = SyntheticRandom(seed: seed)

        let exercises: [ExerciseRecord] = (0..<30).map { number in
            ExerciseRecord(
                id: random.uuid(),
                name: "Synthetic Exercise \(number < 10 ? "0" : "")\(number)",
                muscleGroup: random.pick(MuscleGroup.allCases),
                equipment: random.pick(Equipment.allCases),
                loadType: random.pick(LoadType.allCases),
                repMin: random.int(6...12),
                repMax: random.int(13...20),
                stepKg: random.pick([1, 1.25, 2, 2.5, 5]),
                restSeconds: random.pick([60, 90, 120, 150, 180]),
                isFloorExercise: random.chance(0.1),
                isArchived: random.chance(0.1),
                isCustom: random.chance(0.3),
                neverSuggest: random.chance(0.05),
                machineSetting: random.chance(0.3) ? "Seat \(random.int(1...9))" : nil,
                formNotes: random.chance(0.2) ? random.pick(awkwardNotes) : nil,
                videoURL: random.chance(0.1) ? "https://example.com/synthetic/\(number)" : nil,
                movementID: number % 10 == 0 ? "synthetic-movement-\(number)" : nil,
                updatedAt: random.date(after: historyStart, within: 30 * day)
            )
        }

        let plans: [PlanRecord] = (0..<2).map { planNumber in
            PlanRecord(
                id: random.uuid(),
                name: "Synthetic Plan \(planNumber)",
                isActive: planNumber == 0,
                sortOrder: planNumber,
                days: (0..<4).map { dayNumber in
                    PlanDayRecord(
                        id: random.uuid(),
                        name: "Synthetic Day \(planNumber)-\(dayNumber)",
                        weekday: random.chance(0.8) ? dayNumber + 1 : nil,
                        colorHex: random.pick(["#C8202F", "#1550C0", "#F4B400", "#0B7A3E"]),
                        sortOrder: dayNumber,
                        items: (0..<6).map { itemNumber in
                            PlanItemRecord(
                                id: random.uuid(),
                                exerciseID: random.pick(exercises).id,
                                order: itemNumber,
                                plannedSets: random.int(2...4),
                                repMinOverride: random.chance(0.2) ? random.int(6...10) : nil,
                                repMaxOverride: random.chance(0.2) ? random.int(11...15) : nil,
                                restSecondsOverride: random.chance(0.2) ? 200 : nil,
                                stepKgOverride: random.chance(0.2) ? 1.25 : nil,
                                supersetGroup: random.chance(0.1) ? 1 : nil,
                                updatedAt: random.date(after: historyStart, within: 30 * day)
                            )
                        },
                        updatedAt: random.date(after: historyStart, within: 30 * day)
                    )
                },
                blockStartDate: planNumber == 0 ? historyStart : nil,
                blockLengthWeeks: planNumber == 0 ? 6 : nil,
                deloadEveryWeeks: planNumber == 0 ? 5 : nil,
                updatedAt: random.date(after: historyStart, within: 30 * day)
            )
        }
        let planDays = plans.flatMap(\.days)

        let reasons = Fixtures.allReasons
        let workouts: [WorkoutRecord] = (0..<workoutCount).map { number in
            let workoutID = random.uuid()
            let start = random.date(after: historyStart.addingTimeInterval(Double(number) * 2 * day), within: day)
            let isLast = number == workoutCount - 1
            let exerciseCount = random.int(5...7)
            let workoutExercises: [WorkoutExerciseRecord] = (0..<exerciseCount).map { exerciseNumber in
                let setCount = random.int(2...4)
                let sets: [SetRecord] = (0..<setCount).map { setNumber in
                    let done = !(isLast && random.chance(0.5))
                    return SetRecord(
                        id: random.uuid(),
                        order: setNumber,
                        type: random.chance(0.8) ? .working : random.pick(SetType.allCases),
                        weightKg: random.chance(0.05) ? nil : Double(random.int(4...80)) * 1.25,
                        reps: random.chance(0.03) ? nil : random.int(5...20),
                        rir: random.chance(0.15) ? nil : Double(random.int(0...8)) / 2,
                        completedAt: done ? random.date(after: start, within: 5400) : nil,
                        updatedAt: random.date(after: start, within: 7200)
                    )
                }
                return WorkoutExerciseRecord(
                    id: random.uuid(),
                    exerciseID: random.pick(exercises).id,
                    order: exerciseNumber,
                    notes: random.chance(0.3) ? random.pick(awkwardNotes) : "",
                    machine: random.chance(0.2) ? "Machine \(random.int(1...5)), seat \(random.int(1...9))" : nil,
                    plannedSets: setCount,
                    repMin: random.int(6...12),
                    repMax: random.int(13...20),
                    restSeconds: random.pick([60, 90, 120, 150, 180]),
                    stepKg: random.pick([1, 1.25, 2, 2.5, 5]),
                    supersetGroup: random.chance(0.1) ? 1 : nil,
                    isFromPlan: random.chance(0.9),
                    suggestion: random.chance(0.5) ? Fixtures.fullSuggestion(reason: random.pick(reasons)) : nil,
                    suggestionAccepted: random.chance(0.5) ? random.chance(0.7) : nil,
                    sets: sets,
                    updatedAt: random.date(after: start, within: 7200)
                )
            }
            let cardio: [CardioRecord] = (0..<random.int(0...2)).map { _ in
                CardioRecord(
                    id: random.uuid(),
                    workoutID: workoutID,
                    date: random.date(after: start, within: 5400),
                    type: random.chance(0.8) ? random.pick(CardioType.allCases).rawValue : "Synthetic stairs",
                    minutes: random.chance(0.1) ? nil : Double(random.int(5...45)),
                    speedKmh: random.chance(0.4) ? nil : Double(random.int(40...70)) / 10,
                    inclinePercent: random.chance(0.5) ? nil : Double(random.int(0...12)),
                    notes: random.chance(0.2) ? random.pick(awkwardNotes) : "",
                    updatedAt: random.date(after: start, within: 7200)
                )
            }
            return WorkoutRecord(
                id: workoutID,
                planDayID: random.chance(0.9) ? random.pick(planDays).id : nil,
                name: "Synthetic Workout \(number % 4)",
                colorHex: random.pick(["#C8202F", "#1550C0", "#F4B400", "#0B7A3E"]),
                startedAt: start,
                endedAt: isLast ? nil : start.addingTimeInterval(Double(random.int(1800...5400))),
                status: isLast ? .open : .done,
                notes: random.chance(0.4) ? random.pick(awkwardNotes) : "",
                notFeelingWell: random.chance(0.05),
                isDeload: random.chance(0.05),
                averageHeartRate: random.chance(0.2) ? Double(random.int(900...1500)) / 10 : nil,
                exercises: workoutExercises,
                cardio: cardio,
                updatedAt: random.date(after: start, within: 7200)
            )
        }

        let standaloneCardio: [CardioRecord] = (0..<20).map { number in
            let date = random.date(after: historyStart.addingTimeInterval(Double(number) * 9 * day), within: day)
            return CardioRecord(
                id: random.uuid(),
                date: date,
                type: random.pick(CardioType.allCases),
                minutes: Double(random.int(10...60)),
                speedKmh: random.chance(0.5) ? 5.5 : nil,
                inclinePercent: nil,
                notes: random.chance(0.3) ? random.pick(awkwardNotes) : "",
                updatedAt: random.date(after: date, within: 3600)
            )
        }

        let measurements: [BodyMeasurementRecord] = (0..<200).map { number in
            let date = random.date(after: historyStart.addingTimeInterval(Double(number) * 1.5 * day), within: day)
            let isWaist = number % 7 == 0
            return BodyMeasurementRecord(
                id: random.uuid(),
                date: date,
                kind: isWaist ? .waist : .weight,
                value: isWaist ? Double(random.int(850...950)) / 10 : Double(random.int(840...960)) / 10,
                isApproximate: random.chance(0.1),
                note: random.chance(0.1) ? random.pick(awkwardNotes) : "",
                updatedAt: random.date(after: date, within: 3600)
            )
        }

        let nutrition: [DailyNutritionRecord] = (0..<40).map { number in
            let dayStart = historyStart.addingTimeInterval(Double(number) * day)
            let dayOfMonth = number % 28 + 1
            let month = number / 28 + 1
            return DailyNutritionRecord(
                id: random.uuid(),
                dayKey: "2025-0\(month)-\(dayOfMonth < 10 ? "0" : "")\(dayOfMonth)",
                steps: random.chance(0.2) ? nil : random.int(2000...15000),
                items: (0..<random.int(0...4)).map { itemNumber in
                    NutritionItemRecord(
                        id: random.uuid(),
                        name: "Synthetic food \(itemNumber)",
                        proteinGrams: random.chance(0.1) ? nil : Double(random.int(0...600)) / 10,
                        calories: random.chance(0.1) ? nil : Double(random.int(50...900)),
                        loggedAt: random.date(after: dayStart, within: day),
                        updatedAt: random.date(after: dayStart, within: day)
                    )
                },
                updatedAt: random.date(after: dayStart, within: day)
            )
        }

        let foods: [SavedFoodRecord] = (0..<10).map { number in
            SavedFoodRecord(
                id: random.uuid(),
                name: number == 3 ? "מזון סינתטי" : "Synthetic saved food \(number)",
                proteinGrams: random.chance(0.2) ? nil : Double(random.int(0...500)) / 10,
                calories: random.chance(0.2) ? nil : Double(random.int(50...700)),
                updatedAt: random.date(after: historyStart, within: 30 * day)
            )
        }

        let goal = GoalRecord(
            id: random.uuid(),
            startWeightKg: 96.4,
            startDate: historyStart,
            targetMinKg: 84,
            targetMaxKg: 86,
            targetDate: historyStart.addingTimeInterval(200 * day),
            dailyProteinGrams: 160,
            dailyCalories: 2100,
            dailySteps: 9000,
            weeklyCardioMinutes: 120,
            updatedAt: random.date(after: historyStart, within: 30 * day)
        )

        return BackupDocument(
            exportedAt: Date(timeIntervalSince1970: 1_780_000_000.25),
            appVersion: "synthetic 1.0 (1)",
            contents: BackupContents(
                exercises: exercises,
                plans: plans,
                workouts: workouts,
                cardio: standaloneCardio,
                bodyMeasurements: measurements,
                dailyNutrition: nutrition,
                savedFoods: foods,
                goals: [goal],
                settings: [
                    "weightUnit": "kg",
                    "firstWeekday": "1",
                    "timerSound": "default",
                    "onboardingDone": "true",
                    "שפה": "עברית",
                ]
            )
        )
    }

    /// A tiny hand-made document with one record of every kind, at whole-second times.
    static func smallDocument() -> BackupDocument {
        let exercise = ExerciseRecord(
            id: Fixed.uuid(500),
            name: "Synthetic Press",
            muscleGroup: .chest,
            equipment: .machine,
            loadType: .total,
            repMin: 10,
            repMax: 12,
            stepKg: 2.5,
            restSeconds: 150,
            updatedAt: Fixed.time(1)
        )
        let plan = PlanRecord(
            id: Fixed.uuid(3),
            name: "Synthetic Plan",
            isActive: true,
            days: [
                PlanDayRecord(
                    id: Fixed.uuid(600),
                    name: "Day A",
                    weekday: 1,
                    colorHex: "#C8202F",
                    sortOrder: 0,
                    items: [
                        PlanItemRecord(
                            id: Fixed.uuid(700),
                            exerciseID: exercise.id,
                            order: 0,
                            plannedSets: 3,
                            updatedAt: Fixed.time(2)
                        ),
                    ],
                    updatedAt: Fixed.time(3)
                ),
            ],
            updatedAt: Fixed.time(4)
        )
        let workout = WorkoutRecord(
            id: Fixed.uuid(1),
            planDayID: Fixed.uuid(600),
            name: "Day A",
            colorHex: "#C8202F",
            startedAt: Fixed.time(100),
            endedAt: Fixed.time(3700),
            status: .done,
            notes: "אימון סינתטי",
            exercises: [
                WorkoutExerciseRecord(
                    id: Fixed.uuid(200),
                    exerciseID: exercise.id,
                    order: 0,
                    plannedSets: 3,
                    repMin: 10,
                    repMax: 12,
                    restSeconds: 150,
                    stepKg: 2.5,
                    isFromPlan: true,
                    sets: [
                        SetRecord(
                            id: Fixed.uuid(101),
                            order: 0,
                            weightKg: 40,
                            reps: 12,
                            rir: 2.5,
                            completedAt: Fixed.time(200),
                            updatedAt: Fixed.time(200)
                        ),
                        SetRecord(
                            id: Fixed.uuid(102),
                            order: 1,
                            weightKg: 42.5,
                            reps: 10,
                            completedAt: Fixed.time(400),
                            updatedAt: Fixed.time(400)
                        ),
                    ],
                    updatedAt: Fixed.time(400)
                ),
            ],
            cardio: [
                CardioRecord(
                    id: Fixed.uuid(300),
                    workoutID: Fixed.uuid(1),
                    date: Fixed.time(3000),
                    type: CardioType.treadmill,
                    minutes: 10,
                    updatedAt: Fixed.time(3600)
                ),
            ],
            updatedAt: Fixed.time(3700)
        )
        return BackupDocument(
            exportedAt: Fixed.time(10_000),
            appVersion: "synthetic 1.0 (1)",
            contents: BackupContents(
                exercises: [exercise],
                plans: [plan],
                workouts: [workout],
                cardio: [
                    CardioRecord(
                        id: Fixed.uuid(301),
                        date: Fixed.time(90_000),
                        type: CardioType.walk,
                        minutes: 30,
                        updatedAt: Fixed.time(90_100)
                    ),
                ],
                bodyMeasurements: [
                    BodyMeasurementRecord(
                        id: Fixed.uuid(800),
                        date: Fixed.time(50),
                        kind: .weight,
                        value: 92.4,
                        isApproximate: true,
                        updatedAt: Fixed.time(60)
                    ),
                ],
                dailyNutrition: [
                    DailyNutritionRecord(
                        id: Fixed.uuid(820),
                        dayKey: "2026-05-28",
                        steps: 9000,
                        items: [
                            NutritionItemRecord(
                                id: Fixed.uuid(810),
                                name: "Synthetic shake",
                                proteinGrams: 24,
                                loggedAt: Fixed.time(500),
                                updatedAt: Fixed.time(500)
                            ),
                        ],
                        updatedAt: Fixed.time(600)
                    ),
                ],
                savedFoods: [
                    SavedFoodRecord(id: Fixed.uuid(830), name: "Synthetic shake", proteinGrams: 24, updatedAt: Fixed.time(7)),
                ],
                goals: [GoalRecord(id: Fixed.uuid(840), targetMinKg: 84, targetMaxKg: 86, updatedAt: Fixed.time(8))],
                settings: ["weightUnit": "kg"]
            )
        )
    }
}

extension BackupContents {
    /// The same records with every array, at every depth, in a different order.
    func shuffled(using random: inout SyntheticRandom) -> BackupContents {
        var copy = self
        copy.exercises.shuffle(using: &random)
        copy.plans = plans.map { plan in
            var plan = plan
            plan.days = plan.days.map { day in
                var day = day
                day.items.shuffle(using: &random)
                return day
            }
            plan.days.shuffle(using: &random)
            return plan
        }
        copy.plans.shuffle(using: &random)
        copy.workouts = workouts.map { workout in
            var workout = workout
            workout.exercises = workout.exercises.map { exercise in
                var exercise = exercise
                exercise.sets.shuffle(using: &random)
                return exercise
            }
            workout.exercises.shuffle(using: &random)
            workout.cardio.shuffle(using: &random)
            return workout
        }
        copy.workouts.shuffle(using: &random)
        copy.cardio.shuffle(using: &random)
        copy.bodyMeasurements.shuffle(using: &random)
        copy.dailyNutrition = dailyNutrition.map { day in
            var day = day
            day.items.shuffle(using: &random)
            return day
        }
        copy.dailyNutrition.shuffle(using: &random)
        copy.savedFoods.shuffle(using: &random)
        copy.goals.shuffle(using: &random)
        return copy
    }

    /// Every set with the ids of its workout and workout exercise.
    var allSets: [SetRecord] {
        workouts.flatMap { $0.exercises.flatMap(\.sets) }
    }

    /// The UUIDs of every record, per kind, duplicates included.
    func allIDs(of entity: MergeEntity) -> [UUID] {
        switch entity {
        case .exercise: exercises.map(\.id)
        case .plan: plans.map(\.id)
        case .planDay: plans.flatMap(\.days).map(\.id)
        case .planItem: plans.flatMap(\.days).flatMap(\.items).map(\.id)
        case .workout: workouts.map(\.id)
        case .workoutExercise: workouts.flatMap(\.exercises).map(\.id)
        case .set: allSets.map(\.id)
        case .cardio: cardio.map(\.id) + workouts.flatMap(\.cardio).map(\.id)
        case .bodyMeasurement: bodyMeasurements.map(\.id)
        case .dailyNutrition: dailyNutrition.map(\.id)
        case .nutritionItem: dailyNutrition.flatMap(\.items).map(\.id)
        case .savedFood: savedFoods.map(\.id)
        case .goal: goals.map(\.id)
        case .setting: []
        }
    }
}
