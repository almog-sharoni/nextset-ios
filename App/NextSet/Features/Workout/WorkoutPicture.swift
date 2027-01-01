import Foundation
import LiftCore
import LiftData

/// What stands on the page of the workout at one moment, as values.
///
/// The page is not drawn from the model directly: when a set is saved the model is one step further at once, but the page
/// may only change when the colour covers it. The screen keeps the picture that is seen and takes the new one at that
/// moment.
struct WorkoutPicture: Equatable {
    enum Scene: Equatable {
        /// The set is being done.
        case lifting
        /// A set is saved, its rest runs.
        case resting
        /// The last set is done: the colour stays.
        case full
    }

    /// An exercise of the workout.
    struct Exercise: Equatable {
        var entryID: UUID
        var exerciseID: UUID
        var name: String
    }

    struct Weight: Equatable {
        /// "42.5"; `nil`: not known yet.
        var number: String?
        /// "kg".
        var unit: String
        /// "in each hand", "of help"; `nil` for the whole weight.
        var detail: String?
        /// "42.5 kilograms in each hand".
        var spoken: String
    }

    /// One set at the end of the line with the weight.
    struct Mark: Equatable, Identifiable {
        var id: UUID
        var isWarmup: Bool
        /// The repetitions of a set that is done; `nil`: still to do.
        var reps: Int?
    }

    var scene = Scene.lifting
    /// The exercise whose name stands at the top: in the rest the one the printed set belongs to.
    var exercise: Exercise?
    /// The kind of the set that is shown.
    var kind = SetType.working
    /// The set that is printed on the page.
    var printedID: UUID?
    /// The exercise that comes after the rest, when it is another one.
    var next: Exercise?
    /// The set on the block, and the weight and the marks above it: the one that comes next.
    var setID: UUID?
    var weight: Weight?
    var marks: [Mark] = []

    /// Whose weight and marks these are.
    var lineExercise: Exercise? { next ?? exercise }

    @MainActor
    init(_ model: WorkoutModel) {
        switch model.printPhase {
        case .lifting: scene = .lifting
        case .resting(let set, _):
            scene = .resting
            printedID = set.id
        case .full(let set):
            scene = .full
            printedID = set.id
        }
        let current = model.currentEntry, printed = printedID.flatMap(model.location(ofSet:))
        exercise = (printed?.entry ?? current).map { Self.exercise($0, model) }
        kind = (printed?.set ?? model.currentSet)?.type ?? .working
        if scene == .resting, let current, current.id != exercise?.entryID { next = Self.exercise(current, model) }
        guard let current else { return }
        setID = model.currentSet?.id
        let exercise = model.exercise(current)
        if let set = model.shownSet, exercise?.equipment != .bodyweight || (set.weightKg ?? 0) != 0 {
            weight = Self.weight(set.weightKg, exercise: exercise, unit: model.unit)
        }
        marks = current.orderedSets.map { Mark(id: $0.id, isWarmup: $0.type == .warmup, reps: $0.isDone ? $0.reps ?? 0 : nil) }
    }

    @MainActor
    private static func exercise(_ entry: WorkoutExerciseRecord, _ model: WorkoutModel) -> Exercise {
        Exercise(entryID: entry.id, exerciseID: entry.exerciseID, name: model.exercise(entry)?.name ?? WorkoutWords.missingExercise)
    }

    static func weight(_ kilograms: Double?, exercise: ExerciseRecord?, unit: WeightUnit, language: DisplayLanguage = .app) -> Weight {
        let name = unit.shortName(in: language)
        // "kg in each hand" without its "kg": the unit stands large, the rest small beside it.
        let line = WorkoutWords.unitLine(unit, load: exercise?.loadType ?? .total, language: language)
        // In Hebrew a comma and marks for the direction stand between the two.
        let rest = line.replacing(name, with: "").drop { !$0.isLetter && !$0.isNumber }
        let detail = String(rest).trimmingCharacters(in: .whitespaces.union(.punctuationCharacters))
        return Weight(
            number: kilograms.map { Formatting.weight(kilograms: $0, in: unit) }, unit: name, detail: detail.isEmpty ? nil : detail,
            spoken: WorkoutWords.spokenWeight(kilograms, exercise: exercise, unit: unit, language: language)
        )
    }
}

/// Where the marks of the sets stand: at the end of the line with the weight, in one row, from five sets on in two.
struct MarksLayout: Equatable {
    struct Place: Equatable, Identifiable {
        var id: UUID
        /// The middle.
        var x: Double
        var y: Double
        var width: Double
        /// The repetitions, when they are shown instead of the mark.
        var reps: Int?
        var isDone: Bool
    }

    static let digits = 22.0
    static let height = 5.0
    static let gap = 13.0

    let places: [Place]
    /// From the first to the last, without the room around them.
    let minX: Double
    let maxX: Double

    /// - Parameters:
    ///   - y: The middle of a single row, from the upper edge of the glass.
    ///   - plain: A set that is done but shown as a mark: its number is printed large on the page, or still on its way here.
    ///   - unitWidth: The width of a number at size 1.
    init(_ marks: [WorkoutPicture.Mark], width: Double, y: Double, isRightToLeft: Bool, plain: UUID?, unitWidth: (Int) -> Double) {
        let isSplit = marks.count > 4, half = marks.count / 2
        let rows = isSplit ? [Array(marks[..<half]), Array(marks[half...])] : [marks]
        var places: [Place] = []
        for (index, row) in rows.enumerated() {
            let middle = isSplit ? y + (index == 0 ? -13 : 13) : y
            let items = row.map { mark in
                let reps = mark.id == plain ? nil : mark.reps
                return Place(
                    id: mark.id, x: 0, y: middle, width: reps.map { unitWidth($0) * Self.digits } ?? (mark.isWarmup ? 9 : 17), reps: reps,
                    isDone: mark.reps != nil
                )
            }
            let total = items.reduce(-Self.gap) { $0 + $1.width + Self.gap }
            // The first set is the first one read: on the left in English, on the right in Hebrew.
            var way = 0.0
            for var item in items {
                let start = isRightToLeft ? WorkoutPlaces.margin + total - way - item.width : width - WorkoutPlaces.margin - total + way
                item.x = start + item.width / 2
                places.append(item)
                way += item.width + Self.gap
            }
        }
        self.places = places
        minX = places.map { $0.x - $0.width / 2 }.min() ?? 0
        maxX = places.map { $0.x + $0.width / 2 }.max() ?? 0
    }

    func place(of id: UUID?) -> NumberPlace? {
        places.first { $0.id == id }.map { NumberPlace(x: $0.x, y: $0.y, size: Self.digits) }
    }
}
