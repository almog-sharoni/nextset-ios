import SwiftUI

/// The system's switch. Without a workout its track is white in dark appearance, where the system's white knob would
/// vanish; there a dark knob lies over it (docs/DESIGN.md 2.2, "switch on").
///
/// For a `Toggle` that is drawn as a switch: `.toggleStyle(.nextSet)`. Not for one in a menu.
struct NextSetSwitchStyle: ToggleStyle {
    func makeBody(configuration: Configuration) -> some View {
        Styled(configuration: configuration)
    }

    private struct Styled: View {
        let configuration: Configuration
        @Environment(\.workoutColors) private var colors
        @Environment(\.colorScheme) private var colorScheme
        @Environment(\.accessibilityReduceMotion) private var reduceMotion

        var body: some View {
            Toggle(configuration)
                .toggleStyle(.switch)
                .overlay(alignment: .trailing) {
                    // The knob of the system's switch: 37 x 24, 2 from the end of the track.
                    if colors == .plain, colorScheme == .dark {
                        Capsule().fill(colors.onPlate)
                            .frame(width: 37, height: 24)
                            .padding(.trailing, 2)
                            .opacity(configuration.isOn ? 1 : 0)
                            .animation(Theme.Motion.standard(reduceMotion: reduceMotion), value: configuration.isOn)
                            .allowsHitTesting(false)
                            .accessibilityHidden(true)
                    }
                }
        }
    }
}

extension ToggleStyle where Self == NextSetSwitchStyle {
    static var nextSet: NextSetSwitchStyle { NextSetSwitchStyle() }
}
