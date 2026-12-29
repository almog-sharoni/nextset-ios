import Foundation

/// A full backup of the app: a small header plus every record and a snapshot of the settings.
///
/// This is the content of the JSON export. ``BackupCoder`` writes and reads it; ``MergePlan`` compares
/// it with the records in the store before anything is saved. The file format is documented field by
/// field in `docs/IMPORT_FORMAT.md`.
///
/// The JSON object is flat: `schemaVersion`, `exportedAt`, `appVersion`, then one key per record
/// array (`exercises`, `plans`, `workouts`, `cardio`, `bodyMeasurements`, `dailyNutrition`,
/// `savedFoods`, `goals`) and `settings`.
///
/// Required keys when decoding: `schemaVersion` and `exportedAt`. A missing `appVersion` is `""`, a
/// missing array is empty and missing `settings` are empty. Unknown keys are ignored.
public struct BackupDocument: Hashable, Sendable, Codable {
    /// The newest version of the file format that this version of the app writes and reads.
    public static let currentSchemaVersion = 1

    /// The version of the file format. ``BackupCoder`` refuses to read a version newer than
    /// ``currentSchemaVersion``.
    public var schemaVersion: Int
    /// When the backup was made.
    public var exportedAt: Date
    /// The version of the app (or of the converter) that wrote the file, for example `"1.0 (12)"`.
    public var appVersion: String
    /// The records and settings.
    public var contents: BackupContents

    /// Creates a backup document.
    /// - Parameters:
    ///   - schemaVersion: The format version; the current one by default.
    ///   - exportedAt: When the backup is made (pass `now`).
    ///   - appVersion: The version of the app writing it.
    ///   - contents: The records and settings; empty by default.
    public init(
        schemaVersion: Int = BackupDocument.currentSchemaVersion,
        exportedAt: Date,
        appVersion: String,
        contents: BackupContents = BackupContents()
    ) {
        self.schemaVersion = schemaVersion
        self.exportedAt = exportedAt
        self.appVersion = appVersion
        self.contents = contents
    }

    /// The exercise library, archived exercises included.
    public var exercises: [ExerciseRecord] {
        get { contents.exercises }
        set { contents.exercises = newValue }
    }

    /// All saved plans, each with its days and items.
    public var plans: [PlanRecord] {
        get { contents.plans }
        set { contents.plans = newValue }
    }

    /// All workouts, each with its exercises, sets and cardio.
    public var workouts: [WorkoutRecord] {
        get { contents.workouts }
        set { contents.workouts = newValue }
    }

    /// Cardio entries that belong to no workout.
    public var cardio: [CardioRecord] {
        get { contents.cardio }
        set { contents.cardio = newValue }
    }

    /// Body weight and waist measurements.
    public var bodyMeasurements: [BodyMeasurementRecord] {
        get { contents.bodyMeasurements }
        set { contents.bodyMeasurements = newValue }
    }

    /// Nutrition days, each with its items.
    public var dailyNutrition: [DailyNutritionRecord] {
        get { contents.dailyNutrition }
        set { contents.dailyNutrition = newValue }
    }

    /// Saved foods for quick add.
    public var savedFoods: [SavedFoodRecord] {
        get { contents.savedFoods }
        set { contents.savedFoods = newValue }
    }

    /// Goals (normally one).
    public var goals: [GoalRecord] {
        get { contents.goals }
        set { contents.goals = newValue }
    }

    /// A snapshot of the app settings as text: setting key to value.
    public var settings: [String: String] {
        get { contents.settings }
        set { contents.settings = newValue }
    }

    /// The document with its contents in normal form (see ``BackupContents/canonicalized()``).
    /// This is what ``BackupCoder/encode(_:)`` writes.
    public func canonicalized() -> BackupDocument {
        var copy = self
        copy.contents = contents.canonicalized()
        return copy
    }

    private enum CodingKeys: String, CodingKey {
        case schemaVersion, exportedAt, appVersion
        case exercises, plans, workouts, cardio, bodyMeasurements, dailyNutrition, savedFoods, goals
        case settings
    }

    /// Decodes a document, tolerating a missing `appVersion`, missing arrays and missing `settings`.
    ///
    /// Use ``BackupCoder/decode(_:)`` to read a file: it checks the schema version first, sets the
    /// date format and reports typed errors.
    public init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        schemaVersion = try container.require(.schemaVersion)
        exportedAt = try container.require(.exportedAt)
        appVersion = try container.decode(.appVersion, or: "")
        contents = BackupContents(
            exercises: try container.decode(.exercises, or: []),
            plans: try container.decode(.plans, or: []),
            workouts: try container.decode(.workouts, or: []),
            cardio: try container.decode(.cardio, or: []),
            bodyMeasurements: try container.decode(.bodyMeasurements, or: []),
            dailyNutrition: try container.decode(.dailyNutrition, or: []),
            savedFoods: try container.decode(.savedFoods, or: []),
            goals: try container.decode(.goals, or: []),
            settings: try container.decode(.settings, or: [:])
        )
    }

    /// Encodes the document as one flat object. Every array is written, also when it is empty.
    ///
    /// Use ``BackupCoder/encode(_:)`` to write a file: it gives the stable text and the date format.
    public func encode(to encoder: any Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(schemaVersion, forKey: .schemaVersion)
        try container.encode(exportedAt, forKey: .exportedAt)
        try container.encode(appVersion, forKey: .appVersion)
        try container.encode(contents.exercises, forKey: .exercises)
        try container.encode(contents.plans, forKey: .plans)
        try container.encode(contents.workouts, forKey: .workouts)
        try container.encode(contents.cardio, forKey: .cardio)
        try container.encode(contents.bodyMeasurements, forKey: .bodyMeasurements)
        try container.encode(contents.dailyNutrition, forKey: .dailyNutrition)
        try container.encode(contents.savedFoods, forKey: .savedFoods)
        try container.encode(contents.goals, forKey: .goals)
        try container.encode(contents.settings, forKey: .settings)
    }
}
