import Foundation
import LiftCore

/// Made-up histories for the chart samples screen (`ProgressSamplesView`) and for unit tests.
///
/// **Test and screenshot data only.** Nothing here is ever written to a store and nothing here is
/// shown to a user: the samples screen exists only in a UI-test launch with the gallery
/// (`LaunchEnvironment.options.showsGallery`). The samples cover what the seeded history
/// (`TestFixtures`) does not have: a whole year, planned lighter weeks, an assistance exercise,
/// sessions with missing values, very large numbers and a very long name.
enum ProgressSamples {
    /// One exercise with a history of its own.
    struct Sample: Identifiable, Sendable {
        /// Stable name for identifiers: `"year"`, `"assistance"`, …
        let id: String
        /// What the sample is for (English only; the screen is a test screen).
        let title: String
        let exercise: ExerciseRecord
        /// Finished workouts, oldest first.
        let history: [WorkoutRecord]
    }

    /// One logged set of a sample.
    struct SetSpec: Sendable {
        var type: SetType = .working
        var weightKg: Double?
        var reps: Int?
        var rir: Double?

        init(_ weightKg: Double?, _ reps: Int?, rir: Double? = nil, type: SetType = .working) {
            self.type = type
            self.weightKg = weightKg
            self.reps = reps
            self.rir = rir
        }
    }

    /// Every sample, for a given "now".
    static func all(now: Date) -> [Sample] {
        [year(now: now), assistance(now: now), gaps(now: now), heavy(now: now), single(now: now)]
    }

    // MARK: Samples

    /// A year of weekly sessions with double progression, a lighter week every sixth week, warm-ups
    /// and now and then a drop set.
    static func year(now: Date) -> Sample {
        let exercise = exercise(1, name: "Barbell Back Squat", muscleGroup: .quads, equipment: .barbell, loadType: .total, step: 2.5)
        var history: [WorkoutRecord] = []
        for week in 0..<52 {
            let isDeload = week % 6 == 5
            let block = week / 3
            let weight = 60 + 2.5 * Double(block)
            let reps = 8 + week % 3
            let date = now.addingTimeInterval(-Double(51 - week) * 7 * day - day - 3_600)
            var sets: [SetSpec] = [SetSpec((weight * 0.5 / 2.5).rounded() * 2.5, 10, type: .warmup)]
            if isDeload {
                let light = (weight * 0.8 / 2.5).rounded() * 2.5
                sets += [SetSpec(light, 8, rir: 4), SetSpec(light, 8, rir: 4)]
            } else {
                sets += [SetSpec(weight, reps, rir: 2), SetSpec(weight, reps, rir: 2), SetSpec(weight, reps - 1, rir: 1)]
                if week % 8 == 7 {
                    sets.append(SetSpec(weight - 10, 12, type: .drop))
                }
            }
            history.append(workout(
                1_000 + week,
                date: date,
                name: week % 2 == 0 ? "Lower A" : "Lower B",
                colorHex: week % 2 == 0 ? SeedData.PlateColorHex.yellow : SeedData.PlateColorHex.green,
                isDeload: isDeload,
                exercise: exercise,
                sets: sets
            ))
        }
        return Sample(id: "year", title: "A year with lighter weeks", exercise: exercise, history: history)
    }

    /// An assistance exercise: the logged weight is the help of the machine and goes down.
    static func assistance(now: Date) -> Sample {
        let exercise = exercise(2, name: "Assisted Pull-up", muscleGroup: .back, equipment: .machine, loadType: .assistance, step: 5)
        var history: [WorkoutRecord] = []
        for index in 0..<14 {
            let assistance = 40 - 2.5 * Double(index / 2)
            let reps = 6 + (index % 2) * 2
            let date = now.addingTimeInterval(-Double(13 - index) * 9 * day - 2 * day)
            history.append(workout(
                2_000 + index,
                date: date,
                name: "Upper B",
                colorHex: SeedData.PlateColorHex.blue,
                exercise: exercise,
                sets: [SetSpec(assistance, reps, rir: 2), SetSpec(assistance, reps, rir: 1), SetSpec(assistance + 5, reps, rir: 1)]
            ))
        }
        return Sample(id: "assistance", title: "Assistance: less is better", exercise: exercise, history: history)
    }

    /// Sessions with missing values: no weight in the fourth, nothing but a tick in the seventh, and
    /// 20 reps (no estimated 1RM) in the ninth.
    static func gaps(now: Date) -> Sample {
        let exercise = exercise(3, name: "Dumbbell Curl", muscleGroup: .biceps, equipment: .dumbbell, loadType: .perHand, step: 1)
        var history: [WorkoutRecord] = []
        for index in 0..<10 {
            let weight = 10 + Double(index / 2)
            let date = now.addingTimeInterval(-Double(9 - index) * 7 * day - day)
            let sets: [SetSpec]
            switch index {
            case 3: sets = [SetSpec(nil, 10), SetSpec(nil, 9)]
            case 6: sets = [SetSpec(nil, nil), SetSpec(nil, nil)]
            case 8: sets = [SetSpec(weight - 4, 20, rir: 1), SetSpec(weight - 4, 20)]
            default: sets = [SetSpec(weight, 10 + index % 2, rir: 2), SetSpec(weight, 10, rir: nil)]
            }
            history.append(workout(
                3_000 + index,
                date: date,
                name: "Upper A",
                colorHex: SeedData.PlateColorHex.red,
                exercise: exercise,
                sets: sets
            ))
        }
        return Sample(id: "gaps", title: "Missing values", exercise: exercise, history: history)
    }

    /// Very large numbers and a very long name in two scripts.
    static func heavy(now: Date) -> Sample {
        let exercise = exercise(
            4,
            name: "Leg Press 45° with a wide and high foot position לחיצת רגליים בזווית עם עמידה רחבה וגבוהה",
            muscleGroup: .quads,
            equipment: .machine,
            loadType: .platesOnly,
            step: 10
        )
        var history: [WorkoutRecord] = []
        for index in 0..<16 {
            let weight = 380 + 5 * Double(index)
            let date = now.addingTimeInterval(-Double(15 - index) * 14 * day - 3 * day)
            history.append(workout(
                4_000 + index,
                date: date,
                name: "Lower day with a very long workout name",
                colorHex: SeedData.PlateColorHex.green,
                exercise: exercise,
                sets: [
                    SetSpec(weight, 12, rir: 3), SetSpec(weight, 12, rir: 2), SetSpec(weight, 11, rir: 1),
                    SetSpec(weight, 10, rir: 0, type: .failure),
                ]
            ))
        }
        return Sample(id: "heavy", title: "Large numbers, long names", exercise: exercise, history: history)
    }

    /// One session only: a point, no line, no trend.
    static func single(now: Date) -> Sample {
        let exercise = exercise(5, name: "Cable Fly", muscleGroup: .chest, equipment: .cable, loadType: .perHand, step: 2.5)
        let history = [workout(
            5_000,
            date: now.addingTimeInterval(-2 * day),
            name: "Upper A",
            colorHex: SeedData.PlateColorHex.red,
            exercise: exercise,
            sets: [SetSpec(12.5, 12, rir: 2), SetSpec(12.5, 11, rir: 1)]
        )]
        return Sample(id: "single", title: "One session", exercise: exercise, history: history)
    }

    // MARK: Building blocks

    /// One day in seconds.
    static let day: Double = 86_400

    /// A fixed UUID that ends in `number`.
    static func id(_ number: Int) -> UUID {
        let digits = String(number)
        let padded = String(repeating: "0", count: Swift.max(0, 12 - digits.count)) + digits
        return UUID(uuidString: "5A3B1E00-0000-4000-8000-\(padded)") ?? UUID()
    }

    /// An exercise with fixed properties.
    static func exercise(
        _ number: Int,
        name: String,
        muscleGroup: MuscleGroup,
        equipment: Equipment,
        loadType: LoadType,
        step: Double
    ) -> ExerciseRecord {
        ExerciseRecord(
            id: id(number),
            name: name,
            muscleGroup: muscleGroup,
            equipment: equipment,
            loadType: loadType,
            repMin: 8,
            repMax: 12,
            stepKg: step,
            restSeconds: 120,
            updatedAt: Date(timeIntervalSince1970: 0)
        )
    }

    /// A finished workout with one exercise whose sets are all done.
    /// - Parameters:
    ///   - number: Makes the UUIDs of the workout, its exercise entry and its sets; use steps of 1.
    ///   - date: When the workout started.
    static func workout(
        _ number: Int,
        date: Date,
        name: String = "Upper A",
        colorHex: String = SeedData.PlateColorHex.red,
        isDeload: Bool = false,
        exercise: ExerciseRecord,
        sets: [SetSpec]
    ) -> WorkoutRecord {
        let records = sets.enumerated().map { index, spec in
            SetRecord(
                id: id(number * 100 + index + 1),
                order: index,
                type: spec.type,
                weightKg: spec.weightKg,
                reps: spec.reps,
                rir: spec.rir,
                completedAt: date.addingTimeInterval(Double(index + 1) * 180),
                updatedAt: date
            )
        }
        let entry = WorkoutExerciseRecord(
            id: id(number * 100),
            exerciseID: exercise.id,
            order: 0,
            plannedSets: sets.count { $0.type == .working },
            repMin: exercise.repMin,
            repMax: exercise.repMax,
            restSeconds: exercise.restSeconds,
            stepKg: exercise.stepKg,
            isFromPlan: true,
            sets: records,
            updatedAt: date
        )
        return WorkoutRecord(
            id: id(number * 100 + 99),
            name: name,
            colorHex: colorHex,
            startedAt: date,
            endedAt: date.addingTimeInterval(3_600),
            status: .done,
            isDeload: isDeload,
            exercises: [entry],
            updatedAt: date
        )
    }
}
