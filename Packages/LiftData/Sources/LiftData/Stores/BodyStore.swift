import Foundation
import LiftCore
import SwiftData

/// Body weight, waist and the goal: the data of the Body tab.
///
/// Measurements are stored as entered: weight in kg, waist in cm (``Units`` converts for display).
/// The series and summaries for the charts come from LiftCore's ``Trend``; the store only hands it
/// the stored measurements.
///
/// Every call saves at once. `now` is the time of the change, for `updatedAt`.
@MainActor
public struct BodyStore {
    /// The context the store reads and writes.
    public let context: ModelContext

    let core: StoreCore

    /// Creates a store on a context, normally the container's `mainContext`.
    public init(context: ModelContext) {
        self.context = context
        core = StoreCore(context: context)
    }

    /// The change counters of the container: observe ``StoreChanges/body``.
    public var changes: StoreChanges { core.changes }

    // MARK: Measurements

    /// The body measurements, oldest first.
    /// - Parameter kind: `.weight` or `.waist` to get only those; `nil` for all.
    public func measurements(kind: MeasurementKind? = nil) throws(StoreError) -> [BodyMeasurementRecord] {
        try core.run {
            try core.records.bodyMeasurementRecords(kind: kind)
        }
    }

    /// The measurement with the given UUID; `nil` when there is none.
    public func measurement(id: UUID) throws(StoreError) -> BodyMeasurementRecord? {
        try core.run {
            try core.records.record(BodyMeasurement.self, uuid: id)
        }
    }

    /// Logs a body weight in kg.
    /// - Parameters:
    ///   - valueKg: The weight in kg, greater than 0.
    ///   - date: When it was measured; `nil` for `now`.
    ///   - isApproximate: `true` when the value is a rough one (no scale at hand).
    ///   - note: Free text.
    ///   - now: The time of the change.
    ///   - id: The UUID of the new measurement; random by default.
    /// - Throws: ``StoreError/invalidValue(field:)`` when the value is not a positive number.
    @discardableResult
    public func logWeight(
        _ valueKg: Double,
        date: Date? = nil,
        isApproximate: Bool = false,
        note: String = "",
        now: Date = Date(),
        id: UUID = UUID()
    ) throws(StoreError) -> BodyMeasurementRecord {
        try log(kind: .weight, value: valueKg, date: date, isApproximate: isApproximate, note: note, now: now, id: id)
    }

    /// Logs a waist measurement in cm.
    /// - Parameters:
    ///   - valueCm: The waist in cm, greater than 0.
    ///   - date: When it was measured; `nil` for `now`.
    ///   - isApproximate: `true` when the value is a rough one.
    ///   - note: Free text.
    ///   - now: The time of the change.
    ///   - id: The UUID of the new measurement; random by default.
    /// - Throws: ``StoreError/invalidValue(field:)`` when the value is not a positive number.
    @discardableResult
    public func logWaist(
        _ valueCm: Double,
        date: Date? = nil,
        isApproximate: Bool = false,
        note: String = "",
        now: Date = Date(),
        id: UUID = UUID()
    ) throws(StoreError) -> BodyMeasurementRecord {
        try log(kind: .waist, value: valueCm, date: date, isApproximate: isApproximate, note: note, now: now, id: id)
    }

    /// Logs a measurement of any kind.
    /// - Parameters:
    ///   - kind: What was measured.
    ///   - value: The value (kg for weight, cm for waist), greater than 0.
    ///   - date: When it was measured; `nil` for `now`.
    ///   - isApproximate: `true` when the value is a rough one.
    ///   - note: Free text.
    ///   - now: The time of the change.
    ///   - id: The UUID of the new measurement; random by default.
    /// - Throws: ``StoreError/invalidValue(field:)`` when the value is not a positive number.
    @discardableResult
    public func log(
        kind: MeasurementKind,
        value: Double,
        date: Date? = nil,
        isApproximate: Bool = false,
        note: String = "",
        now: Date = Date(),
        id: UUID = UUID()
    ) throws(StoreError) -> BodyMeasurementRecord {
        try core.run {
            let record = BodyMeasurementRecord(
                id: id,
                date: date ?? now,
                kind: kind,
                value: try Self.checked(value),
                isApproximate: isApproximate,
                note: note,
                updatedAt: now
            )
            return try write(record)
        }
    }

    /// Changes a measurement: value, date, the approximate mark, note. Changes to `id`, `kind` and
    /// `updatedAt` are discarded.
    /// - Parameters:
    ///   - measurementID: The measurement.
    ///   - now: The time of the change.
    ///   - change: Edits a copy of the measurement.
    /// - Throws: ``StoreError/notFound(_:_:)``, ``StoreError/invalidValue(field:)``.
    @discardableResult
    public func update(
        _ measurementID: UUID,
        now: Date = Date(),
        _ change: (inout BodyMeasurementRecord) -> Void
    ) throws(StoreError) -> BodyMeasurementRecord {
        try core.run {
            guard let old = try core.records.record(BodyMeasurement.self, uuid: measurementID) else {
                throw StoreError.notFound(.bodyMeasurement, measurementID)
            }
            var new = old
            change(&new)
            new.id = old.id
            new.kind = old.kind
            new.updatedAt = old.updatedAt
            new.value = try Self.checked(new.value)
            guard new != old else { return old }
            new.updatedAt = now
            return try write(new)
        }
    }

    /// Deletes a measurement.
    /// - Parameters:
    ///   - measurementID: The measurement.
    ///   - now: The time of the change.
    ///   - undo: The service that offers the undo; `nil` for none.
    /// - Throws: ``StoreError/notFound(_:_:)`` when the measurement does not exist.
    public func delete(_ measurementID: UUID, now: Date = Date(), undo: UndoService? = nil) throws(StoreError) {
        try core.run {
            guard let old = try core.records.record(BodyMeasurement.self, uuid: measurementID) else {
                throw StoreError.notFound(.bodyMeasurement, measurementID)
            }
            try core.records.delete(BodyMeasurement.self, uuid: measurementID, now: now, save: false)
            try core.save()
            core.changes.bodyChanged()
            undo?.register(kind: .bodyMeasurement, snapshots: [.bodyMeasurement(old)], now: now) { _ in
                _ = try restore(old)
            }
        }
    }

    /// Puts a deleted measurement back exactly as it was, with the same UUID (undo).
    /// - Parameter measurement: The record as it was before the delete.
    @discardableResult
    public func restore(_ measurement: BodyMeasurementRecord) throws(StoreError) -> BodyMeasurementRecord {
        try core.run {
            try write(measurement)
        }
    }

    // MARK: Goal

    /// The goal: target weight range, target date and daily targets. `nil` when none was set.
    /// Should the store ever hold several (two devices), the one changed last is returned.
    public func goal() throws(StoreError) -> GoalRecord? {
        try core.run {
            try currentGoal()
        }
    }

    /// Changes the goal, creating it when there is none. Every field is optional: `nil` means
    /// "not set", and nothing is assumed in its place. Changes to `id` and `updatedAt` are
    /// discarded.
    /// - Parameters:
    ///   - now: The time of the change.
    ///   - change: Edits a copy of the goal (an empty one when none exists yet).
    /// - Returns: The goal as stored.
    @discardableResult
    public func setGoal(now: Date = Date(), _ change: (inout GoalRecord) -> Void) throws(StoreError) -> GoalRecord {
        try core.run {
            let existing = try currentGoal()
            let old = existing ?? GoalRecord(updatedAt: now)
            var new = old
            change(&new)
            new.id = old.id
            new.updatedAt = old.updatedAt
            if existing != nil, new == old {
                return old
            }
            new.updatedAt = now
            let model = try core.records.upsert(new, save: false)
            try core.save()
            core.changes.bodyChanged()
            return model.record
        }
    }

    // MARK: Series for the charts

    /// One value per day with a weigh-in, oldest first (``Trend/dailyWeights(_:calendar:)``): the
    /// points of the weight chart.
    /// - Parameter calendar: The calendar that decides which day a measurement belongs to.
    public func dailyWeights(calendar: Calendar) throws(StoreError) -> [DailyWeight] {
        try core.run {
            Trend.dailyWeights(try core.records.bodyMeasurementRecords(), calendar: calendar)
        }
    }

    /// The weight chart: one point per day from the first weigh-in to today, each with that day's
    /// weight (if any) and the 7-day average ending on it (``Trend/rollingAverages(_:now:calendar:)``).
    /// - Parameters:
    ///   - now: The current time.
    ///   - calendar: The calendar that decides which day a measurement belongs to.
    public func weightSeries(now: Date = Date(), calendar: Calendar) throws(StoreError) -> [WeightTrendPoint] {
        try core.run {
            Trend.rollingAverages(try core.records.bodyMeasurementRecords(), now: now, calendar: calendar)
        }
    }

    /// The weight trend against the goal: this week's and last week's average, the weekly rate,
    /// the distance to the goal and the judgement
    /// (``Trend/weightSummary(measurements:goal:now:calendar:)``).
    /// - Parameters:
    ///   - now: The current time.
    ///   - calendar: The calendar that decides which day a measurement belongs to.
    public func weightSummary(now: Date = Date(), calendar: Calendar) throws(StoreError) -> WeightTrendSummary {
        try core.run {
            Trend.weightSummary(
                measurements: try core.records.bodyMeasurementRecords(),
                goal: try currentGoal(),
                now: now,
                calendar: calendar
            )
        }
    }

    /// The waist measurements, oldest first: the points of the waist chart.
    public func waistSeries() throws(StoreError) -> [BodyMeasurementRecord] {
        try measurements(kind: .waist)
    }

    /// The latest waist, the change since the one before and since the first, and whether a new
    /// measurement is due (``Trend/waistSummary(measurements:now:calendar:)``).
    /// - Parameters:
    ///   - now: The current time.
    ///   - calendar: The calendar that decides which day a measurement belongs to.
    public func waistSummary(now: Date = Date(), calendar: Calendar) throws(StoreError) -> WaistSummary {
        try core.run {
            Trend.waistSummary(measurements: try core.records.bodyMeasurementRecords(), now: now, calendar: calendar)
        }
    }

    // MARK: Private

    private func write(_ record: BodyMeasurementRecord) throws -> BodyMeasurementRecord {
        let model = try core.records.upsert(record, save: false)
        try core.save()
        core.changes.bodyChanged()
        return model.record
    }

    private func currentGoal() throws -> GoalRecord? {
        try core.records.goalRecords().max { lhs, rhs in
            if lhs.updatedAt != rhs.updatedAt { return lhs.updatedAt < rhs.updatedAt }
            return lhs.id.uuidString > rhs.id.uuidString
        }
    }

    private static func checked(_ value: Double) throws -> Double {
        guard value.isFinite, value > 0 else {
            throw StoreError.invalidValue(field: "value")
        }
        return value
    }
}
