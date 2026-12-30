import Foundation

// Canonical value types of NextSet (ARCHITECTURE 3.1).
//
// These records are the input of all LiftCore logic, the content of the JSON backup and the payload
// of the phone <-> watch transfer. Rules that hold for every record:
//
// - `id` is a stable UUID and `updatedAt` the time of the last change, so import and sync never
//   create duplicates. `updatedAt` has no default in the initializers: callers pass it (`now`), which
//   keeps all logic deterministic.
// - Weights are kg, lengths are cm. Conversion happens only for display.
// - Unknown numeric values are `nil`, never `0`.
// - Decoding tolerates missing keys, so that backups written by older versions restore. Keys that
//   identify a record or that have no neutral value are required (listed on each type); every other
//   missing key takes the default documented on its property. Unknown keys are ignored and unknown
//   enum raw values fall back (see `LenientStringEnum`).
// - `nil` optionals are left out of the encoded JSON.

// MARK: - LiftRecord

/// What every LiftCore record has in common: a stable identity and the time of its last change.
///
/// Generic code (backup merge, sync, undo) can work on any record through this protocol.
public protocol LiftRecord: Codable, Hashable, Sendable, Identifiable where ID == UUID {
    /// Stable identity. It never changes once the record exists, so import and sync can match on it.
    var id: UUID { get set }
    /// When the record was last changed. The newer of two versions of the same record wins a merge.
    var updatedAt: Date { get set }
}

// MARK: - ExerciseRecord

/// An exercise of the library: what it trains, how its weight is read and its default targets.
///
/// Required keys when decoding: `id`, `updatedAt`, `name`, `repMin`, `repMax`, `stepKg`, `restSeconds`.
public struct ExerciseRecord: LiftRecord {
    /// Stable identity of the record.
    public var id: UUID
    /// The name shown in the app. Exercise names are data: they stay as entered in every language.
    public var name: String
    /// The main muscle group trained. Missing key: ``MuscleGroup/other``.
    public var muscleGroup: MuscleGroup
    /// The equipment used. Missing key: ``Equipment/other``.
    public var equipment: Equipment
    /// How the logged weight is read. Missing key: ``LoadType/total``.
    public var loadType: LoadType
    /// Bottom of the default rep range.
    public var repMin: Int
    /// Top of the default rep range.
    public var repMax: Int
    /// The weight step in kg used for progression and for the steppers.
    public var stepKg: Double
    /// The default rest time after a set, in seconds.
    public var restSeconds: Int
    /// `true` when the exercise is done lying on the floor; such exercises are not offered while
    /// "not feeling well" is on. Missing key: `false`.
    public var isFloorExercise: Bool
    /// `true` when the exercise is hidden from the library but kept because it has history.
    /// Missing key: `false`.
    public var isArchived: Bool
    /// `true` when the user created the exercise (not part of the seeded library). Missing key: `false`.
    public var isCustom: Bool
    /// `true` when the exercise must never be offered as a swap suggestion. Missing key: what
    /// ``SeedData/isNeverSuggested(name:)`` says about the name, so that a deadlift from a file that
    /// does not know the flag keeps the rule. See ``isNeverSuggested`` for what suggestions read.
    public var neverSuggest: Bool
    /// The remembered machine name or seat setting, if any.
    public var machineSetting: String?
    /// Short form notes (Release 3), if any.
    public var formNotes: String?
    /// A link to a form video (Release 3), if any. Stored as entered.
    public var videoURL: String?
    /// The figure the user picked for an own exercise: the id of a movement of MotionKit, if any. Any text is kept:
    /// an id this version does not know shows the muscle badge. Seeded exercises need none (their figure follows
    /// from ``id``).
    public var movementID: String?
    /// When the record was last changed.
    public var updatedAt: Date

    /// Creates an exercise.
    /// - Parameters:
    ///   - id: Stable identity; a new UUID by default.
    ///   - name: Name shown in the app.
    ///   - muscleGroup: Main muscle group trained.
    ///   - equipment: Equipment used.
    ///   - loadType: How the logged weight is read.
    ///   - repMin: Bottom of the default rep range.
    ///   - repMax: Top of the default rep range.
    ///   - stepKg: Weight step in kg.
    ///   - restSeconds: Default rest time in seconds.
    ///   - isFloorExercise: Done lying on the floor.
    ///   - isArchived: Hidden from the library but kept for its history.
    ///   - isCustom: Created by the user.
    ///   - neverSuggest: Never offered as a swap suggestion.
    ///   - machineSetting: Remembered machine name or seat setting.
    ///   - formNotes: Short form notes.
    ///   - videoURL: Link to a form video.
    ///   - movementID: Id of the picked figure.
    ///   - updatedAt: Time of this change (pass `now`).
    public init(
        id: UUID = UUID(),
        name: String,
        muscleGroup: MuscleGroup,
        equipment: Equipment,
        loadType: LoadType,
        repMin: Int,
        repMax: Int,
        stepKg: Double,
        restSeconds: Int,
        isFloorExercise: Bool = false,
        isArchived: Bool = false,
        isCustom: Bool = false,
        neverSuggest: Bool = false,
        machineSetting: String? = nil,
        formNotes: String? = nil,
        videoURL: String? = nil,
        movementID: String? = nil,
        updatedAt: Date
    ) {
        self.id = id
        self.name = name
        self.muscleGroup = muscleGroup
        self.equipment = equipment
        self.loadType = loadType
        self.repMin = repMin
        self.repMax = repMax
        self.stepKg = stepKg
        self.restSeconds = restSeconds
        self.isFloorExercise = isFloorExercise
        self.isArchived = isArchived
        self.isCustom = isCustom
        self.neverSuggest = neverSuggest
        self.machineSetting = machineSetting
        self.formNotes = formNotes
        self.videoURL = videoURL
        self.movementID = movementID
        self.updatedAt = updatedAt
    }

    /// Whether the exercise is kept out of every suggestion: its ``neverSuggest`` flag is on, **or**
    /// its name falls under the spec's rule "Never suggest deadlifts or the hip abduction and
    /// adduction machines" (``SeedData/isNeverSuggested(name:)``). The name rule cannot be switched
    /// off; the flag adds exercises to it.
    public var isNeverSuggested: Bool {
        neverSuggest || SeedData.isNeverSuggested(name: name)
    }

    private enum CodingKeys: String, CodingKey {
        case id, name, muscleGroup, equipment, loadType, repMin, repMax, stepKg, restSeconds
        case isFloorExercise, isArchived, isCustom, neverSuggest, machineSetting, formNotes, videoURL
        case movementID, updatedAt
    }

    /// Decodes an exercise, tolerating missing keys (see the type documentation).
    public init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.require(.id)
        name = try container.require(.name)
        muscleGroup = try container.decode(.muscleGroup, or: MuscleGroup.unknownFallback)
        equipment = try container.decode(.equipment, or: Equipment.unknownFallback)
        loadType = try container.decode(.loadType, or: LoadType.unknownFallback)
        repMin = try container.require(.repMin)
        repMax = try container.require(.repMax)
        stepKg = try container.require(.stepKg)
        restSeconds = try container.require(.restSeconds)
        isFloorExercise = try container.decode(.isFloorExercise, or: false)
        isArchived = try container.decode(.isArchived, or: false)
        isCustom = try container.decode(.isCustom, or: false)
        // A file that does not say (a converter, a hand-written or older backup) keeps the rule.
        neverSuggest = try container.decode(.neverSuggest, or: SeedData.isNeverSuggested(name: name))
        machineSetting = try container.optional(.machineSetting)
        formNotes = try container.optional(.formNotes)
        videoURL = try container.optional(.videoURL)
        movementID = try container.optional(.movementID)
        updatedAt = try container.require(.updatedAt)
    }
}

// MARK: - PlanRecord

/// A training plan: an ordered list of workout days. Several plans can be saved (Release 3); one is
/// active.
///
/// Required keys when decoding: `id`, `updatedAt`, `name`.
public struct PlanRecord: LiftRecord {
    /// Stable identity of the record.
    public var id: UUID
    /// The plan's name.
    public var name: String
    /// `true` for the plan the Today screen follows. Missing key: `false`.
    public var isActive: Bool
    /// Position of the plan in the list of saved plans. Missing key: `0`.
    public var sortOrder: Int
    /// The workout days of the plan. Missing key: empty.
    public var days: [PlanDayRecord]
    /// Start of the training block (Release 3), if the plan uses blocks.
    public var blockStartDate: Date?
    /// Length of a training block in weeks (Release 3), if the plan uses blocks.
    public var blockLengthWeeks: Int?
    /// Every how many weeks a planned lighter week falls (Release 3), if any.
    public var deloadEveryWeeks: Int?
    /// When the record was last changed.
    public var updatedAt: Date

    /// Creates a plan.
    /// - Parameters:
    ///   - id: Stable identity; a new UUID by default.
    ///   - name: The plan's name.
    ///   - isActive: Whether the Today screen follows this plan.
    ///   - sortOrder: Position among the saved plans.
    ///   - days: The workout days.
    ///   - blockStartDate: Start of the training block.
    ///   - blockLengthWeeks: Length of a training block in weeks.
    ///   - deloadEveryWeeks: Every how many weeks a lighter week is planned.
    ///   - updatedAt: Time of this change (pass `now`).
    public init(
        id: UUID = UUID(),
        name: String,
        isActive: Bool,
        sortOrder: Int = 0,
        days: [PlanDayRecord] = [],
        blockStartDate: Date? = nil,
        blockLengthWeeks: Int? = nil,
        deloadEveryWeeks: Int? = nil,
        updatedAt: Date
    ) {
        self.id = id
        self.name = name
        self.isActive = isActive
        self.sortOrder = sortOrder
        self.days = days
        self.blockStartDate = blockStartDate
        self.blockLengthWeeks = blockLengthWeeks
        self.deloadEveryWeeks = deloadEveryWeeks
        self.updatedAt = updatedAt
    }

    /// The days sorted by ``PlanDayRecord/sortOrder`` (ties keep their array order).
    public var orderedDays: [PlanDayRecord] { days.stableSorted(by: \.sortOrder) }

    private enum CodingKeys: String, CodingKey {
        case id, name, isActive, sortOrder, days, blockStartDate, blockLengthWeeks, deloadEveryWeeks
        case updatedAt
    }

    /// Decodes a plan, tolerating missing keys (see the type documentation).
    public init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.require(.id)
        name = try container.require(.name)
        isActive = try container.decode(.isActive, or: false)
        sortOrder = try container.decode(.sortOrder, or: 0)
        days = try container.decode(.days, or: [])
        blockStartDate = try container.optional(.blockStartDate)
        blockLengthWeeks = try container.optional(.blockLengthWeeks)
        deloadEveryWeeks = try container.optional(.deloadEveryWeeks)
        updatedAt = try container.require(.updatedAt)
    }
}

// MARK: - PlanDayRecord

/// One workout of a plan ("Upper A"), optionally tied to a weekday.
///
/// Required keys when decoding: `id`, `updatedAt`, `name`.
public struct PlanDayRecord: LiftRecord {
    /// Stable identity of the record.
    public var id: UUID
    /// The workout's name.
    public var name: String
    /// The weekday the workout is planned for, in `Calendar` convention: 1 = Sunday … 7 = Saturday.
    /// `nil` when the workout has no fixed weekday.
    public var weekday: Int?
    /// The workout's colour as a hex string such as `"#C8202F"`. Missing key: `""` (no colour; the
    /// UI falls back to a neutral colour).
    public var colorHex: String
    /// Position of the day within the plan. Missing key: `0`.
    public var sortOrder: Int
    /// The planned exercises. Missing key: empty.
    public var items: [PlanItemRecord]
    /// When the record was last changed.
    public var updatedAt: Date

    /// Creates a plan day.
    /// - Parameters:
    ///   - id: Stable identity; a new UUID by default.
    ///   - name: The workout's name.
    ///   - weekday: 1 = Sunday … 7 = Saturday, or `nil` for no fixed weekday.
    ///   - colorHex: Colour as a hex string such as `"#C8202F"`.
    ///   - sortOrder: Position within the plan.
    ///   - items: The planned exercises.
    ///   - updatedAt: Time of this change (pass `now`).
    public init(
        id: UUID = UUID(),
        name: String,
        weekday: Int? = nil,
        colorHex: String,
        sortOrder: Int,
        items: [PlanItemRecord] = [],
        updatedAt: Date
    ) {
        self.id = id
        self.name = name
        self.weekday = weekday
        self.colorHex = colorHex
        self.sortOrder = sortOrder
        self.items = items
        self.updatedAt = updatedAt
    }

    /// The items sorted by ``PlanItemRecord/order`` (ties keep their array order).
    public var orderedItems: [PlanItemRecord] { items.stableSorted(by: \.order) }

    private enum CodingKeys: String, CodingKey {
        case id, name, weekday, colorHex, sortOrder, items, updatedAt
    }

    /// Decodes a plan day, tolerating missing keys (see the type documentation).
    public init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.require(.id)
        name = try container.require(.name)
        weekday = try container.optional(.weekday)
        colorHex = try container.decode(.colorHex, or: "")
        sortOrder = try container.decode(.sortOrder, or: 0)
        items = try container.decode(.items, or: [])
        updatedAt = try container.require(.updatedAt)
    }
}

// MARK: - PlanItemRecord

/// One exercise of a plan day: how many sets are planned, with optional overrides of the exercise's
/// own defaults.
///
/// Required keys when decoding: `id`, `updatedAt`, `exerciseID`, `plannedSets`.
public struct PlanItemRecord: LiftRecord {
    /// Stable identity of the record.
    public var id: UUID
    /// The ``ExerciseRecord/id`` of the planned exercise.
    public var exerciseID: UUID
    /// Position of the exercise within the day. Missing key: `0`.
    public var order: Int
    /// Number of working sets planned.
    public var plannedSets: Int
    /// Overrides ``ExerciseRecord/repMin`` for this day, if set.
    public var repMinOverride: Int?
    /// Overrides ``ExerciseRecord/repMax`` for this day, if set.
    public var repMaxOverride: Int?
    /// Overrides ``ExerciseRecord/restSeconds`` for this day, if set.
    public var restSecondsOverride: Int?
    /// Overrides ``ExerciseRecord/stepKg`` for this day, if set.
    public var stepKgOverride: Double?
    /// Exercises of one day that share the same number form a superset (Release 2). `nil` when the
    /// exercise is done on its own.
    public var supersetGroup: Int?
    /// When the record was last changed.
    public var updatedAt: Date

    /// Creates a plan item.
    /// - Parameters:
    ///   - id: Stable identity; a new UUID by default.
    ///   - exerciseID: The planned exercise.
    ///   - order: Position within the day.
    ///   - plannedSets: Number of working sets planned.
    ///   - repMinOverride: Override of the exercise's bottom of the rep range.
    ///   - repMaxOverride: Override of the exercise's top of the rep range.
    ///   - restSecondsOverride: Override of the exercise's rest time.
    ///   - stepKgOverride: Override of the exercise's weight step.
    ///   - supersetGroup: Superset number shared with other items of the day.
    ///   - updatedAt: Time of this change (pass `now`).
    public init(
        id: UUID = UUID(),
        exerciseID: UUID,
        order: Int,
        plannedSets: Int,
        repMinOverride: Int? = nil,
        repMaxOverride: Int? = nil,
        restSecondsOverride: Int? = nil,
        stepKgOverride: Double? = nil,
        supersetGroup: Int? = nil,
        updatedAt: Date
    ) {
        self.id = id
        self.exerciseID = exerciseID
        self.order = order
        self.plannedSets = plannedSets
        self.repMinOverride = repMinOverride
        self.repMaxOverride = repMaxOverride
        self.restSecondsOverride = restSecondsOverride
        self.stepKgOverride = stepKgOverride
        self.supersetGroup = supersetGroup
        self.updatedAt = updatedAt
    }

    /// The effective bottom of the rep range: the override, else the exercise's own value.
    public func repMin(for exercise: ExerciseRecord) -> Int { repMinOverride ?? exercise.repMin }

    /// The effective top of the rep range: the override, else the exercise's own value.
    public func repMax(for exercise: ExerciseRecord) -> Int { repMaxOverride ?? exercise.repMax }

    /// The effective rest time in seconds: the override, else the exercise's own value.
    public func restSeconds(for exercise: ExerciseRecord) -> Int {
        restSecondsOverride ?? exercise.restSeconds
    }

    /// The effective weight step in kg: the override, else the exercise's own value.
    public func stepKg(for exercise: ExerciseRecord) -> Double { stepKgOverride ?? exercise.stepKg }

    private enum CodingKeys: String, CodingKey {
        case id, exerciseID, order, plannedSets, repMinOverride, repMaxOverride, restSecondsOverride
        case stepKgOverride, supersetGroup, updatedAt
    }

    /// Decodes a plan item, tolerating missing keys (see the type documentation).
    public init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.require(.id)
        exerciseID = try container.require(.exerciseID)
        order = try container.decode(.order, or: 0)
        plannedSets = try container.require(.plannedSets)
        repMinOverride = try container.optional(.repMinOverride)
        repMaxOverride = try container.optional(.repMaxOverride)
        restSecondsOverride = try container.optional(.restSecondsOverride)
        stepKgOverride = try container.optional(.stepKgOverride)
        supersetGroup = try container.optional(.supersetGroup)
        updatedAt = try container.require(.updatedAt)
    }
}

// MARK: - WorkoutRecord

/// One training session, open or finished, with its exercises, sets and cardio.
///
/// `name` and `colorHex` are copies taken from the plan day when the workout started, so history
/// survives later plan edits.
///
/// Required keys when decoding: `id`, `updatedAt`, `startedAt`.
public struct WorkoutRecord: LiftRecord {
    /// Stable identity of the record.
    public var id: UUID
    /// The ``PlanDayRecord/id`` the workout was started from, or `nil` for a workout outside the plan.
    public var planDayID: UUID?
    /// The workout's name (copied from the plan day). Missing key: `""`.
    public var name: String
    /// The workout's colour as a hex string (copied from the plan day). Missing key: `""` (no
    /// colour; the UI falls back to a neutral colour).
    public var colorHex: String
    /// When the workout was started. The workout belongs to the local day of this instant.
    public var startedAt: Date
    /// When the workout was finished; `nil` while it is open.
    public var endedAt: Date?
    /// Open or done. Missing key or a status this version does not know: ``WorkoutStatus/done``
    /// when the workout has an end time, else ``WorkoutStatus/open``.
    public var status: WorkoutStatus
    /// Free notes about the workout. Missing key: `""`.
    public var notes: String
    /// `true` when the "not feeling well" switch was on for this workout. Missing key: `false`.
    public var notFeelingWell: Bool
    /// `true` when the workout fell in a planned lighter week (Release 3). Missing key: `false`.
    public var isDeload: Bool
    /// Average heart rate in beats per minute, recorded by the watch (Release 3), if known.
    public var averageHeartRate: Double?
    /// The exercises of the workout. Missing key: empty.
    public var exercises: [WorkoutExerciseRecord]
    /// Cardio done as part of the workout. Missing key: empty.
    public var cardio: [CardioRecord]
    /// When the record was last changed.
    public var updatedAt: Date

    /// Creates a workout.
    /// - Parameters:
    ///   - id: Stable identity; a new UUID by default.
    ///   - planDayID: The plan day it was started from, if any.
    ///   - name: The workout's name.
    ///   - colorHex: Colour as a hex string such as `"#C8202F"`.
    ///   - startedAt: When it was started.
    ///   - endedAt: When it was finished; `nil` while open.
    ///   - status: Open or done.
    ///   - notes: Free notes.
    ///   - notFeelingWell: Whether "not feeling well" was on.
    ///   - isDeload: Whether it fell in a planned lighter week.
    ///   - averageHeartRate: Average heart rate in beats per minute, if known.
    ///   - exercises: The exercises.
    ///   - cardio: Cardio done as part of the workout.
    ///   - updatedAt: Time of this change (pass `now`).
    public init(
        id: UUID = UUID(),
        planDayID: UUID? = nil,
        name: String,
        colorHex: String,
        startedAt: Date,
        endedAt: Date? = nil,
        status: WorkoutStatus = .open,
        notes: String = "",
        notFeelingWell: Bool = false,
        isDeload: Bool = false,
        averageHeartRate: Double? = nil,
        exercises: [WorkoutExerciseRecord] = [],
        cardio: [CardioRecord] = [],
        updatedAt: Date
    ) {
        self.id = id
        self.planDayID = planDayID
        self.name = name
        self.colorHex = colorHex
        self.startedAt = startedAt
        self.endedAt = endedAt
        self.status = status
        self.notes = notes
        self.notFeelingWell = notFeelingWell
        self.isDeload = isDeload
        self.averageHeartRate = averageHeartRate
        self.exercises = exercises
        self.cardio = cardio
        self.updatedAt = updatedAt
    }

    /// `true` while the workout is being logged.
    public var isOpen: Bool { status == .open }

    /// `true` once the workout has been finished.
    public var isDone: Bool { status == .done }

    /// The time from start to end in seconds, or `nil` while the workout has no end time. Never
    /// negative: an end before the start (clock change) gives `0`.
    public var duration: TimeInterval? {
        endedAt.map { max(0, $0.timeIntervalSince(startedAt)) }
    }

    /// The time the workout has run in seconds: up to its end when it has one, otherwise up to
    /// `now`. Never negative.
    /// - Parameter now: The current time.
    public func elapsed(at now: Date) -> TimeInterval {
        max(0, (endedAt ?? now).timeIntervalSince(startedAt))
    }

    /// The exercises sorted by ``WorkoutExerciseRecord/order`` (ties keep their array order).
    public var orderedExercises: [WorkoutExerciseRecord] { exercises.stableSorted(by: \.order) }

    /// Number of sets marked done, of every type, over all exercises.
    public var doneSetCount: Int { exercises.reduce(0) { $0 + $1.doneSets.count } }

    /// Number of sets not marked done, of every type, over all exercises. These are the sets that
    /// are not saved when the workout is finished.
    public var notDoneSetCount: Int { exercises.reduce(0) { $0 + $1.notDoneSets.count } }

    private enum CodingKeys: String, CodingKey {
        case id, planDayID, name, colorHex, startedAt, endedAt, status, notes, notFeelingWell
        case isDeload, averageHeartRate, exercises, cardio, updatedAt
    }

    /// Decodes a workout, tolerating missing keys (see the type documentation).
    public init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.require(.id)
        planDayID = try container.optional(.planDayID)
        name = try container.decode(.name, or: "")
        colorHex = try container.decode(.colorHex, or: "")
        startedAt = try container.require(.startedAt)
        endedAt = try container.optional(.endedAt)
        // A status this version does not know (or no status at all) must not turn a finished
        // workout into "the open workout": with an end time it is read as done.
        let rawStatus = try? container.decodeIfPresent(String.self, forKey: .status)
        if let known = rawStatus.flatMap(WorkoutStatus.init(rawValue:)) {
            status = known
        } else {
            status = endedAt != nil ? .done : WorkoutStatus.unknownFallback
        }
        notes = try container.decode(.notes, or: "")
        notFeelingWell = try container.decode(.notFeelingWell, or: false)
        isDeload = try container.decode(.isDeload, or: false)
        averageHeartRate = try container.optional(.averageHeartRate)
        exercises = try container.decode(.exercises, or: [])
        cardio = try container.decode(.cardio, or: [])
        updatedAt = try container.require(.updatedAt)
    }
}

// MARK: - WorkoutExerciseRecord

/// One exercise inside a workout, with its sets.
///
/// `plannedSets`, `repMin`, `repMax`, `restSeconds` and `stepKg` are the effective values (plan
/// overrides applied) captured when the workout started, so history survives later edits of the plan
/// or the exercise.
///
/// Required keys when decoding: `id`, `updatedAt`, `exerciseID`, `plannedSets`, `repMin`, `repMax`,
/// `restSeconds`, `stepKg`.
public struct WorkoutExerciseRecord: LiftRecord {
    /// Stable identity of the record.
    public var id: UUID
    /// The ``ExerciseRecord/id`` of the exercise done.
    public var exerciseID: UUID
    /// Position of the exercise within the workout. Missing key: `0`.
    public var order: Int
    /// Free notes about the exercise in this workout. Missing key: `""`.
    public var notes: String
    /// The machine name or seat setting used in this workout, if entered.
    public var machine: String?
    /// Number of working sets planned when the workout started.
    public var plannedSets: Int
    /// Bottom of the rep range in effect when the workout started.
    public var repMin: Int
    /// Top of the rep range in effect when the workout started.
    public var repMax: Int
    /// Rest time in seconds in effect when the workout started.
    public var restSeconds: Int
    /// Weight step in kg in effect when the workout started.
    public var stepKg: Double
    /// Exercises of one workout that share the same number form a superset (Release 2). `nil` when
    /// the exercise is done on its own.
    public var supersetGroup: Int?
    /// `true` when the exercise came from the plan day, `false` when it was added or swapped in
    /// during the workout. Missing key: `true`.
    public var isFromPlan: Bool
    /// The suggestion shown when the workout started, if one was made. A suggestion that cannot be
    /// decoded (malformed, or from an incompatible version) becomes `nil` instead of failing the
    /// whole restore: it is advice, not logged data.
    public var suggestion: Suggestion?
    /// Whether the user took the suggestion. `nil` when there was no suggestion or it is not known.
    public var suggestionAccepted: Bool?
    /// The sets of the exercise. Missing key: empty.
    public var sets: [SetRecord]
    /// When the record was last changed.
    public var updatedAt: Date

    /// Creates a workout exercise.
    /// - Parameters:
    ///   - id: Stable identity; a new UUID by default.
    ///   - exerciseID: The exercise done.
    ///   - order: Position within the workout.
    ///   - notes: Free notes.
    ///   - machine: Machine name or seat setting used.
    ///   - plannedSets: Number of working sets planned.
    ///   - repMin: Bottom of the rep range in effect.
    ///   - repMax: Top of the rep range in effect.
    ///   - restSeconds: Rest time in seconds in effect.
    ///   - stepKg: Weight step in kg in effect.
    ///   - supersetGroup: Superset number shared with other exercises of the workout.
    ///   - isFromPlan: Whether the exercise came from the plan day.
    ///   - suggestion: The suggestion shown when the workout started.
    ///   - suggestionAccepted: Whether the user took the suggestion.
    ///   - sets: The sets.
    ///   - updatedAt: Time of this change (pass `now`).
    public init(
        id: UUID = UUID(),
        exerciseID: UUID,
        order: Int,
        notes: String = "",
        machine: String? = nil,
        plannedSets: Int,
        repMin: Int,
        repMax: Int,
        restSeconds: Int,
        stepKg: Double,
        supersetGroup: Int? = nil,
        isFromPlan: Bool,
        suggestion: Suggestion? = nil,
        suggestionAccepted: Bool? = nil,
        sets: [SetRecord] = [],
        updatedAt: Date
    ) {
        self.id = id
        self.exerciseID = exerciseID
        self.order = order
        self.notes = notes
        self.machine = machine
        self.plannedSets = plannedSets
        self.repMin = repMin
        self.repMax = repMax
        self.restSeconds = restSeconds
        self.stepKg = stepKg
        self.supersetGroup = supersetGroup
        self.isFromPlan = isFromPlan
        self.suggestion = suggestion
        self.suggestionAccepted = suggestionAccepted
        self.sets = sets
        self.updatedAt = updatedAt
    }

    /// The sets sorted by ``SetRecord/order`` (ties keep their array order).
    public var orderedSets: [SetRecord] { sets.stableSorted(by: \.order) }

    /// The sets marked done, of every type, sorted by order.
    public var doneSets: [SetRecord] { orderedSets.filter(\.isDone) }

    /// The sets not marked done, of every type, sorted by order.
    public var notDoneSets: [SetRecord] { orderedSets.filter { !$0.isDone } }

    /// The working sets, done or not, sorted by order.
    public var workingSets: [SetRecord] { orderedSets.filter { $0.type == .working } }

    /// The working sets marked done, sorted by order. Only these count towards progression.
    public var doneWorkingSets: [SetRecord] { workingSets.filter(\.isDone) }

    private enum CodingKeys: String, CodingKey {
        case id, exerciseID, order, notes, machine, plannedSets, repMin, repMax, restSeconds, stepKg
        case supersetGroup, isFromPlan, suggestion, suggestionAccepted, sets, updatedAt
    }

    /// Decodes a workout exercise, tolerating missing keys (see the type documentation).
    public init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.require(.id)
        exerciseID = try container.require(.exerciseID)
        order = try container.decode(.order, or: 0)
        notes = try container.decode(.notes, or: "")
        machine = try container.optional(.machine)
        plannedSets = try container.require(.plannedSets)
        repMin = try container.require(.repMin)
        repMax = try container.require(.repMax)
        restSeconds = try container.require(.restSeconds)
        stepKg = try container.require(.stepKg)
        supersetGroup = try container.optional(.supersetGroup)
        isFromPlan = try container.decode(.isFromPlan, or: true)
        suggestion = try? container.decodeIfPresent(Suggestion.self, forKey: .suggestion)
        suggestionAccepted = try container.optional(.suggestionAccepted)
        sets = try container.decode(.sets, or: [])
        updatedAt = try container.require(.updatedAt)
    }
}

// MARK: - SetRecord

/// One set of a workout exercise. Weight, reps and RIR are each `nil` when not recorded: a blank
/// value is never turned into `0`.
///
/// Required keys when decoding: `id`, `updatedAt`.
public struct SetRecord: LiftRecord {
    /// Stable identity of the record.
    public var id: UUID
    /// Position of the set within the exercise. Missing key: `0`.
    public var order: Int
    /// Warm-up, working, drop or failure. Missing key: ``SetType/working``.
    public var type: SetType
    /// The logged weight in kg, read according to the exercise's ``LoadType``; `nil` when blank.
    public var weightKg: Double?
    /// The logged repetitions; `nil` when blank.
    public var reps: Int?
    /// Reps in reserve, 0…4 in half steps (4 means "4+", 2.5 means "2–3"); `nil` when not recorded.
    public var rir: Double?
    /// When the set was marked done; `nil` while it is not done.
    public var completedAt: Date?
    /// When the record was last changed.
    public var updatedAt: Date

    /// Creates a set.
    /// - Parameters:
    ///   - id: Stable identity; a new UUID by default.
    ///   - order: Position within the exercise.
    ///   - type: Warm-up, working, drop or failure.
    ///   - weightKg: Logged weight in kg; `nil` when blank.
    ///   - reps: Logged repetitions; `nil` when blank.
    ///   - rir: Reps in reserve; `nil` when not recorded.
    ///   - completedAt: When the set was marked done; `nil` while not done.
    ///   - updatedAt: Time of this change (pass `now`).
    public init(
        id: UUID = UUID(),
        order: Int,
        type: SetType = .working,
        weightKg: Double? = nil,
        reps: Int? = nil,
        rir: Double? = nil,
        completedAt: Date? = nil,
        updatedAt: Date
    ) {
        self.id = id
        self.order = order
        self.type = type
        self.weightKg = weightKg
        self.reps = reps
        self.rir = rir
        self.completedAt = completedAt
        self.updatedAt = updatedAt
    }

    /// `true` when the set has been marked done (it has a completion time).
    public var isDone: Bool { completedAt != nil }

    private enum CodingKeys: String, CodingKey {
        case id, order, type, weightKg, reps, rir, completedAt, updatedAt
    }

    /// Decodes a set, tolerating missing keys (see the type documentation).
    public init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.require(.id)
        order = try container.decode(.order, or: 0)
        type = try container.decode(.type, or: SetType.unknownFallback)
        weightKg = try container.optional(.weightKg)
        reps = try container.optional(.reps)
        rir = try container.optional(.rir)
        completedAt = try container.optional(.completedAt)
        updatedAt = try container.require(.updatedAt)
    }
}

// MARK: - CardioRecord

/// One cardio entry, either part of a workout or logged on its own.
///
/// Required keys when decoding: `id`, `updatedAt`, `date`.
public struct CardioRecord: LiftRecord {
    /// Stable identity of the record.
    public var id: UUID
    /// The ``WorkoutRecord/id`` the entry belongs to, or `nil` when it was logged on its own.
    public var workoutID: UUID?
    /// When the cardio was done.
    public var date: Date
    /// A ``CardioType`` raw value, or a custom name entered by the user. Missing key: `"other"`.
    public var type: String
    /// Duration in minutes; `nil` when blank.
    public var minutes: Double?
    /// Speed in km/h; `nil` when blank.
    public var speedKmh: Double?
    /// Incline in percent; `nil` when blank.
    public var inclinePercent: Double?
    /// Free notes. Missing key: `""`.
    public var notes: String
    /// When the record was last changed.
    public var updatedAt: Date

    /// Creates a cardio entry with a free-text type.
    /// - Parameters:
    ///   - id: Stable identity; a new UUID by default.
    ///   - workoutID: The workout it belongs to, if any.
    ///   - date: When it was done.
    ///   - type: A ``CardioType`` raw value or a custom name.
    ///   - minutes: Duration in minutes; `nil` when blank.
    ///   - speedKmh: Speed in km/h; `nil` when blank.
    ///   - inclinePercent: Incline in percent; `nil` when blank.
    ///   - notes: Free notes.
    ///   - updatedAt: Time of this change (pass `now`).
    public init(
        id: UUID = UUID(),
        workoutID: UUID? = nil,
        date: Date,
        type: String,
        minutes: Double? = nil,
        speedKmh: Double? = nil,
        inclinePercent: Double? = nil,
        notes: String = "",
        updatedAt: Date
    ) {
        self.id = id
        self.workoutID = workoutID
        self.date = date
        self.type = type
        self.minutes = minutes
        self.speedKmh = speedKmh
        self.inclinePercent = inclinePercent
        self.notes = notes
        self.updatedAt = updatedAt
    }

    /// Creates a cardio entry with a built-in type; stores the type's raw value in ``type``.
    /// - Parameters:
    ///   - id: Stable identity; a new UUID by default.
    ///   - workoutID: The workout it belongs to, if any.
    ///   - date: When it was done.
    ///   - type: The built-in cardio type.
    ///   - minutes: Duration in minutes; `nil` when blank.
    ///   - speedKmh: Speed in km/h; `nil` when blank.
    ///   - inclinePercent: Incline in percent; `nil` when blank.
    ///   - notes: Free notes.
    ///   - updatedAt: Time of this change (pass `now`).
    public init(
        id: UUID = UUID(),
        workoutID: UUID? = nil,
        date: Date,
        type: CardioType,
        minutes: Double? = nil,
        speedKmh: Double? = nil,
        inclinePercent: Double? = nil,
        notes: String = "",
        updatedAt: Date
    ) {
        self.init(
            id: id,
            workoutID: workoutID,
            date: date,
            type: type.rawValue,
            minutes: minutes,
            speedKmh: speedKmh,
            inclinePercent: inclinePercent,
            notes: notes,
            updatedAt: updatedAt
        )
    }

    /// The built-in type when ``type`` holds a ``CardioType`` raw value, or `nil` for a custom name.
    public var knownType: CardioType? { CardioType(rawValue: type) }

    private enum CodingKeys: String, CodingKey {
        case id, workoutID, date, type, minutes, speedKmh, inclinePercent, notes, updatedAt
    }

    /// Decodes a cardio entry, tolerating missing keys (see the type documentation).
    public init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.require(.id)
        workoutID = try container.optional(.workoutID)
        date = try container.require(.date)
        type = try container.decode(.type, or: CardioType.other.rawValue)
        minutes = try container.optional(.minutes)
        speedKmh = try container.optional(.speedKmh)
        inclinePercent = try container.optional(.inclinePercent)
        notes = try container.decode(.notes, or: "")
        updatedAt = try container.require(.updatedAt)
    }
}

// MARK: - BodyMeasurementRecord

/// One body measurement: a body weight in kg or a waist circumference in cm.
///
/// Required keys when decoding: `id`, `updatedAt`, `date`, `value`.
public struct BodyMeasurementRecord: LiftRecord {
    /// Stable identity of the record.
    public var id: UUID
    /// When the measurement was taken.
    public var date: Date
    /// What was measured. Missing key: ``MeasurementKind/weight``; a kind this version does not
    /// know: ``MeasurementKind/other``.
    public var kind: MeasurementKind
    /// The measured value: kg for ``MeasurementKind/weight``, cm for ``MeasurementKind/waist``; for
    /// ``MeasurementKind/other`` the unit is not known.
    public var value: Double
    /// `true` when the value or its date is an estimate. Missing key: `false`.
    public var isApproximate: Bool
    /// Free note. Missing key: `""`.
    public var note: String
    /// When the record was last changed.
    public var updatedAt: Date

    /// Creates a body measurement.
    /// - Parameters:
    ///   - id: Stable identity; a new UUID by default.
    ///   - date: When it was taken.
    ///   - kind: Weight or waist.
    ///   - value: kg for weight, cm for waist.
    ///   - isApproximate: Whether the value or its date is an estimate.
    ///   - note: Free note.
    ///   - updatedAt: Time of this change (pass `now`).
    public init(
        id: UUID = UUID(),
        date: Date,
        kind: MeasurementKind,
        value: Double,
        isApproximate: Bool = false,
        note: String = "",
        updatedAt: Date
    ) {
        self.id = id
        self.date = date
        self.kind = kind
        self.value = value
        self.isApproximate = isApproximate
        self.note = note
        self.updatedAt = updatedAt
    }

    private enum CodingKeys: String, CodingKey {
        case id, date, kind, value, isApproximate, note, updatedAt
    }

    /// Decodes a body measurement, tolerating missing keys (see the type documentation).
    public init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.require(.id)
        date = try container.require(.date)
        kind = try container.decode(.kind, or: MeasurementKind.weight)
        value = try container.require(.value)
        isApproximate = try container.decode(.isApproximate, or: false)
        note = try container.decode(.note, or: "")
        updatedAt = try container.require(.updatedAt)
    }
}

// MARK: - DailyNutritionRecord

/// What was eaten and walked on one local day (Release 2).
///
/// Required keys when decoding: `id`, `updatedAt`, `dayKey`.
public struct DailyNutritionRecord: LiftRecord {
    /// Stable identity of the record.
    public var id: UUID
    /// The local day as `"yyyy-MM-dd"`.
    public var dayKey: String
    /// Steps walked that day; `nil` when not known.
    public var steps: Int?
    /// The food items logged that day. Missing key: empty.
    public var items: [NutritionItemRecord]
    /// When the record was last changed.
    public var updatedAt: Date

    /// Creates a day of nutrition.
    /// - Parameters:
    ///   - id: Stable identity; a new UUID by default.
    ///   - dayKey: The local day as `"yyyy-MM-dd"`.
    ///   - steps: Steps walked; `nil` when not known.
    ///   - items: The food items logged.
    ///   - updatedAt: Time of this change (pass `now`).
    public init(
        id: UUID = UUID(),
        dayKey: String,
        steps: Int? = nil,
        items: [NutritionItemRecord] = [],
        updatedAt: Date
    ) {
        self.id = id
        self.dayKey = dayKey
        self.steps = steps
        self.items = items
        self.updatedAt = updatedAt
    }

    private enum CodingKeys: String, CodingKey {
        case id, dayKey, steps, items, updatedAt
    }

    /// Decodes a day of nutrition, tolerating missing keys (see the type documentation).
    public init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.require(.id)
        dayKey = try container.require(.dayKey)
        steps = try container.optional(.steps)
        items = try container.decode(.items, or: [])
        updatedAt = try container.require(.updatedAt)
    }
}

// MARK: - NutritionItemRecord

/// One food item logged on a day (Release 2).
///
/// Required keys when decoding: `id`, `updatedAt`, `loggedAt`.
public struct NutritionItemRecord: LiftRecord {
    /// Stable identity of the record.
    public var id: UUID
    /// What was eaten. Missing key: `""` (a quick add without a name).
    public var name: String
    /// Protein in grams; `nil` when not known.
    public var proteinGrams: Double?
    /// Energy in kcal; `nil` when not known.
    public var calories: Double?
    /// When the item was logged.
    public var loggedAt: Date
    /// When the record was last changed.
    public var updatedAt: Date

    /// Creates a food item.
    /// - Parameters:
    ///   - id: Stable identity; a new UUID by default.
    ///   - name: What was eaten.
    ///   - proteinGrams: Protein in grams; `nil` when not known.
    ///   - calories: Energy in kcal; `nil` when not known.
    ///   - loggedAt: When it was logged.
    ///   - updatedAt: Time of this change (pass `now`).
    public init(
        id: UUID = UUID(),
        name: String,
        proteinGrams: Double? = nil,
        calories: Double? = nil,
        loggedAt: Date,
        updatedAt: Date
    ) {
        self.id = id
        self.name = name
        self.proteinGrams = proteinGrams
        self.calories = calories
        self.loggedAt = loggedAt
        self.updatedAt = updatedAt
    }

    private enum CodingKeys: String, CodingKey {
        case id, name, proteinGrams, calories, loggedAt, updatedAt
    }

    /// Decodes a food item, tolerating missing keys (see the type documentation).
    public init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.require(.id)
        name = try container.decode(.name, or: "")
        proteinGrams = try container.optional(.proteinGrams)
        calories = try container.optional(.calories)
        loggedAt = try container.require(.loggedAt)
        updatedAt = try container.require(.updatedAt)
    }
}

// MARK: - SavedFoodRecord

/// A food saved for quick logging (Release 2).
///
/// Required keys when decoding: `id`, `updatedAt`, `name`.
public struct SavedFoodRecord: LiftRecord {
    /// Stable identity of the record.
    public var id: UUID
    /// The food's name.
    public var name: String
    /// Protein in grams per serving; `nil` when not known.
    public var proteinGrams: Double?
    /// Energy in kcal per serving; `nil` when not known.
    public var calories: Double?
    /// When the record was last changed.
    public var updatedAt: Date

    /// Creates a saved food.
    /// - Parameters:
    ///   - id: Stable identity; a new UUID by default.
    ///   - name: The food's name.
    ///   - proteinGrams: Protein in grams per serving; `nil` when not known.
    ///   - calories: Energy in kcal per serving; `nil` when not known.
    ///   - updatedAt: Time of this change (pass `now`).
    public init(
        id: UUID = UUID(),
        name: String,
        proteinGrams: Double? = nil,
        calories: Double? = nil,
        updatedAt: Date
    ) {
        self.id = id
        self.name = name
        self.proteinGrams = proteinGrams
        self.calories = calories
        self.updatedAt = updatedAt
    }

    private enum CodingKeys: String, CodingKey {
        case id, name, proteinGrams, calories, updatedAt
    }

    /// Decodes a saved food, tolerating missing keys (see the type documentation).
    public init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.require(.id)
        name = try container.require(.name)
        proteinGrams = try container.optional(.proteinGrams)
        calories = try container.optional(.calories)
        updatedAt = try container.require(.updatedAt)
    }
}

// MARK: - GoalRecord

/// The lifter's body-weight goal and daily targets. Every value is optional: nothing is assumed.
///
/// Required keys when decoding: `id`, `updatedAt`.
public struct GoalRecord: LiftRecord {
    /// Stable identity of the record.
    public var id: UUID
    /// Body weight in kg at the start; `nil` when not set.
    public var startWeightKg: Double?
    /// When the goal period started; `nil` when not set.
    public var startDate: Date?
    /// Lower end of the target weight range in kg; `nil` when not set.
    public var targetMinKg: Double?
    /// Upper end of the target weight range in kg; `nil` when not set.
    public var targetMaxKg: Double?
    /// The date by which the target range should be reached; `nil` when not set.
    public var targetDate: Date?
    /// Daily protein target in grams; `nil` when not set.
    public var dailyProteinGrams: Double?
    /// Daily energy target in kcal; `nil` when not set.
    public var dailyCalories: Double?
    /// Daily step target; `nil` when not set.
    public var dailySteps: Int?
    /// Weekly cardio target in minutes; `nil` when not set.
    public var weeklyCardioMinutes: Int?
    /// When the record was last changed.
    public var updatedAt: Date

    /// Creates a goal.
    /// - Parameters:
    ///   - id: Stable identity; a new UUID by default.
    ///   - startWeightKg: Body weight in kg at the start.
    ///   - startDate: When the goal period started.
    ///   - targetMinKg: Lower end of the target range in kg.
    ///   - targetMaxKg: Upper end of the target range in kg.
    ///   - targetDate: Date by which the range should be reached.
    ///   - dailyProteinGrams: Daily protein target in grams.
    ///   - dailyCalories: Daily energy target in kcal.
    ///   - dailySteps: Daily step target.
    ///   - weeklyCardioMinutes: Weekly cardio target in minutes.
    ///   - updatedAt: Time of this change (pass `now`).
    public init(
        id: UUID = UUID(),
        startWeightKg: Double? = nil,
        startDate: Date? = nil,
        targetMinKg: Double? = nil,
        targetMaxKg: Double? = nil,
        targetDate: Date? = nil,
        dailyProteinGrams: Double? = nil,
        dailyCalories: Double? = nil,
        dailySteps: Int? = nil,
        weeklyCardioMinutes: Int? = nil,
        updatedAt: Date
    ) {
        self.id = id
        self.startWeightKg = startWeightKg
        self.startDate = startDate
        self.targetMinKg = targetMinKg
        self.targetMaxKg = targetMaxKg
        self.targetDate = targetDate
        self.dailyProteinGrams = dailyProteinGrams
        self.dailyCalories = dailyCalories
        self.dailySteps = dailySteps
        self.weeklyCardioMinutes = weeklyCardioMinutes
        self.updatedAt = updatedAt
    }

    private enum CodingKeys: String, CodingKey {
        case id, startWeightKg, startDate, targetMinKg, targetMaxKg, targetDate, dailyProteinGrams
        case dailyCalories, dailySteps, weeklyCardioMinutes, updatedAt
    }

    /// Decodes a goal, tolerating missing keys (see the type documentation).
    public init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.require(.id)
        startWeightKg = try container.optional(.startWeightKg)
        startDate = try container.optional(.startDate)
        targetMinKg = try container.optional(.targetMinKg)
        targetMaxKg = try container.optional(.targetMaxKg)
        targetDate = try container.optional(.targetDate)
        dailyProteinGrams = try container.optional(.dailyProteinGrams)
        dailyCalories = try container.optional(.dailyCalories)
        dailySteps = try container.optional(.dailySteps)
        weeklyCardioMinutes = try container.optional(.weeklyCardioMinutes)
        updatedAt = try container.require(.updatedAt)
    }
}
