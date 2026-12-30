import Foundation
import LiftCore
import SwiftData

extension Exercise: RecordBacked {
    /// The main muscle group. An unknown stored value reads as `.other`.
    public var muscleGroup: MuscleGroup {
        get { MuscleGroup(lenient: muscleGroupRaw) }
        set { muscleGroupRaw = newValue.rawValue }
    }

    /// The equipment used. An unknown stored value reads as `.other`.
    public var equipment: Equipment {
        get { Equipment(lenient: equipmentRaw) }
        set { equipmentRaw = newValue.rawValue }
    }

    /// How the logged weight is to be read. An unknown stored value reads as the enum's fallback.
    public var loadType: LoadType {
        get { LoadType(lenient: loadTypeRaw) }
        set { loadTypeRaw = newValue.rawValue }
    }

    /// The exercise as a LiftCore record.
    public var record: ExerciseRecord {
        ExerciseRecord(
            id: uuid,
            name: name,
            muscleGroup: muscleGroup,
            equipment: equipment,
            loadType: loadType,
            repMin: repMin,
            repMax: repMax,
            stepKg: stepKg,
            restSeconds: restSeconds,
            isFloorExercise: isFloorExercise,
            isArchived: isArchived,
            isCustom: isCustom,
            neverSuggest: neverSuggest,
            machineSetting: machineSetting,
            formNotes: formNotes,
            videoURL: videoURL,
            movementID: movementID,
            updatedAt: updatedAt
        )
    }

    /// Makes the exercise equal to `record` (see ``RecordBacked/apply(_:context:)``). Plan items and
    /// workout exercises that refer to a newly inserted exercise by UUID are linked to it.
    public func apply(_ record: ExerciseRecord, context: ModelContext) throws {
        try UpsertSession.apply(record, to: self, in: context)
    }

    /// A predicate that matches the exercises with the given ``uuid``.
    public static func predicate(uuid: UUID) -> Predicate<Exercise> {
        #Predicate<Exercise> { $0.uuid == uuid }
    }

    /// `true` when at least one workout exercise is linked to this exercise. An exercise with
    /// history is archived, never deleted (``RecordStore/removeExercise(uuid:now:save:)``).
    public var hasHistory: Bool {
        !(workoutExercises ?? []).filter { !$0.isDeleted }.isEmpty
    }
}

extension Exercise: SessionApplicable {
    func apply(_ record: ExerciseRecord, session: UpsertSession) throws {
        setIfChanged(\.uuid, to: record.id)
        setIfChanged(\.updatedAt, to: record.updatedAt)
        setIfChanged(\.name, to: record.name)
        setIfChanged(\.muscleGroupRaw, to: record.muscleGroup.rawValue)
        setIfChanged(\.equipmentRaw, to: record.equipment.rawValue)
        setIfChanged(\.loadTypeRaw, to: record.loadType.rawValue)
        setIfChanged(\.repMin, to: record.repMin)
        setIfChanged(\.repMax, to: record.repMax)
        setIfChanged(\.stepKg, to: record.stepKg)
        setIfChanged(\.restSeconds, to: record.restSeconds)
        setIfChanged(\.isFloorExercise, to: record.isFloorExercise)
        setIfChanged(\.isArchived, to: record.isArchived)
        setIfChanged(\.isCustom, to: record.isCustom)
        setIfChanged(\.neverSuggest, to: record.neverSuggest)
        setIfChanged(\.machineSetting, to: record.machineSetting)
        setIfChanged(\.formNotes, to: record.formNotes)
        setIfChanged(\.videoURL, to: record.videoURL)
        setIfChanged(\.movementID, to: record.movementID)
    }
}
