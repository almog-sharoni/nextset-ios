import LiftCore
import LiftData
import SwiftUI

/// Settings (docs/DESIGN.md 6.4): units, first day of the week, what happens when a rest is over, language
/// and appearance, backup and about.
///
/// Every change is written to `SharedSettings` immediately; there is no Save button. The language is chosen
/// here (``LanguagePicker``) and changes at once. The appearance follows the system.
struct SettingsView: View {
    @Environment(SharedSettings.self) private var settings
    @Environment(AppServices.self) private var services
    @Environment(\.locale) private var locale
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    /// The symbols grow with the text; their column grows with them.
    @ScaledMetric(relativeTo: .body) private var iconWidth: CGFloat = 24

    @State private var lastExport: Date?
    /// The dot on Today's gear is on: the backup row stands first and says so.
    @State private var isBackupDue = false

    var body: some View {
        @Bindable var settings = settings

        Form {
            if isBackupDue {
                Section { dueBackupRow }
                    .listRowBackground(Theme.surface)
            }

            Section {
                AdaptiveStack(spacing: Theme.Spacing.s) {
                    Text("Weights in", comment: "First start: before the choice of kg or lb")
                        .frame(maxWidth: .infinity, alignment: .leading)
                    UnitPicker(selection: settings.weightUnit, identifierPrefix: "settings.unit") {
                        settings.weightUnit = $0
                    }
                }
                Picker(selection: $settings.firstWeekday) {
                    ForEach(1...7, id: \.self) { weekday in
                        Text(verbatim: SettingsView.weekdayName(weekday, locale: locale)).tag(weekday)
                    }
                } label: {
                    Text("Week starts on", comment: "Settings: the first day of the week")
                }
                .tint(Theme.sub)
                .accessibilityIdentifier("settings.firstWeekday")
            } footer: {
                Text(
                    "Changing the unit only changes how weights are shown.",
                    comment: "Settings: explanation below the weight unit"
                )
                .typeStyle(.small)
                .foregroundStyle(Theme.sub)
            }
            .listRowBackground(Theme.surface)

            Section {
                RestSoundRow()
                Toggle(isOn: $settings.hapticsOn) {
                    Text("Vibration", comment: "Settings: vibration feedback")
                }
                .toggleStyle(.nextSet)
                .accessibilityIdentifier("settings.haptics")
                // The loud alert, and hints when notifications or Live Activities are off.
                RestTimerSettingsRows()
            } header: {
                Text("When the rest is over", comment: "Settings section")
                    .typeStyle(.group)
                    .foregroundStyle(Theme.sub)
                    .textCase(nil)
            }
            .listRowBackground(Theme.surface)

            Section {
                row(.reminders, title: "Reminders", systemImage: "bell") {
                    remindersValue
                        .foregroundStyle(Theme.sub)
                }
            }
            .listRowBackground(Theme.surface)

            Section {
                LanguagePicker()

                LabeledContent {
                    Text("Like the iPhone", comment: "Settings: value of the appearance row (light or dark mode)")
                } label: {
                    Text("Light or dark", comment: "Settings: light or dark mode")
                }
                .accessibilityIdentifier("settings.appearance")
            }
            .listRowBackground(Theme.surface)

            Section {
                NavigationLink {
                    HowItWorksView()
                } label: {
                    HStack(spacing: Theme.Spacing.s) {
                        Image(systemName: "play.fill")
                            .foregroundStyle(WorkoutColors.plain.text)
                            .frame(width: iconWidth)
                            .accessibilityHidden(true)
                        Text(verbatim: WorkoutText.howItWorks())
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                }
                .accessibilityIdentifier("open.howItWorks")
                if !isBackupDue {
                    row(.backup, title: "Backup and restore", systemImage: "archivebox") {
                        if let lastExport {
                            Text(verbatim: DateText.day(lastExport, relativeTo: services.now()))
                                .foregroundStyle(Theme.sub)
                        }
                    }
                }
                row(.about, title: "About", systemImage: "info.circle") { EmptyView() }
                if LaunchEnvironment.options.showsGallery {
                    // Test launches only: the views the features share.
                    NavigationLink {
                        SeamGalleryView()
                    } label: {
                        Text(verbatim: "Seams")
                    }
                    .accessibilityIdentifier("open.seams")
                }
            }
            .listRowBackground(Theme.surface)

            #if DEBUG
            Section {
                NavigationLink {
                    Body3DTrialPage()
                } label: {
                    HStack(spacing: Theme.Spacing.s) {
                        Image(systemName: "figure.strengthtraining.traditional")
                            .foregroundStyle(WorkoutColors.plain.text)
                            .frame(width: iconWidth)
                            .accessibilityHidden(true)
                        Text("Try the 3D body").frame(maxWidth: .infinity, alignment: .leading)
                    }
                }
                .accessibilityIdentifier("open.body3DTrial")
            }
            .listRowBackground(Theme.surface)
            #endif
        }
        .typeStyle(.body)
        .foregroundStyle(Theme.ink)
        .workoutColors(.plain)
        .scrollContentBackground(.hidden)
        .contentMargins(.top, Theme.Spacing.xs, for: .scrollContent)
        .screenBackground()
        .accessibilityIdentifier(AppDestination.settings.screenAccessibilityIdentifier)
        .navigationTitle(Text(AppDestination.settings.title))
        .navigationBarTitleDisplayMode(.inline)
        // Also when the person comes back from saving a backup.
        .onAppear {
            lastExport = LastBackupDate.read(settings)
            isBackupDue = Self.isBackupDue(services, lastExport: lastExport)
        }
    }

    private var dueBackupRow: some View {
        NavigationLink(value: AppDestination.backup) {
            HStack(spacing: Theme.Spacing.s) {
                Circle()
                    .fill(WorkoutColors.plain.plate)
                    .frame(width: 10, height: 10)
                    .frame(width: iconWidth)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 2) {
                    Text(verbatim: BackupAge.headline(lastExport: lastExport, now: services.now(), calendar: .current))
                    Text("Save a copy of your log", comment: "Settings: under the title of a backup that is due")
                        .typeStyle(.second)
                        .foregroundStyle(Theme.sub)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .accessibilityIdentifier(AppDestination.backup.entryAccessibilityIdentifier)
    }

    /// The rule of the gear on Today. When the log cannot be read, nothing is claimed.
    static func isBackupDue(_ services: AppServices, lastExport: Date?) -> Bool {
        (try? TodayController(services: services).load())?.isBackupOverdue(lastExport: lastExport) == true
    }

    /// On, off, or why a reminder that is on does not come.
    private var remindersValue: Text {
        guard services.reminders.isAnyOn else {
            return Text("Off", comment: "Settings: value of the reminders row")
        }
        return services.reminders.permission == .denied
            ? Text("Notifications are off", comment: "Settings: hint that the app may not show notifications")
            : Text("On", comment: "Settings: value of the reminders row")
    }

    private func row(
        _ destination: AppDestination, title: LocalizedStringResource, systemImage: String,
        @ViewBuilder value: () -> some View
    ) -> some View {
        NavigationLink(value: destination) {
            HStack(spacing: Theme.Spacing.s) {
                Image(systemName: systemImage)
                    .foregroundStyle(WorkoutColors.plain.text)
                    .frame(width: iconWidth)
                    .accessibilityHidden(true)
                // At the accessibility text sizes the value stands below the name.
                if dynamicTypeSize.isAccessibilitySize {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(title)
                        value()
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                } else {
                    Text(title)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    value()
                }
            }
        }
        .accessibilityIdentifier(destination.entryAccessibilityIdentifier)
    }

    /// The units offered, in display order.
    static let units: [WeightUnit] = [.kg, .lb]

    /// The name of a weekday in the given locale.
    /// - Parameters:
    ///   - weekday: 1 (Sunday) … 7 (Saturday), as in `Calendar` and `SharedSettings.firstWeekday`.
    ///   - locale: The language of the name.
    /// - Returns: The stand-alone name ("Sunday", "יום ראשון"); empty for a number outside 1…7.
    static func weekdayName(_ weekday: Int, locale: Locale) -> String {
        var calendar = Calendar(identifier: .gregorian)
        calendar.locale = locale
        let names = calendar.standaloneWeekdaySymbols
        guard (1...names.count).contains(weekday) else { return "" }
        return names[weekday - 1]
    }
}

#Preview("Settings") {
    NavigationStack {
        SettingsView()
    }
    .shellPreviewEnvironment()
}
