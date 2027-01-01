import SwiftUI

/// The backup format in short, for whoever writes a converter. Mirrors docs/IMPORT_FORMAT.md.
struct BackupFormatView: View {
    var body: some View {
        List {
            Section {
                Text("A backup is one JSON file in UTF-8. The smallest file that restores has only a schema version and an export date.", comment: "Format description")
                code("{\"schemaVersion\": 1,\n \"exportedAt\": \"2026-05-28T21:00:00Z\"}")
            }
            Section {
                code("schemaVersion\nexportedAt\nappVersion\nexercises\nplans\nworkouts\ncardio\nbodyMeasurements\ndailyNutrition\nsavedFoods\ngoals\nsettings")
            } header: {
                Text("Top level keys", comment: "Format description: heading")
            }
            Section {
                Text("Every record has an id (a UUID) and updatedAt. Dates are ISO 8601 in UTC.", comment: "Format description")
                Text("Weights are always in kg, lengths in cm.", comment: "Format description")
                Text("A value that was not recorded is left out. It is never written as 0.", comment: "Format description")
                Text("Workouts hold their exercises and sets. Every exerciseID must name an exercise in the file.", comment: "Format description")
            } header: {
                Text("Values", comment: "Format description: heading")
            }
            Section {
                Text("Records are matched by id. The version with the newer updatedAt wins.", comment: "Format description")
                Text("A restore never deletes a whole workout, plan or measurement.", comment: "Format description")
                Text("Restoring the same file twice changes nothing the second time.", comment: "Format description")
                Text("The full description is in docs/IMPORT_FORMAT.md of the app's source code.", comment: "Format description")
                Text("A log from the web app cannot be imported.", comment: "Format description")
            } header: {
                Text("How a restore merges", comment: "Format description: heading")
            }
        }
        .scrollContentBackground(.hidden)
        .screenBackground()
        .accessibilityIdentifier("screen.backupFormat")
        .navigationTitle(Text("File format", comment: "Backup: title of the page about the format of the backup file"))
        .navigationBarTitleDisplayMode(.inline)
    }

    private func code(_ text: String) -> some View {
        Text(verbatim: text)
            .font(.footnote.monospaced())
            .textSelection(.enabled)
            .frame(maxWidth: .infinity, alignment: .leading)
            .environment(\.layoutDirection, .leftToRight)
    }
}

#Preview {
    NavigationStack {
        BackupFormatView()
    }
}
