import Foundation
import SwiftData

/// Placeholder model whose only job is to prove that the SwiftData macros compile and that a
/// `ModelContainer` can be created in CI.
///
/// It follows the CloudKit rules every real model must follow (ARCHITECTURE section 4): no unique
/// constraint, and every stored property has a default value or is optional.
/// Remove it, and its tests in `Tests/NextSetTests/LiftDataProbeTests.swift`, when the real models arrive.
@Model
public final class SchemaProbe {
    /// Stable identity of the row.
    public var uuid: UUID = UUID()

    /// Time of the last change.
    public var updatedAt: Date = Date.distantPast

    /// Free text, used by the tests to check a save and fetch round trip.
    public var note: String = ""

    /// Creates a probe row.
    /// - Parameters:
    ///   - uuid: Stable identity; a new random one by default.
    ///   - updatedAt: Time of the last change, given by the caller.
    ///   - note: Free text.
    public init(uuid: UUID = UUID(), updatedAt: Date, note: String = "") {
        self.uuid = uuid
        self.updatedAt = updatedAt
        self.note = note
    }
}
