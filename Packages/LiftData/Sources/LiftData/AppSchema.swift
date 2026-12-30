import Foundation
import SwiftData

/// Version 1 of the store: the thirteen models of ``AppSchema/models``.
///
/// The model classes are declared at file level (``Exercise``, ``Plan``, …), not nested in this
/// type. A new optional property (or one with a default) needs no new version: SwiftData adds it to an existing
/// store on its own (``AppMigrationPlan/current``). When a later version changes more than that, the old shape is
/// frozen as a nested copy inside its versioned schema and a stage is added to ``AppMigrationPlan``.
public enum AppSchemaV1: VersionedSchema {
    /// `1.0.0`.
    public static var versionIdentifier: Schema.Version {
        Schema.Version(1, 0, 0)
    }

    /// The models of version 1.
    public static var models: [any PersistentModel.Type] {
        [
            Exercise.self,
            Plan.self,
            PlanDay.self,
            PlanItem.self,
            Workout.self,
            WorkoutExercise.self,
            WorkoutSet.self,
            CardioEntry.self,
            BodyMeasurement.self,
            DailyNutrition.self,
            NutritionItem.self,
            SavedFood.self,
            Goal.self,
        ]
    }
}

/// How a store written by an older version of the app is brought to the current schema.
/// There is one version so far, so there are no stages.
public enum AppMigrationPlan: SchemaMigrationPlan {
    /// All versions of the schema, oldest first.
    public static var schemas: [any VersionedSchema.Type] {
        [AppSchemaV1.self]
    }

    /// The steps between consecutive versions. Empty: version 1 is the only one.
    public static var stages: [MigrationStage] {
        []
    }

    /// The plan to open the store with: `nil` while there are no stages. A plan refuses every store that was written
    /// with a shape it does not list ("unknown model version"), also when only an optional property was added since;
    /// without a plan SwiftData adds the property itself and keeps the data.
    public static var current: (any SchemaMigrationPlan.Type)? {
        stages.isEmpty ? nil : AppMigrationPlan.self
    }
}

/// The schema the app runs with.
public enum AppSchema {
    /// The current version of the schema.
    public typealias Current = AppSchemaV1

    /// The current version number.
    public static var version: Schema.Version {
        Current.versionIdentifier
    }

    /// The model classes of the current version.
    public static var models: [any PersistentModel.Type] {
        Current.models
    }

    /// The current schema, for a `ModelConfiguration` or a `ModelContainer`.
    public static var schema: Schema {
        Schema(versionedSchema: Current.self)
    }
}
