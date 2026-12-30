import Foundation
import SwiftData

/// One body measurement (body weight in kg or waist in cm): the stored form of
/// `BodyMeasurementRecord`.
@Model
public final class BodyMeasurement {
    #Index<BodyMeasurement>([\.uuid], [\.date])

    /// Stable identity (`BodyMeasurementRecord.id`).
    public var uuid: UUID = UUID()
    /// When the record was last changed.
    public var updatedAt: Date = Date.distantPast
    /// When the measurement was taken.
    public var date: Date = Date.distantPast
    /// Raw value of ``kind``.
    public var kindRaw: String = "weight"
    /// The measured value: kg for a weight, cm for a waist.
    public var value: Double = 0
    /// `true` when the value or its date is an estimate.
    public var isApproximate: Bool = false
    /// Free note.
    public var note: String = ""

    /// Creates a blank measurement with a new random ``uuid``.
    public init() {}
}
