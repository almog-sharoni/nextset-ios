import LiftCore
import SwiftUI

/// Test builds only: the exercise screen for made-up histories (`ProgressSamples`), so that the
/// screenshots of the UI tests show what the seeded history does not have: a whole year, lighter weeks,
/// an assistance exercise, sessions without values, very large numbers, one single session.
///
/// Reached from the Progress tab in a UI-test launch with the gallery
/// (`LaunchEnvironment.options.showsGallery`); a user never sees it, so its own texts are English and
/// not in the string catalog. Nothing here reads or writes a store.
///
/// Identifiers for UI tests: `screen.progress.samples`, one row per sample `progress.sample.<id>`.
struct ProgressSamplesView: View {
    @Environment(AppServices.self) private var services

    var body: some View {
        let now = services.now()
        List(ProgressSamples.all(now: now)) { sample in
            NavigationLink {
                ExerciseProgressContent(
                    progress: ExerciseProgress(exercise: sample.exercise, history: sample.history),
                    now: now,
                    opensWorkouts: false
                )
                .navigationTitle(Text(verbatim: sample.exercise.name))
                .navigationBarTitleDisplayMode(.inline)
            } label: {
                VStack(alignment: .leading, spacing: Theme.Spacing.xxs) {
                    Text(verbatim: sample.exercise.name)
                        .font(.body)
                    Text(verbatim: sample.title)
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
            }
            .accessibilityIdentifier("progress.sample.\(sample.id)")
        }
        .accessibilityIdentifier("screen.progress.samples")
        .navigationTitle(Text(verbatim: "Chart samples"))
        .navigationBarTitleDisplayMode(.inline)
    }
}
