import Foundation
import SwiftData

/// One cardio entry: the stored form of `CardioRecord`. It is part of a workout when ``workout``
/// is set, and stands on its own otherwise.
@Model
public final class CardioEntry {
    #Index<CardioEntry>([\.uuid])

    /// Stable identity (`CardioRecord.id`).
    public var uuid: UUID = UUID()
    /// When the record was last changed.
    public var updatedAt: Date = Date.distantPast
    /// When the cardio was done.
    public var date: Date = Date.distantPast
    /// A `CardioType` raw value, or a custom name entered by the user.
    public var type: String = "other"
    /// Duration in minutes; `nil` when blank.
    public var minutes: Double?
    /// Speed in km/h; `nil` when blank.
    public var speedKmh: Double?
    /// Incline in percent; `nil` when blank.
    public var inclinePercent: Double?
    /// Free notes.
    public var notes: String = ""

    /// The workout the entry belongs to; `nil` when it was logged on its own.
    /// `CardioRecord.workoutID` is this workout's ``Workout/uuid``.
    public var workout: Workout?

    /// Creates a blank cardio entry with a new random ``uuid``.
    public init() {}
}
