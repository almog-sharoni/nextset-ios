import Foundation
import LiftCore
import LiftData

/// What the exercise editor holds while the user types: the fields of an exercise as text and numbers,
/// with the checks that decide what can be stored.
///
/// A draft is made from an exercise (``init(_:unit:)``) or for a new one (``init(unit:name:muscleGroup:)``).
/// ``problems(duplicate:unit:)`` says what is wrong with it; ``save(to:in:unit:now:)`` stores every
/// field that is right, and ``create(in:unit:now:)`` adds a new exercise once nothing is wrong.
struct ExerciseDraft: Equatable, Sendable {
    /// Something that keeps a field from being stored.
    enum Problem: Hashable, Sendable {
        /// The name is blank.
        case nameMissing
        /// No muscle is chosen yet (a new own exercise only).
        case muscleMissing
        /// An exercise with the same name, equipment and machine setting exists.
        case duplicate(isArchived: Bool)
        /// The lowest reps are above the highest.
        case repRange
        /// The weight step is not a number above zero.
        case step
        /// The video link is not a web link.
        case videoLink

        /// `true` for the problems that keep name, equipment and machine setting from being stored.
        var isAboutIdentity: Bool {
            switch self {
            case .nameMissing, .muscleMissing, .duplicate: true
            case .repRange, .step, .videoLink: false
            }
        }
    }

    /// The limits of the steppers.
    enum Limits {
        static let reps = 1...100
        static let restSeconds = 0...900
    }

    var name: String
    var muscleGroup: MuscleGroup {
        didSet { isMuscleChosen = true }
    }
    var equipment: Equipment {
        didSet { isEquipmentChosen = true }
    }
    /// `false` while the form of a new own exercise still asks for the muscle.
    private(set) var isMuscleChosen = true
    /// `false` while nothing was said about the equipment; the exercise is then stored with ``Equipment/other``.
    private(set) var isEquipmentChosen = true
    var loadType: LoadType
    var repMin: Int
    var repMax: Int
    /// The weight step as typed, in the unit the user works in.
    var stepText: String
    var restSeconds: Int
    var isFloorExercise: Bool
    var machineSetting: String
    var formNotes: String
    var videoLink: String
    /// The figure picked for an own exercise (`ExerciseRecord.movementID`); `nil` for only the muscle.
    var movementID: String?

    /// The stored step that ``stepText`` stands for as long as the text is the one it was made with.
    /// Keeps a step from drifting when it is shown in lb and never touched.
    private var storedStepKg: Double
    private var storedStepText: String

    // MARK: Making a draft

    /// A draft for a new exercise, with the values most exercises of the spec have: 10–12 reps,
    /// two minutes of rest, a step of 2.5 kg (5 lb for a user who works in lb), total weight.
    /// - Parameters:
    ///   - unit: The unit the user works in.
    ///   - name: A name to start with, such as the text that was searched for.
    ///   - muscleGroup: The muscle group to start with; chest when `nil`.
    init(unit: WeightUnit, name: String = "", muscleGroup: MuscleGroup? = nil) {
        let stepKg = unit == .lb ? Units.kilograms(fromDisplayValue: 5, in: .lb) : 2.5
        self.name = name
        self.muscleGroup = muscleGroup ?? .chest
        self.equipment = .machine
        self.loadType = .total
        self.repMin = 10
        self.repMax = 12
        self.restSeconds = 120
        self.isFloorExercise = false
        self.machineSetting = ""
        self.formNotes = ""
        self.videoLink = ""
        self.movementID = nil
        let text = Self.stepText(kilograms: stepKg, unit: unit)
        self.storedStepKg = stepKg
        self.storedStepText = text
        self.stepText = text
    }

    /// A draft that shows an exercise of the library.
    init(_ exercise: ExerciseRecord, unit: WeightUnit) {
        self.name = exercise.name
        self.muscleGroup = exercise.muscleGroup
        self.equipment = exercise.equipment
        self.loadType = exercise.loadType
        self.repMin = exercise.repMin
        self.repMax = exercise.repMax
        self.restSeconds = exercise.restSeconds
        self.isFloorExercise = exercise.isFloorExercise
        self.machineSetting = exercise.machineSetting ?? ""
        self.formNotes = exercise.formNotes ?? ""
        self.videoLink = exercise.videoURL ?? ""
        self.movementID = exercise.movementID
        let text = Self.stepText(kilograms: exercise.stepKg, unit: unit)
        self.storedStepKg = exercise.stepKg
        self.storedStepText = text
        self.stepText = text
    }

    /// The draft of the form "Your own exercise": nothing is guessed. The muscle has to be chosen (a filter chip
    /// that stands for one muscle counts), the equipment may stay unsaid.
    static func own(unit: WeightUnit, name: String = "", muscleGroup: MuscleGroup? = nil) -> ExerciseDraft {
        var draft = ExerciseDraft(unit: unit, name: name, muscleGroup: muscleGroup)
        draft.equipment = .other
        draft.isEquipmentChosen = false
        draft.isMuscleChosen = muscleGroup != nil
        return draft
    }

    // MARK: Weight step

    /// A weight step as the number to type, in `unit`: `"2.5"`, `"5.51"`. Two decimals, not rounded to
    /// what a gym has, because a step is a setting, not a load.
    static func stepText(kilograms: Double, unit: WeightUnit) -> String {
        Formatting.number(Units.convert(kilograms, from: .kg, to: unit), maxDecimals: 2)
    }

    /// The weight step in kg; `nil` when the text is not a number above zero.
    func stepKg(unit: WeightUnit) -> Double? {
        if stepText == storedStepText, storedStepKg.isFinite, storedStepKg > 0 {
            return storedStepKg
        }
        guard let kilograms = NumberInput.kilograms(stepText, unit: unit), kilograms.isFinite, kilograms > 0 else {
            return nil
        }
        return kilograms
    }

    // MARK: Video link

    /// The web link a typed text stands for: the text itself when it is an http or https link, with
    /// `https://` put in front when the scheme is left out. `nil` when it is no web link.
    static func webLink(from text: String) -> URL? {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, !trimmed.contains(where: \.isWhitespace) else { return nil }
        let full = trimmed.contains("://") ? trimmed : "https://" + trimmed
        guard let url = URL(string: full),
              let scheme = url.scheme?.lowercased(), scheme == "https" || scheme == "http",
              let host = url.host, host.contains("."), !host.hasPrefix("."), !host.hasSuffix(".")
        else { return nil }
        return url
    }

    /// The link to open; `nil` when the field is blank or no web link.
    var videoURL: URL? { Self.webLink(from: videoLink) }

    // MARK: Checks

    /// What is wrong with the draft, in the order of the form.
    /// - Parameters:
    ///   - duplicate: The exercise that has the same name, equipment and machine setting, as
    ///     `ExerciseStore.duplicate(ofName:equipment:machineSetting:excluding:)` found it.
    ///   - unit: The unit the weight step is typed in.
    func problems(duplicate: ExerciseRecord?, unit: WeightUnit) -> [Problem] {
        var result: [Problem] = []
        if name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            result.append(.nameMissing)
        } else if let duplicate {
            result.append(.duplicate(isArchived: duplicate.isArchived))
        }
        if !isMuscleChosen {
            result.append(.muscleMissing)
        }
        if repMin > repMax {
            result.append(.repRange)
        }
        if stepKg(unit: unit) == nil {
            result.append(.step)
        }
        if !videoLink.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty, videoURL == nil {
            result.append(.videoLink)
        }
        return result
    }

    /// The draft's problems, with the library asked for a duplicate.
    /// - Parameter exerciseID: The exercise being edited, which may keep its own name; `nil` for a new one.
    @MainActor
    func problems(in store: ExerciseStore, excluding exerciseID: UUID?, unit: WeightUnit) throws(StoreError) -> [Problem] {
        // With nothing said about the equipment, the name counts against every kind of it.
        var duplicate: ExerciseRecord?
        for kind in isEquipmentChosen ? [equipment] : Equipment.allCases where duplicate == nil {
            duplicate = try store.duplicate(
                ofName: name,
                equipment: kind,
                machineSetting: machineSetting,
                excluding: exerciseID
            )
        }
        return problems(duplicate: duplicate, unit: unit)
    }

    // MARK: Storing

    /// Writes the fields that have no problem into an exercise. A field with a problem keeps the value
    /// the exercise has; name, equipment and machine setting are written together or not at all,
    /// because together they tell two exercises apart.
    func apply(to exercise: inout ExerciseRecord, skipping problems: [Problem], unit: WeightUnit) {
        if !problems.contains(where: \.isAboutIdentity) {
            exercise.name = name
            exercise.equipment = equipment
            exercise.machineSetting = machineSetting
        }
        exercise.muscleGroup = muscleGroup
        exercise.loadType = loadType
        if !problems.contains(.repRange) {
            exercise.repMin = repMin
            exercise.repMax = repMax
        }
        if !problems.contains(.step), let kilograms = stepKg(unit: unit) {
            exercise.stepKg = kilograms
        }
        exercise.restSeconds = restSeconds
        exercise.isFloorExercise = isFloorExercise
        exercise.formNotes = formNotes
        exercise.movementID = movementID
        if !problems.contains(.videoLink) {
            exercise.videoURL = videoURL?.absoluteString
        }
    }

    /// Stores every field without a problem in an exercise of the library.
    /// - Returns: The exercise as stored, and the problems of the fields that were left as they were.
    @MainActor
    @discardableResult
    func save(
        to exerciseID: UUID,
        in store: ExerciseStore,
        unit: WeightUnit,
        now: Date
    ) throws(StoreError) -> (exercise: ExerciseRecord, problems: [Problem]) {
        let found = try problems(in: store, excluding: exerciseID, unit: unit)
        let stored = try store.update(exerciseID, now: now) { exercise in
            apply(to: &exercise, skipping: found, unit: unit)
        }
        return (stored, found)
    }

    /// Adds the draft to the library as a custom exercise.
    /// - Returns: The new exercise; `nil` when the draft has problems (nothing is stored then).
    @MainActor
    func create(in store: ExerciseStore, unit: WeightUnit, now: Date) throws(StoreError) -> ExerciseRecord? {
        guard try problems(in: store, excluding: nil, unit: unit).isEmpty, let kilograms = stepKg(unit: unit) else {
            return nil
        }
        return try store.create(
            name: name,
            muscleGroup: muscleGroup,
            equipment: equipment,
            loadType: loadType,
            repMin: repMin,
            repMax: repMax,
            stepKg: kilograms,
            restSeconds: restSeconds,
            isFloorExercise: isFloorExercise,
            machineSetting: machineSetting,
            formNotes: formNotes,
            videoURL: videoURL?.absoluteString,
            movementID: movementID,
            now: now
        )
    }
}
