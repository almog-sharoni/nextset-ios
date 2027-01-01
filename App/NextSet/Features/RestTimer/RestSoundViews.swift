import LiftData
import SwiftUI

extension RestSound {
    /// The name in Settings.
    var title: LocalizedStringResource {
        switch self {
        case .silent: LocalizedStringResource("No sound", comment: "Sound at the end of a rest: none")
        case .iron: LocalizedStringResource("Iron", comment: "Sound at the end of a rest: two weight plates meeting")
        case .bell: LocalizedStringResource("Ring bell", comment: "Sound at the end of a rest: the bell of a boxing ring")
        case .beeps: LocalizedStringResource("Three beeps", comment: "Sound at the end of a rest")
        case .chime: LocalizedStringResource("Chime", comment: "Sound at the end of a rest: soft notes")
        case .deep: LocalizedStringResource("Deep", comment: "Sound at the end of a rest: two low pulses")
        case .click: LocalizedStringResource("Click-click", comment: "Sound at the end of a rest: two short clicks")
        }
    }
}

/// The row "Sound" of Settings: names the chosen sound and opens ``RestSoundList``.
struct RestSoundRow: View {
    @Environment(SharedSettings.self) private var settings

    var body: some View {
        NavigationLink {
            RestSoundList()
        } label: {
            LabeledContent {
                Text(settings.restSound.title)
                    .foregroundStyle(Theme.sub)
            } label: {
                Text("Sound", comment: "Settings: play a sound when the rest timer ends")
            }
        }
        .accessibilityIdentifier("settings.restSound")
    }
}

/// The sounds at the end of a rest. A tap chooses one and plays it at once, also in silent mode; the tick
/// shows the choice.
///
/// Identifiers for UI tests: `screen.restSound`, `restSound.<raw value>` (`restSound.none`,
/// `restSound.iron`, …).
struct RestSoundList: View {
    @Environment(SharedSettings.self) private var settings
    private let player: any RestSoundPlaying

    /// Creates the list.
    /// - Parameter player: What plays the sound of a tap.
    init(player: any RestSoundPlaying = RestSoundPlayer.shared) {
        self.player = player
    }

    var body: some View {
        Form {
            Section {
                ForEach(RestSound.allCases, id: \.self) { sound in
                    row(sound)
                }
            } footer: {
                Text(
                    "A tap here always plays the sound. In silent mode a rest ends without it on the speaker or a locked iPhone. “Ring like an alarm” is heard even then, with the alarm sound of the iPhone.",
                    comment: "Below the list of sounds at the end of a rest"
                )
                .typeStyle(.small)
                .foregroundStyle(Theme.sub)
            }
            .listRowBackground(Theme.surface)
        }
        .typeStyle(.body)
        .foregroundStyle(Theme.ink)
        .scrollContentBackground(.hidden)
        .contentMargins(.top, Theme.Spacing.xs, for: .scrollContent)
        .screenBackground()
        .accessibilityIdentifier("screen.restSound")
        .navigationTitle(Text("Sound", comment: "Settings: play a sound when the rest timer ends"))
        .navigationBarTitleDisplayMode(.inline)
    }

    private func row(_ sound: RestSound) -> some View {
        let isChosen = settings.restSound == sound
        return Button {
            settings.restSound = sound
            player.preview(sound)
        } label: {
            HStack(spacing: Theme.Spacing.s) {
                Text(sound.title)
                    .frame(maxWidth: .infinity, alignment: .leading)
                Image(systemName: "checkmark")
                    .fontWeight(.semibold)
                    .foregroundStyle(WorkoutColors.petrol.text)
                    .opacity(isChosen ? 1 : 0)
                    .accessibilityHidden(true)
            }
            .frame(minHeight: Theme.Size.minHitTarget)
            .contentShape(.rect)
        }
        .accessibilityAddTraits(isChosen ? .isSelected : [])
        .accessibilityIdentifier("restSound.\(sound.rawValue)")
    }
}

#Preview("Sounds at the end of a rest") {
    NavigationStack {
        RestSoundList()
    }
    .shellPreviewEnvironment()
}
