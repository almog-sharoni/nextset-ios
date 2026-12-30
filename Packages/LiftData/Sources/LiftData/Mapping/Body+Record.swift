import Foundation
import LiftCore
import SwiftData

// MARK: - BodyMeasurement

extension BodyMeasurement: RecordBacked {
    /// What was measured. An unknown stored value reads as `.other`: a number of an unknown kind is
    /// kept and exported, and is never taken for a body weight or a waist.
    public var kind: MeasurementKind {
        get { MeasurementKind(lenient: kindRaw) }
        set { kindRaw = newValue.rawValue }
    }

    /// The measurement as a LiftCore record.
    public var record: BodyMeasurementRecord {
        BodyMeasurementRecord(
            id: uuid,
            date: date,
            kind: kind,
            value: value,
            isApproximate: isApproximate,
            note: note,
            updatedAt: updatedAt
        )
    }

    /// Makes the measurement equal to `record` (see ``RecordBacked/apply(_:context:)``).
    public func apply(_ record: BodyMeasurementRecord, context: ModelContext) throws {
        try UpsertSession.apply(record, to: self, in: context)
    }

    /// A predicate that matches the measurements with the given ``uuid``.
    public static func predicate(uuid: UUID) -> Predicate<BodyMeasurement> {
        #Predicate<BodyMeasurement> { $0.uuid == uuid }
    }
}

extension BodyMeasurement: SessionApplicable {
    func apply(_ record: BodyMeasurementRecord, session: UpsertSession) throws {
        setIfChanged(\.uuid, to: record.id)
        setIfChanged(\.updatedAt, to: record.updatedAt)
        setIfChanged(\.date, to: record.date)
        setIfChanged(\.kindRaw, to: record.kind.rawValue)
        setIfChanged(\.value, to: record.value)
        setIfChanged(\.isApproximate, to: record.isApproximate)
        setIfChanged(\.note, to: record.note)
    }
}

// MARK: - Goal

extension Goal: RecordBacked {
    /// The goal as a LiftCore record.
    public var record: GoalRecord {
        GoalRecord(
            id: uuid,
            startWeightKg: startWeightKg,
            startDate: startDate,
            targetMinKg: targetMinKg,
            targetMaxKg: targetMaxKg,
            targetDate: targetDate,
            dailyProteinGrams: dailyProteinGrams,
            dailyCalories: dailyCalories,
            dailySteps: dailySteps,
            weeklyCardioMinutes: weeklyCardioMinutes,
            updatedAt: updatedAt
        )
    }

    /// Makes the goal equal to `record` (see ``RecordBacked/apply(_:context:)``).
    public func apply(_ record: GoalRecord, context: ModelContext) throws {
        try UpsertSession.apply(record, to: self, in: context)
    }

    /// A predicate that matches the goals with the given ``uuid``.
    public static func predicate(uuid: UUID) -> Predicate<Goal> {
        #Predicate<Goal> { $0.uuid == uuid }
    }
}

extension Goal: SessionApplicable {
    func apply(_ record: GoalRecord, session: UpsertSession) throws {
        setIfChanged(\.uuid, to: record.id)
        setIfChanged(\.updatedAt, to: record.updatedAt)
        setIfChanged(\.startWeightKg, to: record.startWeightKg)
        setIfChanged(\.startDate, to: record.startDate)
        setIfChanged(\.targetMinKg, to: record.targetMinKg)
        setIfChanged(\.targetMaxKg, to: record.targetMaxKg)
        setIfChanged(\.targetDate, to: record.targetDate)
        setIfChanged(\.dailyProteinGrams, to: record.dailyProteinGrams)
        setIfChanged(\.dailyCalories, to: record.dailyCalories)
        setIfChanged(\.dailySteps, to: record.dailySteps)
        setIfChanged(\.weeklyCardioMinutes, to: record.weeklyCardioMinutes)
    }
}
