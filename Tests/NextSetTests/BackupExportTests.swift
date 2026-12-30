import Foundation
import LiftCore
import LiftData
import Testing
@testable import NextSet

@MainActor
@Suite("Backup screen", .serialized)
struct BackupExportTests {
    private var utc: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC")!
        return calendar
    }

    private func settings(_ name: String) -> SharedSettings {
        let suite = "NextSet.backupTests.\(name)"
        let defaults = UserDefaults(suiteName: suite)!
        defaults.removePersistentDomain(forName: suite)
        return SharedSettings(defaults: defaults)
    }

    @Test("File names carry the local date")
    func fileNames() {
        let now = Sample.base // 2027-01-15 08:00 UTC
        #expect(BackupFileKind.json.fileName(now: now, calendar: utc) == "nextset-backup-2027-01-15.json")
        #expect(BackupFileKind.csv.fileName(now: now, calendar: utc) == "nextset-sets-2027-01-15.csv")
    }

    @Test("Export, restore into a new store with new settings, export: identical apart from exportedAt")
    func roundTrip() async throws {
        let first = try TestStore()
        try first.write(Sample.everything)
        let firstSettings = settings("first")
        firstSettings.weightUnit = .lb
        firstSettings.firstWeekday = 2
        firstSettings.hapticsOn = false
        let source = BackupStore(context: first.context, settings: firstSettings)
        let data = try await BackupExporter.data(.json, store: source, now: Sample.time(1), calendar: utc)

        let url = try BackupExporter.writeTemporary(data, fileName: "roundtrip.json", folder: "BackupTests")
        let document = try BackupFileReader.read(url)

        let second = try TestStore()
        let secondSettings = settings("second")
        let target = BackupStore(context: second.context, settings: secondSettings)
        try target.restore(document)
        #expect(secondSettings.weightUnit == .lb)
        #expect(!secondSettings.hapticsOn)

        let again = try await BackupExporter.data(.json, store: target, now: Sample.time(1), calendar: utc)
        #expect(again == data)

        let summary = try RestoreSummary(plan: target.mergePlan(for: document))
        #expect(!summary.hasChanges)
    }

    @Test("CSV keeps a blank RIR blank and quotes Hebrew notes")
    func csv() async throws {
        let store = try TestStore()
        let exercise = Sample.exercise(1, name: "Lat Pulldown")
        let workout = WorkoutRecord(
            id: Sample.id(2),
            name: "Upper A",
            colorHex: "",
            startedAt: Sample.base,
            status: .done,
            notes: "אימון טוב, \"חזק\"",
            exercises: [
                WorkoutExerciseRecord(
                    id: Sample.id(3),
                    exerciseID: exercise.id,
                    order: 0,
                    plannedSets: 1,
                    repMin: 8,
                    repMax: 12,
                    restSeconds: 90,
                    stepKg: 2.5,
                    isFromPlan: true,
                    sets: [SetRecord(id: Sample.id(4), order: 0, weightKg: 42.5, reps: 10, updatedAt: Sample.base)],
                    updatedAt: Sample.base
                ),
            ],
            updatedAt: Sample.base
        )
        try store.write(BackupContents(exercises: [exercise], workouts: [workout]))
        let data = try await BackupExporter.data(.csv, store: BackupStore(context: store.context), now: Sample.base, calendar: utc)
        #expect(data.starts(with: CSVWriter.byteOrderMark))
        let text = String(decoding: data.dropFirst(3), as: UTF8.self)
        let lines = text.components(separatedBy: "\r\n")
        #expect(lines.count == 3)
        #expect(lines[1] == "2027-01-15T08:00:00,Upper A,Lat Pulldown,1,working,42.5,10,,,,\"אימון טוב, \"\"חזק\"\"\",")
    }

    @Test("Each kind of bad file has its own message")
    func errors() throws {
        func failure(_ text: String) throws -> RestoreFailure? {
            let url = try BackupExporter.writeTemporary(Data(text.utf8), fileName: "bad.json", folder: "BackupTests")
            do {
                _ = try BackupFileReader.read(url)
                return nil
            } catch {
                return error as? RestoreFailure
            }
        }
        guard case .notABackup = try failure("not json") else {
            Issue.record("expected notABackup for text")
            return
        }
        guard case .notABackup = try failure("{\"a\": 1}") else {
            Issue.record("expected notABackup for other JSON")
            return
        }
        #expect(try failure(try #require(BackupTestFile.text(named: "newer"))) == .newerVersion(found: 99))
        guard case .damaged = try failure("{\"schemaVersion\": 1, \"exportedAt\": \"2026-01-01T00:00:00Z\", \"workouts\": 5}") else {
            Issue.record("expected damaged")
            return
        }
        #expect(throws: RestoreFailure.self) {
            try BackupFileReader.read(URL(fileURLWithPath: "/nonexistent/backup.json"))
        }
    }

    @Test("The test fixture restores, and a second restore has nothing to change")
    func fixture() throws {
        let world = try StoreWorld()
        let backup = BackupStore(context: world.store.context)
        let document = try BackupCoder.decode(BackupTestFile.sample)
        let summary = try RestoreSummary(plan: backup.restore(document))
        #expect(summary.hasChanges)
        #expect(summary.deactivatedPlans.count == 1)
        #expect(summary.rows.contains { $0.entity == .set && $0.counts.new == 2 })
        let again = try RestoreSummary(plan: backup.mergePlan(for: document))
        #expect(!again.hasChanges)
    }

    @Test("The reminder shows when there is no backup or it is older than 30 days")
    func reminder() {
        let now = Sample.base
        let day = 86_400.0
        #expect(BackupReminder(lastExport: nil, now: now, calendar: utc) == .never)
        #expect(BackupReminder(lastExport: now - 30 * day, now: now, calendar: utc) == .none)
        #expect(BackupReminder(lastExport: now - 31 * day, now: now, calendar: utc) == .old)
        let store = settings("date")
        #expect(LastBackupDate.read(store) == nil)
        LastBackupDate.write(now, to: store)
        #expect(LastBackupDate.read(store) == now)
    }
}
