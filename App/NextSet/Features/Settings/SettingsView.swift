import LiftCore
import LiftData
import SwiftUI
import UIKit

/// The Settings screen (docs/DESIGN.md 4.6): units, first weekday, timer sound, haptics, language.
///
/// Every change is written to `SharedSettings` immediately; there is no Save button. The language is
/// not an app setting: the row opens the app's page in the system settings, where iOS offers the
/// per-app language. The appearance follows the system.
struct SettingsView: View {
    @Environment(SharedSettings.self) private var settings
    @Environment(\.locale) private var locale
    @Environment(\.openURL) private var openURL

    var body: some View {
        @Bindable var settings = settings

        Form {
            Section {
                ForEach(SettingsView.units, id: \.self) { unit in
                    SelectionRow(
                        title: unit.localizedName,
                        isSelected: settings.weightUnit == unit,
                        identifier: "settings.unit.\(unit.rawValue)"
                    ) {
                        settings.weightUnit = unit
                    }
                }
            } header: {
                Text("Weight unit", comment: "Settings section: kg or lb")
            } footer: {
                Text(
                    "Changing the unit changes how weights are shown. What you logged stays the same.",
                    comment: "Settings: explanation below the weight unit"
                )
            }

            Section {
                Picker(selection: $settings.firstWeekday) {
                    ForEach(1...7, id: \.self) { weekday in
                        Text(verbatim: SettingsView.weekdayName(weekday, locale: locale)).tag(weekday)
                    }
                } label: {
                    Text("Week starts on", comment: "Settings: the first day of the week")
                }
                .accessibilityIdentifier("settings.firstWeekday")
            } header: {
                Text("Calendar", comment: "Settings section: first weekday")
            }

            Section {
                Toggle(isOn: $settings.timerSoundOn) {
                    Text("Timer sound", comment: "Settings: play a sound when the rest timer ends")
                }
                .accessibilityIdentifier("settings.timerSound")
                Toggle(isOn: $settings.hapticsOn) {
                    Text("Haptics", comment: "Settings: vibration feedback")
                }
                .accessibilityIdentifier("settings.haptics")
                // Hints when notifications or Live Activities are off for the app; nothing otherwise.
                RestTimerSettingsRows()
            } header: {
                Text("Sound and haptics", comment: "Settings section")
            }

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
                            .foregroundStyle(.primary)
                    }
                }
                .accessibilityHint(Text("Opens the system settings", comment: "VoiceOver hint of the language row"))
                .accessibilityIdentifier("settings.language")

                LabeledContent {
                    Text("Follows the system", comment: "Settings: value of the appearance row (light or dark mode)")
                } label: {
                    Text("Appearance", comment: "Settings: light or dark mode")
                }
                .accessibilityIdentifier("settings.appearance")
            } header: {
                Text("Language and appearance", comment: "Settings section")
            } footer: {
                Text(
                    "The language is chosen in the system settings of the app.",
                    comment: "Settings: explanation below the language row"
                )
            }

            Section {
                row(.backup)
                row(.about)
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
        }
        .accessibilityIdentifier(AppDestination.settings.screenAccessibilityIdentifier)
        .navigationTitle(Text(AppDestination.settings.title))
        .navigationBarTitleDisplayMode(.inline)
    }

    private func row(_ destination: AppDestination) -> some View {
        NavigationLink(value: destination) { Text(destination.title) }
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

/// A row that selects one of several options: the title and a checkmark when selected.
private struct SelectionRow: View {
    let title: LocalizedStringResource
    let isSelected: Bool
    let identifier: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: Theme.Spacing.s) {
                Text(title)
                    .foregroundStyle(.primary)
                Spacer(minLength: Theme.Spacing.xs)
                if isSelected {
                    Image(systemName: "checkmark")
                        .font(.body.weight(.semibold))
                        .accessibilityHidden(true)
                }
            }
            .contentShape(Rectangle())
        }
        .accessibilityAddTraits(isSelected ? .isSelected : [])
        .accessibilityIdentifier(identifier)
    }
}

#Preview("Settings") {
    NavigationStack {
        SettingsView()
    }
    .shellPreviewEnvironment()
}

#Preview("Settings, Hebrew") {
    NavigationStack {
        SettingsView()
    }
    .shellPreviewEnvironment()
    .environment(\.locale, Locale(identifier: "he"))
    .environment(\.layoutDirection, .rightToLeft)
}
