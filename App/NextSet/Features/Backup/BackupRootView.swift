import LiftCore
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
    @State private var isChoosingCSV = false

    private var calendar: Calendar { .current }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                headline
                MainButton("Save a copy to Files", systemImage: "folder") { export(.json, share: false) }
                    .accessibilityIdentifier("backup.json.save")
                    .padding(.top, 28)
                group {
                    actionRow("Send the copy", systemImage: "square.and.arrow.up", id: "backup.json.share") {
                        export(.json, share: true)
                    }
                }
                .padding(.top, Theme.Spacing.xl)
                if let testPath {
                    Text(verbatim: testPath)
                        .font(.footnote.monospaced())
                        .environment(\.layoutDirection, .leftToRight)
                        .accessibilityIdentifier("backup.savedPath")
                }
                groupTitle(Text("Restore", comment: "Restore sheet title"))
                group {
                    actionRow("Choose a copy", systemImage: "arrow.down.doc", id: "backup.restore") { chooseFile() }
                }
                footnote("You see what changes before anything is saved.")
                // The spreadsheet and the format of the file: only for who works with them on a computer.
                groupTitle(Text("For a computer", comment: "Backup: heading of the spreadsheet and the file format"))
                group {
                    actionRow("All sets as a spreadsheet", systemImage: "tablecells", id: "backup.csv", chevron: true) {
                        isChoosingCSV = true
                    }
                    divider
                    NavigationLink {
                        BackupFormatView()
                    } label: {
                        rowLabel("File format", systemImage: "info.circle", chevron: true)
                    }
                    .buttonStyle(FadingButtonStyle())
                    .accessibilityIdentifier("backup.format")
                }
                footnote("The spreadsheet (CSV) is for reading. It can’t be restored.")
            }
            .padding(.horizontal, Theme.Spacing.margin)
            .padding(.bottom, Theme.Spacing.xl)
        }
        .screenBackground()
        .workoutColors(.petrol)
        .accessibilityIdentifier(AppDestination.backup.screenAccessibilityIdentifier)
        .navigationTitle(Text(AppDestination.backup.title))
        .navigationBarTitleDisplayMode(.inline)
        .disabled(isWorking)
        .overlay {
            if isWorking {
                ProgressView { Text("Preparing the file…", comment: "Backup: export progress") }
                    .padding(Theme.Spacing.l)
                    .background(.regularMaterial, in: RoundedRectangle(cornerRadius: Theme.Radius.form))
            }
        }
        .onAppear { lastExport = LastBackupDate.read(settings) }
        .confirmationDialog(Text("All sets as a spreadsheet"), isPresented: $isChoosingCSV) {
            Button {
                export(.csv, share: false)
            } label: {
                Text("Save to Files", comment: "Button: save the spreadsheet to the Files app")
            }
            .accessibilityIdentifier("backup.csv.save")
            Button {
                export(.csv, share: true)
            } label: {
                Text("Send it", comment: "Button: share the spreadsheet")
            }
            .accessibilityIdentifier("backup.csv.share")
        }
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

    // MARK: Parts

    private var headline: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(verbatim: BackupAge.headline(lastExport: lastExport, now: services.now(), calendar: calendar))
                .typeStyle(.largeSheetTitle)
                .foregroundStyle(Theme.ink)
                .balanced()
                .accessibilityAddTraits(.isHeader)
                .accessibilityIdentifier("backup.lastExport")
            Group {
                if AppConfiguration.isICloudEnabled {
                    Text("A copy keeps it safe if the phone is lost.", comment: "Backup: why, with iCloud on")
                } else {
                    Text(
                        "Everything is on this iPhone only. A copy holds your workouts, plans, own exercises and weight.",
                        comment: "Backup: why a copy, and what is in it"
                    )
                }
            }
            .typeStyle(.sentence)
            .foregroundStyle(Theme.sub)
            .balanced()
        }
        .padding(.top, Theme.Spacing.m)
    }

    private func group(@ViewBuilder content: () -> some View) -> some View {
        VStack(spacing: 0) { content() }
            .cardBackground()
    }

    private func groupTitle(_ title: Text) -> some View {
        title
            .typeStyle(.group)
            .foregroundStyle(Theme.sub)
            .padding(.horizontal, 16)
            .padding(.top, Theme.Spacing.xl)
            .padding(.bottom, Theme.Spacing.xs)
            .accessibilityAddTraits(.isHeader)
    }

    private var divider: some View {
        RowLine().padding(.leading, 18)
    }

    private func footnote(_ text: LocalizedStringResource) -> some View {
        Text(text)
            .typeStyle(.small)
            .foregroundStyle(Theme.sub)
            .padding(.horizontal, 18)
            .padding(.top, 7)
    }

    private func actionRow(
        _ title: LocalizedStringResource, systemImage: String, id: String, chevron: Bool = false,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            rowLabel(title, systemImage: systemImage, chevron: chevron)
        }
        .buttonStyle(FadingButtonStyle())
        .accessibilityIdentifier(id)
    }

    private func rowLabel(_ title: LocalizedStringResource, systemImage: String, chevron: Bool) -> some View {
        HStack(spacing: Theme.Spacing.m) {
            Image(systemName: systemImage)
                .foregroundStyle(WorkoutColors.petrol.text)
                .frame(width: 22)
                .accessibilityHidden(true)
            Text(title)
                .typeStyle(.body)
                .foregroundStyle(Theme.ink)
                .multilineTextAlignment(.leading)
                .frame(maxWidth: .infinity, alignment: .leading)
            if chevron {
                Image(systemName: "chevron.forward")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(Theme.faint)
                    .accessibilityHidden(true)
            }
        }
        .padding(.horizontal, 18)
        .padding(.vertical, 6)
        .frame(minHeight: 52)
        .contentShape(.rect)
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
