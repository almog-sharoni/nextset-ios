import Foundation

/// UI tests only (`-uiTestingBackupFile`): a backup file that "Choose a backup file" opens instead of
/// the system file picker, which tests cannot drive. A normal launch never has one.
enum BackupTestFile {
    static func url(options: LaunchOptions = LaunchEnvironment.options) -> URL? {
        guard let name = options.backupTestFile, let text = text(named: name) else { return nil }
        return try? BackupExporter.writeTemporary(Data(text.utf8), fileName: "fixture-\(name).json", folder: "NextSetUITestFiles")
    }

    /// `sample` restores, `newer` comes from a future version, `broken` is not a backup.
    static func text(named name: String) -> String? {
        switch name {
        case "sample": sample
        case "newer": #"{"schemaVersion": 99, "exportedAt": "2026-05-28T21:00:00Z"}"#
        case "broken": "this is not a backup"
        default: nil
        }
    }

    /// Synthetic data: one exercise, an active plan, one finished workout with two sets, one weigh-in.
    static let sample = """
    {
      "schemaVersion": 1,
      "exportedAt": "2026-05-28T21:00:00.000Z",
      "appVersion": "1.0 (1)",
      "exercises": [
        {"id": "00000000-0000-4000-8000-000000000500", "name": "Synthetic Press", "muscleGroup": "chest",
         "equipment": "machine", "repMin": 10, "repMax": 12, "stepKg": 2.5, "restSeconds": 150,
         "updatedAt": "2026-05-01T08:00:00.000Z"}
      ],
      "plans": [
        {"id": "00000000-0000-4000-8000-000000000600", "name": "Restored plan", "isActive": true,
         "updatedAt": "2026-05-02T08:00:00.000Z", "days": []}
      ],
      "workouts": [
        {"id": "00000000-0000-4000-8000-000000000001", "name": "Upper A", "status": "done",
         "startedAt": "2026-05-28T17:00:00.000Z", "endedAt": "2026-05-28T18:10:00.000Z",
         "updatedAt": "2026-05-28T18:10:00.000Z",
         "exercises": [
           {"id": "00000000-0000-4000-8000-000000000200", "exerciseID": "00000000-0000-4000-8000-000000000500",
            "plannedSets": 3, "repMin": 10, "repMax": 12, "restSeconds": 150, "stepKg": 2.5,
            "updatedAt": "2026-05-28T17:08:02.000Z",
            "sets": [
              {"id": "00000000-0000-4000-8000-000000000101", "order": 0, "weightKg": 40, "reps": 12, "rir": 2.5,
               "completedAt": "2026-05-28T17:05:10.000Z", "updatedAt": "2026-05-28T17:05:10.000Z"},
              {"id": "00000000-0000-4000-8000-000000000102", "order": 1, "weightKg": 42.5, "reps": 10,
               "completedAt": "2026-05-28T17:08:02.000Z", "updatedAt": "2026-05-28T17:08:02.000Z"}
            ]}
         ]}
      ],
      "bodyMeasurements": [
        {"id": "00000000-0000-4000-8000-000000000800", "date": "2026-05-28T04:30:00.000Z", "kind": "weight",
         "value": 92.4, "isApproximate": true, "updatedAt": "2026-05-28T04:30:05.000Z"}
      ]
    }
    """
}
