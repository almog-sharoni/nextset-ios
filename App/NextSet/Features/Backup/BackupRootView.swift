import LiftData
import SwiftUI
import UniformTypeIdentifiers

/// Backup (docs/DESIGN.md 4.6): export JSON, export CSV, restore with a summary to confirm.
struct BackupRootView: View {
    @Environment(AppServices.self) private var services
    @Environment(SharedSettings.self) private var settings

    @State private var lastExport: Date?
    @State private var isWorking = false
    @State private var saving: ExportedFile?
    @State private var isSaving = false
    @State private var sharing: SharedFile?
    @State private var isImporting = false
    @State private var restore: RestoreModel?
    @State private var failure: String?
    /// UI tests only: where the file was written instead of showing the system exporter.
    @State private var testPath: String?

    private var calendar: Calendar { .current }

    var body: some View {
        List {
            exportSection
            csvSection
            restoreSection
            webLogSection
        }
        .accessibilityIdentifier(MoreDestination.backup.screenAccessibilityIdentifier)
        .navigationTitle(Text(MoreDestination.backup.title))
        .navigationBarTitleDisplayMode(.inline)
        .disabled(isWorking)
        .overlay {
            if isWorking {
                ProgressView { Text("Preparing the file…", comment: "Backup: export progress") }
                    .padding(Theme.Spacing.l)
                    .background(.regularMaterial, in: RoundedRectangle(cornerRadius: Theme.Radius.card))
            }
        }
        .onAppear { lastExport = LastBackupDate.read(settings) }
        .fileExporter(
            isPresented: $isSaving,
            document: saving,
            contentType: saving?.type ?? .json,
            defaultFilename: saving?.name
        ) { result in
            switch result {
            case .success:
                if saving?.kind == .json { recordExport() }
            case let .failure(error):
                failure = error.localizedDescription
            }
        }
        .sheet(item: $sharing) { file in
            ShareSheet(url: file.url) { completed in
                if completed, file.kind == .json { recordExport() }
                sharing = nil
            }
            .presentationDetents([.medium, .large])
        }
        .fileImporter(isPresented: $isImporting, allowedContentTypes: [.json]) { result in
            switch result {
            case let .success(url):
                restore = RestoreModel(url: url, services: services)
            case let .failure(error):
                failure = error.localizedDescription
            }
        }
        .sheet(item: $restore) { model in
            RestoreSheet(model: model)
        }
        .alert(
            Text("Something went wrong", comment: "Title shown when data could not be read or saved"),
            isPresented: Binding(get: { failure != nil }, set: { if !$0 { failure = nil } })
        ) {
            Button(role: .cancel) {} label: { Text("OK") }
        } message: {
            Text(verbatim: failure ?? "")
        }
    }

    // MARK: Sections

    private var exportSection: some View {
        Section {
            switch BackupReminder(lastExport: lastExport, now: services.now(), calendar: calendar) {
            case .never:
                ReasonLine(.warning, text: "You have not exported a backup yet.")
                    .accessibilityIdentifier("backup.reminder")
            case .old:
                ReasonLine(.warning, text: "Your last backup is more than 30 days old.")
                    .accessibilityIdentifier("backup.reminder")
            case .none:
                EmptyView()
            }
            LabeledContent {
                if let lastExport {
                    Text(verbatim: DateText.relativeDay(lastExport, now: services.now(), calendar: calendar))
                } else {
                    Text(verbatim: "–")
                        .accessibilityLabel(Text("Never", comment: "Last backup date when there is none"))
                }
            } label: {
                Text("Last backup", comment: "Backup: when the last JSON export was saved or shared")
            }
            .accessibilityElement(children: .combine)
            .accessibilityIdentifier("backup.lastExport")
            actionRow("Save everything to Files", systemImage: "folder", id: "backup.json.save") {
                export(.json, share: false)
            }
            actionRow("Share everything", systemImage: "square.and.arrow.up", id: "backup.json.share") {
                export(.json, share: true)
            }
            if let testPath {
                Text(verbatim: testPath)
                    .font(.footnote.monospaced())
                    .environment(\.layoutDirection, .leftToRight)
                    .accessibilityIdentifier("backup.savedPath")
            }
        } header: {
            Text("Export everything (JSON)", comment: "Backup: section heading")
        } footer: {
            Text("Plans, exercises, workouts, cardio, body measurements and settings. This file can be restored.", comment: "Backup: what the JSON export holds")
        }
    }

    private var csvSection: some View {
        Section {
            actionRow("Save sets to Files", systemImage: "tablecells", id: "backup.csv.save") {
                export(.csv, share: false)
            }
            actionRow("Share sets", systemImage: "square.and.arrow.up", id: "backup.csv.share") {
                export(.csv, share: true)
            }
        } header: {
            Text("Export sets (CSV)", comment: "Backup: section heading")
        } footer: {
            Text("One row per set, for a spreadsheet. Weights are in kg. A CSV file cannot be restored.", comment: "Backup: what the CSV export holds")
        }
    }

    private var restoreSection: some View {
        Section {
            actionRow("Choose a backup file", systemImage: "arrow.down.doc", id: "backup.restore") {
                chooseFile()
            }
        } header: {
            Text("Restore", comment: "Restore sheet title")
        } footer: {
            Text("You see what will change before anything is saved.", comment: "Backup: restore explanation")
        }
    }

    private var webLogSection: some View {
        Section {
            Text("Importing the old web log is not available yet. Its data can be converted to the backup format later and then restored here.", comment: "Backup: honest note about the web log import")
                .foregroundStyle(.secondary)
            NavigationLink {
                BackupFormatView()
            } label: {
                Text("Backup file format", comment: "Backup: opens the description of the file format")
            }
            .accessibilityIdentifier("backup.format")
        } header: {
            Text("Import from the web log", comment: "Backup: section heading")
        }
    }

    private func actionRow(
        _ title: LocalizedStringResource, systemImage: String, id: String, action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            Label {
                Text(title)
            } icon: {
                Image(systemName: systemImage)
            }
            .frame(maxWidth: .infinity, minHeight: Theme.Size.minHitTarget, alignment: .leading)
            .contentShape(Rectangle())
        }
        .foregroundStyle(Theme.ink)
        .accessibilityIdentifier(id)
    }

    // MARK: Actions

    private func export(_ kind: BackupFileKind, share: Bool) {
        isWorking = true
        Task {
            defer { isWorking = false }
            do {
                let now = services.now()
                let data = try await BackupExporter.data(kind, store: services.backup, now: now, calendar: calendar)
                let fileName = kind.fileName(now: now, calendar: calendar)
                if share {
                    sharing = SharedFile(kind: kind, url: try BackupExporter.writeTemporary(data, fileName: fileName))
                } else if LaunchEnvironment.isUITesting {
                    // The system exporter cannot be driven reliably by UI tests.
                    let url = try BackupExporter.writeTemporary(data, fileName: fileName, folder: "NextSetUITestExports")
                    testPath = "\(url.lastPathComponent) · \(data.count) B"
                    if kind == .json { recordExport() }
                } else {
                    saving = ExportedFile(kind: kind, name: kind.baseName(now: now, calendar: calendar), data: data)
                    isSaving = true
                }
            } catch {
                failure = String(describing: error)
            }
        }
    }

    private func chooseFile() {
        if let url = BackupTestFile.url() {
            restore = RestoreModel(url: url, services: services)
        } else {
            isImporting = true
        }
    }

    private func recordExport() {
        let now = services.now()
        LastBackupDate.write(now, to: settings)
        lastExport = now
    }
}

/// A finished export on its way to the Files app.
struct ExportedFile: FileDocument {
    static let readableContentTypes: [UTType] = [.json, .commaSeparatedText]

    var kind: BackupFileKind
    var name: String
    var data: Data

    var type: UTType { kind == .json ? .json : .commaSeparatedText }

    init(kind: BackupFileKind, name: String, data: Data) {
        self.kind = kind
        self.name = name
        self.data = data
    }

    init(configuration: ReadConfiguration) throws {
        throw CocoaError(.featureUnsupported)
    }

    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper {
        FileWrapper(regularFileWithContents: data)
    }
}

/// A temporary file handed to the share sheet.
struct SharedFile: Identifiable {
    let kind: BackupFileKind
    let url: URL
    var id: URL { url }
}

#Preview {
    NavigationStack {
        BackupRootView()
    }
    .shellPreviewEnvironment()
}
