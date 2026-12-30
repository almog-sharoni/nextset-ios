import LiftCore
import LiftData
import SwiftUI
import UIKit

/// Settings (docs/DESIGN.md 6.4): units, first day of the week, what happens when a rest is over, language
/// and appearance, backup and about.
///
/// Every change is written to `SharedSettings` immediately; there is no Save button. The language is
/// not an app setting: the row opens the app's page in the system settings, where iOS offers the
/// per-app language. The appearance follows the system.
struct SettingsView: View {
    @Environment(SharedSettings.self) private var settings
    @Environment(AppServices.self) private var services
    @Environment(\.locale) private var locale
    @Environment(\.openURL) private var openURL

    @State private var lastExport: Date?

    var body: some View {
        @Bindable var settings = settings

        Form {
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
                Toggle(isOn: $settings.timerSoundOn) {
                    Text("Sound", comment: "Settings: play a sound when the rest timer ends")
                }
                .accessibilityIdentifier("settings.timerSound")
                Toggle(isOn: $settings.hapticsOn) {
                    Text("Vibration", comment: "Settings: vibration feedback")
                }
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
                Button {
                    if let url = URL(string: UIApplication.openSettingsURLString) {
                        openURL(url)
                    }
                } label: {
                    LabeledContent {
                        HStack(spacing: Theme.Spacing.xs) {
                            Text(verbatim: SettingsView.currentLanguageName())
                            Image(systemName: "arrow.up.forward")
                                .imageScale(.small)
                                .accessibilityHidden(true)
                        }
                    } label: {
                        Text("Language", comment: "Settings: the app's language")
                            .foregroundStyle(Theme.ink)
                    }
                }
                .accessibilityHint(Text("Opens the system settings", comment: "VoiceOver hint of the language row"))
                .accessibilityIdentifier("settings.language")

                LabeledContent {
                    Text("Like the iPhone", comment: "Settings: value of the appearance row (light or dark mode)")
                } label: {
                    Text("Light or dark", comment: "Settings: light or dark mode")
                }
                .accessibilityIdentifier("settings.appearance")
            }
            .listRowBackground(Theme.surface)

            Section {
                row(.backup, title: "Backup and restore", systemImage: "archivebox") {
                    if let lastExport {
                        Text(verbatim: DateText.day(lastExport, relativeTo: services.now()))
                            .foregroundStyle(Theme.sub)
                    }
                }
                row(.about, title: "About NextSet", systemImage: "info.circle") { EmptyView() }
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
        }
        .typeStyle(.body)
        .foregroundStyle(Theme.ink)
        .tint(WorkoutColors.petrol.plate)
        .scrollContentBackground(.hidden)
        .contentMargins(.top, Theme.Spacing.xs, for: .scrollContent)
        .screenBackground()
        .accessibilityIdentifier(AppDestination.settings.screenAccessibilityIdentifier)
        .navigationTitle(Text(AppDestination.settings.title))
        .navigationBarTitleDisplayMode(.inline)
        .onAppear { lastExport = LastBackupDate.read(settings) }
    }

    private func row(
        _ destination: AppDestination, title: LocalizedStringResource, systemImage: String,
        @ViewBuilder value: () -> some View
    ) -> some View {
        NavigationLink(value: destination) {
            HStack(spacing: Theme.Spacing.s) {
                Image(systemName: systemImage)
                    .foregroundStyle(WorkoutColors.petrol.text)
                    .frame(width: 24)
                    .accessibilityHidden(true)
                Text(title)
                    .frame(maxWidth: .infinity, alignment: .leading)
                value()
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

    /// The name of the language the app is shown in, in that language: "English", "עברית".
    static func currentLanguageName(bundle: Bundle = .main) -> String {
        let code = bundle.preferredLocalizations.first ?? "en"
        return Locale(identifier: code).localizedString(forLanguageCode: code) ?? code
    }
}

#Preview("Settings") {
    NavigationStack {
        SettingsView()
    }
    .shellPreviewEnvironment()
}
