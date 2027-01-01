import LiftCore
import LiftData
import MotionKit
import SwiftUI

/// First start (docs/DESIGN.md 6.1): one page. A person, what the app does, the unit, and three ways in:
/// the example plan, an own plan, or a backup. No permission is asked here.
///
/// The view is shown by `RootView` until `SharedSettings.onboardingCompleted` is set.
///
/// Identifiers: `onboarding.welcome` (headline), `onboarding.unit.kg|lb`, `onboarding.start`,
/// `onboarding.own`, `onboarding.backup`.
struct OnboardingView: View {
    @Environment(SharedSettings.self) private var settings
    @Environment(AppServices.self) private var services
    @Environment(AppRouter.self) private var router
    @Environment(\.locale) private var locale
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    @State private var unit: WeightUnit?
    @State private var isImporting = false
    @State private var restore: RestoreModel?
    @State private var failureDetails: String?

    /// The unit that is selected: the user's choice, else the one suggested for the region.
    private var selectedUnit: WeightUnit {
        unit ?? OnboardingSetup.suggestedUnit(for: locale)
    }

    var body: some View {
        GeometryReader { proxy in
            ScrollView {
                page(height: proxy.size.height)
                    .frame(minHeight: proxy.size.height, alignment: .top)
            }
            .scrollBounceBehavior(.basedOnSize)
        }
        .opaqueStatusBar()
        .screenBackground()
        .workoutColors(.petrol)
        .fileImporter(isPresented: $isImporting, allowedContentTypes: [.json]) { result in
            switch result {
            case let .success(url): restore = RestoreModel(url: url, services: services)
            case let .failure(error): failureDetails = error.localizedDescription
            }
        }
        .sheet(item: $restore, onDismiss: nil) { model in
            RestoreSheet(model: model) { restored() }
        }
        .alert(
            Text("Setting up did not work", comment: "Onboarding: title of the alert shown when the first set-up failed"),
            isPresented: Binding(get: { failureDetails != nil }, set: { if !$0 { failureDetails = nil } })
        ) {
            Button(role: .cancel) {} label: {
                Text("OK", comment: "Button: dismiss an alert")
            }
        } message: {
            Text(verbatim: failureDetails ?? "")
        }
    }

    private func page(height: CGFloat) -> some View {
        // The plate takes what the words and buttons leave, up to the 316 of the drawing.
        let plate = dynamicTypeSize.isAccessibilitySize ? 220 : min(316, max(170, height - 484))
        return VStack(spacing: 0) {
            PlateStage(
                Movement.withID("standing-lateral-raises").map { ExerciseVisual($0) },
                size: .start.fitted(to: plate)
            )
            .padding(.top, 30)
            .padding(.bottom, 34)
            .allowsHitTesting(false)
            Text("Always know your next set", comment: "First start: headline")
                .typeStyle(.title)
                .foregroundStyle(Theme.ink)
                .balanced()
                .accessibilityAddTraits(.isHeader)
                .accessibilityIdentifier("onboarding.welcome")
            Text("The example: four workouts a week, two for the upper body, two for the legs. Change anything, any time.", comment: "First start: below the headline")
                .typeStyle(.sentence)
                .foregroundStyle(Theme.sub)
                .balanced()
                .padding(.top, 10)
            Spacer(minLength: Theme.Spacing.m)
            AdaptiveStack(spacing: 14) {
                Text("Weights in", comment: "First start: before the choice of kg or lb")
                    .typeStyle(.sentence)
                    .foregroundStyle(Theme.ink)
                UnitPicker(selection: selectedUnit, identifierPrefix: "onboarding.unit") { unit = $0 }
            }
            MainButton("Start with the example") { finish(.examplePlan) }
                .accessibilityIdentifier("onboarding.start")
                .padding(.top, 28)
            AdaptiveStack(spacing: 38) {
                TextButton("Build my own") { finish(.ownPlan) }
                    .accessibilityIdentifier("onboarding.own")
                TextButton("I have a backup") { chooseBackup() }
                    .accessibilityIdentifier("onboarding.backup")
            }
            .padding(.top, 8)
            .padding(.bottom, Theme.Spacing.xxl)
        }
        .multilineTextAlignment(.center)
        .padding(.horizontal, Theme.Spacing.margin)
        .frame(maxWidth: .infinity)
    }

    // MARK: Actions

    private func finish(_ plan: OnboardingPlanChoice) {
        do {
            // The router is shared with the tabs that appear now: "build my own" opens the empty plan.
            if plan == .ownPlan {
                router.open(.tab(.plan))
            }
            try OnboardingSetup(context: services.context, settings: settings).complete(
                plan: plan,
                unit: selectedUnit,
                ownPlanName: String(localized: "My plan", bundle: .appLanguage, comment: "Name of the empty plan created by 'Build my own plan'")
            )
        } catch {
            failureDetails = String(describing: error)
        }
    }

    private func chooseBackup() {
        if let url = BackupTestFile.url() {
            restore = RestoreModel(url: url, services: services)
        } else {
            isImporting = true
        }
    }

    /// A backup was restored: the app opens with what was in it. The unit of the backup stays.
    private func restored() {
        do {
            try SeedStore(context: services.context).installExerciseLibrary()
            if settings.defaults.object(forKey: SharedSettings.Key.firstWeekday.rawValue) == nil {
                settings.firstWeekday = Calendar.current.firstWeekday
            }
            settings.onboardingCompleted = true
        } catch {
            failureDetails = String(describing: error)
        }
    }
}

/// kg or lb, as two parts of one capsule.
struct UnitPicker: View {
    let selection: WeightUnit
    let identifierPrefix: String
    let onSelect: (WeightUnit) -> Void

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        HStack(spacing: 0) {
            ForEach(SettingsView.units, id: \.self) { unit in
                let isSelected = unit == selection
                Button { onSelect(unit) } label: {
                    Text(verbatim: unit.shortName())
                        .typeStyle(TypeStyle(size: 16, line: 20, weight: isSelected ? .semibold : .medium, growsWith: .callout))
                        .foregroundStyle(isSelected ? Theme.ink : Theme.sub)
                        .lineLimit(1)
                        .padding(.horizontal, 16)
                        .padding(.vertical, dynamicTypeSize.isAccessibilitySize ? 6 : 0)
                        // At the largest sizes the two halves share the row.
                        .frame(minWidth: 61, maxWidth: dynamicTypeSize.isAccessibilitySize ? .infinity : nil, minHeight: 38)
                        .background {
                            if isSelected {
                                Capsule().fill(Theme.chosenSegment)
                                    .shadow(color: .black.opacity(0.08), radius: 3, y: 1)
                            }
                        }
                        .contentShape(Capsule())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(Text(unit.localizedName))
                .accessibilityAddTraits(isSelected ? .isSelected : [])
                .accessibilityIdentifier("\(identifierPrefix).\(unit.rawValue)")
            }
        }
        .padding(3)
        .background(Theme.soft, in: Capsule())
    }
}

#Preview("First start") {
    OnboardingView()
        .shellPreviewEnvironment()
}
