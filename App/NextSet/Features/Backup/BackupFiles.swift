import Foundation
import LiftCore
import LiftData

/// The two kinds of file the Backup screen writes.
enum BackupFileKind: String, Sendable, Identifiable {
    /// Everything, restorable.
    case json
    /// One row per set, for a spreadsheet. Cannot be restored.
    case csv

    var id: String { rawValue }

    /// `nextset-backup-2026-12-30.json` or `nextset-sets-2026-12-30.csv`, dated by the local day of `now`.
    func fileName(now: Date, calendar: Calendar) -> String {
        "\(baseName(now: now, calendar: calendar)).\(rawValue)"
    }

    /// ``fileName(now:calendar:)`` without the extension.
    func baseName(now: Date, calendar: Calendar) -> String {
        let local = BackupDate.localDateTimeString(from: now, timeZone: calendar.timeZone) ?? ""
        let prefix = self == .json ? "nextset-backup" : "nextset-sets"
        return "\(prefix)-\(local.prefix(10))"
    }
}

/// Makes the bytes of an export. The store is read on the main actor; encoding runs off it.
@MainActor
enum BackupExporter {
    static func data(_ kind: BackupFileKind, store: BackupStore, now: Date, calendar: Calendar) async throws -> Data {
        let document = try store.exportDocument(now: now)
        return try await Task.detached(priority: .userInitiated) { () throws -> Data in
            switch kind {
            case .json:
                try BackupCoder.encode(document)
            case .csv:
                SetsCSV.data(workouts: document.workouts, exercises: document.exercises, calendar: calendar)
            }
        }.value
    }

    /// Writes `data` as `fileName` into a folder of the temporary directory, replacing an older file.
    nonisolated static func writeTemporary(_ data: Data, fileName: String, folder: String = "BackupExports") throws -> URL {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(folder, isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let url = directory.appendingPathComponent(fileName, isDirectory: false)
        try data.write(to: url, options: .atomic)
        return url
    }
}

/// Why a chosen file cannot be restored, in words for the user.
enum RestoreFailure: Error, Equatable, Sendable {
    /// The file could not be opened or read.
    case unreadable(String)
    /// Not JSON, or JSON that is not a NextSet backup.
    case notABackup(String)
    /// Written by a newer version of the app.
    case newerVersion(found: Int)
    /// A NextSet backup with a damaged value.
    case damaged(String)
    /// Reading or writing the store failed.
    case store(String)

    init(_ error: BackupError) {
        switch error {
        case .invalidJSON, .missingSchemaVersion, .invalidSchemaVersion:
            self = .notABackup(error.description)
        case let .unsupportedSchemaVersion(found, _):
            self = .newerVersion(found: found)
        case .malformed, .unencodable:
            self = .damaged(error.description)
        }
    }

    var message: LocalizedStringResource {
        switch self {
        case .unreadable:
            LocalizedStringResource("The file could not be opened.", comment: "Restore error")
        case .notABackup:
            LocalizedStringResource("This is not a NextSet copy.", comment: "Restore error")
        case .newerVersion:
            LocalizedStringResource("This copy is from a newer NextSet. Update the app first.", comment: "Restore error")
        case .damaged:
            LocalizedStringResource("This copy is damaged and can't be used.", comment: "Restore error")
        case .store:
            LocalizedStringResource("Restoring didn’t work. Nothing was changed.", comment: "Restore error")
        }
    }

    /// The technical text, in English, behind "Technical details". `nil` when the sentence already says everything.
    var details: String? {
        switch self {
        case let .unreadable(text), let .notABackup(text), let .damaged(text), let .store(text): text
        case .newerVersion: nil
        }
    }
}

/// Reads a file the user picked. Call it off the main actor: a large file takes a moment.
enum BackupFileReader {
    static func read(_ url: URL) throws(RestoreFailure) -> BackupDocument {
        // Files outside the app's container (Files, iCloud Drive) need the security scope while read.
        let scoped = url.startAccessingSecurityScopedResource()
        defer { if scoped { url.stopAccessingSecurityScopedResource() } }
        let data: Data
        do {
            data = try Data(contentsOf: url)
        } catch {
            throw RestoreFailure.unreadable(String(describing: error))
        }
        do throws(BackupError) {
            return try BackupCoder.decode(data)
        } catch {
            throw RestoreFailure(error)
        }
    }
}

/// Whether the screen reminds the user to export. There is no notification.
enum BackupReminder: Equatable, Sendable {
    case never
    case old
    case none

    /// Days after which the last backup counts as old.
    static let maximumAgeInDays = 30

    init(lastExport: Date?, now: Date, calendar: Calendar) {
        guard let lastExport else {
            self = .never
            return
        }
        let days = calendar.dateComponents(
            [.day], from: calendar.startOfDay(for: lastExport), to: calendar.startOfDay(for: now)
        ).day ?? 0
        self = days > Self.maximumAgeInDays ? .old : .none
    }
}

/// When the last JSON backup was saved or shared. A fact about this device, so it is not in the backup.
enum LastBackupDate {
    static let key = "backup.lastExport"

    static func read(_ settings: SharedSettings) -> Date? {
        settings.defaults.object(forKey: key) as? Date
    }

    static func write(_ date: Date, to settings: SharedSettings) {
        settings.defaults.set(date, forKey: key)
    }
}

/// The age of the last copy in words.
enum BackupAge {
    static func headline(lastExport: Date?, now: Date, calendar: Calendar, language: DisplayLanguage = .app) -> String {
        let bundle = language.bundle
        guard let lastExport else {
            return String(localized: "No copy yet", bundle: bundle)
        }
        let days = DayKey(lastExport, calendar: calendar).days(to: DayKey(now, calendar: calendar))
        if BackupReminder(lastExport: lastExport, now: now, calendar: calendar) == .old {
            return String(localized: "Time for a new copy", bundle: bundle)
        }
        if days <= 0 {
            return String(localized: "Your last copy is from today", bundle: bundle)
        }
        if days == 1 {
            return String(localized: "Your last copy is from yesterday", bundle: bundle)
        }
        if days < 14 {
            return String(localized: "Your last copy is \(days) days old", bundle: bundle, locale: language.locale)
        }
        let weeks = days / 7
        if weeks == 2 {
            return String(localized: "Your last copy is 2 weeks old", bundle: bundle)
        }
        return String(localized: "Your last copy is \(weeks) weeks old", bundle: bundle, locale: language.locale)
    }
}
