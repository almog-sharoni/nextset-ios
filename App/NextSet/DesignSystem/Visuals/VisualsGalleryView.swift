#if DEBUG
import BodyMapKit
import LiftCore
import MotionKit
import SwiftUI

/// Every visual of this folder on one screen per page, for the screenshots of `VisualsUITests`. Not part of the product:
/// debug builds show it when they are launched by the UI tests with `-uiTestingVisuals <page>`.
///
/// The numbers of sets are invented for the picture.
struct VisualsGalleryView: View {
    /// The pages. `figure/<movement id>` shows one movement.
    enum Page: String, CaseIterable {
        case figures, thumbnails, badges, map, emptyMap, strip, contrast
    }

    let page: String

    @State private var selected: MuscleGroup?

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Theme.Spacing.m) {
                Text(verbatim: "Visuals · \(page) · sample data")
                    .font(.headline)
                    .accessibilityIdentifier("visuals.title")
                content
            }
            .padding(Theme.Spacing.m)
        }
        .opaqueStatusBar()
        .screenBackground()
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("screen.visuals")
    }

    @ViewBuilder
    private var content: some View {
        if page.hasPrefix("figure/"), let movement = Movement.withID(String(page.dropFirst(7))) {
            GalleryCard { ExerciseFigureView(movement: movement) }
            // Something to scroll to.
            ForEach(0..<12, id: \.self) { number in
                GalleryCard { Text(verbatim: "Sample row \(number)").frame(minHeight: 60) }
            }
        } else {
            switch Page(rawValue: page) {
            case .figures:
                ForEach(["barbell-back-squat", "wide-grip-lat-pulldown", "db-bench-press"], id: \.self) { id in
                    if let movement = Movement.withID(id) {
                        GalleryCard { ExerciseFigureView(movement: movement, height: 200) }
                    }
                }
            case .thumbnails: thumbnails
            case .badges: badges
            case .map:
                GalleryCard { BodyMapView(sets: Self.sampleSets, selection: $selected) }
            case .emptyMap:
                GalleryCard { BodyMapView(sets: [:]) }
            case .strip: strips
            case .contrast:
                IncreasedContrast { contrastSamples }
                    .frame(height: 620)
            case nil:
                Text(verbatim: "Unknown page")
            }
        }
    }

    private static let sampleSets: [MuscleGroup: Int] = [
        .back: 17, .chest: 14, .sideDelts: 12, .quads: 12, .triceps: 10, .shoulders: 9, .biceps: 8,
        .glutes: 7, .hamstrings: 6, .rearDelts: 4, .calves: 4, .abs: 3,
    ]

    private var thumbnails: some View {
        GalleryCard {
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 64), spacing: Theme.Spacing.s)], spacing: Theme.Spacing.s) {
                ForEach(ExerciseVisual.choices) { ExerciseThumbnail(ExerciseVisual($0), size: .large) }
            }
            ForEach(ThumbnailSize.allCases, id: \.self) { size in
                HStack(spacing: Theme.Spacing.s) {
                    ExerciseThumbnail(ExerciseVisual(ExerciseVisual.choices[1]), size: size)
                    // An own exercise without a figure, and one of the group "Other".
                    ExerciseThumbnail(ExerciseVisual(exerciseID: nil, movementID: "not-a-movement", group: .chest), size: size)
                    ExerciseThumbnail(ExerciseVisual(group: .other), size: size)
                }
            }
        }
    }

    private var contrastSamples: some View {
        VStack(spacing: Theme.Spacing.s) {
            if let movement = Movement.withID("wide-grip-lat-pulldown") {
                GalleryCard { ExerciseFigureView(movement: movement, height: 240) }
            }
            GalleryCard {
                HStack(spacing: Theme.Spacing.s) {
                    ForEach([0, 11, 26], id: \.self) { ExerciseThumbnail(ExerciseVisual(ExerciseVisual.choices[$0]), size: .large) }
                    MuscleBadge(.chest, size: .large)
                }
            }
            GalleryCard { MusclesStrip(ExerciseVisual.choices.prefix(5).map { ExerciseVisual($0) }) }
        }
    }

    private var badges: some View {
        GalleryCard {
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 88), spacing: Theme.Spacing.s, alignment: .top)], spacing: Theme.Spacing.s) {
                ForEach(BodyMuscle.allCases, id: \.self) { muscle in
                    VStack(spacing: Theme.Spacing.xxs) {
                        MuscleBadge(muscle, size: .large)
                        Text(verbatim: muscle.displayName())
                            .font(.caption)
                            .multilineTextAlignment(.center)
                    }
                }
            }
            HStack(spacing: Theme.Spacing.s) {
                ForEach([SeedData.ExerciseID.wideGripLatPulldown, SeedData.ExerciseID.seatedCableRow, SeedData.ExerciseID.dbBenchPress, SeedData.ExerciseID.legPress], id: \.self) { id in
                    MuscleBadge(.of(exerciseID: id, group: .other))
                }
            }
        }
    }

    private var strips: some View {
        ForEach([0, 12, 25], id: \.self) { start in
            GalleryCard {
                MusclesStrip(ExerciseVisual.choices.dropFirst(start).prefix(5).map { ExerciseVisual($0) })
            }
        }
    }
}

/// Shows its content as with the system's Increase Contrast switch, which a UI test cannot set.
private struct IncreasedContrast<Content: View>: UIViewControllerRepresentable {
    @ViewBuilder let content: Content

    func makeUIViewController(context: Context) -> UIHostingController<Content> {
        let controller = UIHostingController(rootView: content)
        controller.view.backgroundColor = .clear
        controller.traitOverrides.accessibilityContrast = .high
        return controller
    }

    func updateUIViewController(_ controller: UIHostingController<Content>, context: Context) {}
}
#endif

/// A white sheet around a sample, so that its edges show.
private struct GalleryCard<Content: View>: View {
    @ViewBuilder let content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.Spacing.s) { content }
            .padding(Theme.Spacing.m)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Theme.surface, in: RoundedRectangle(cornerRadius: Theme.Radius.form, style: .continuous))
    }
}
