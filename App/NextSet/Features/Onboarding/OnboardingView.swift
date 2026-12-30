import LiftCore
import LiftData
import SwiftData
import SwiftUI

/// The first-launch flow (docs/DESIGN.md 4.7): welcome, example plan or own plan, units. Nothing else is
/// asked, and no permission is requested here.
///
/// The view is shown by `RootView` until `SharedSettings.onboardingCompleted` is set, which
/// ``OnboardingSetup`` does on the last step.
struct OnboardingView: View {
    /// The steps, in order.
    enum Step: Int, CaseIterable, Sendable {
        case welcome
        case plan
        case units
    }

    @Environment(SharedSettings.self) private var settings
    @Environment(AppServices.self) private var services
    @Environment(\.locale) private var locale
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var step: Step = .welcome
    @State private var planChoice: OnboardingPlanChoice = .examplePlan
    @State private var unit: WeightUnit?
    @State private var isFailureShown = false
    @State private var failureDetails = ""
    @AccessibilityFocusState private var isTitleFocused: Bool
    /// The icon column of the welcome list; grows with the text size.
    @ScaledMetric(relativeTo: .body) private var featureIconWidth: CGFloat = 24

    /// The unit that is selected: the user's choice, else the one suggested for the region.
    private var selectedUnit: WeightUnit {
        unit ?? OnboardingSetup.suggestedUnit(for: locale)
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Theme.Spacing.l) {
                header
                switch step {
                case .welcome: welcome
                case .plan: planStep
                case .units: unitsStep
                }
            }
            .padding(.horizontal, Theme.Spacing.l)
            .padding(.top, Theme.Spacing.m)
            .padding(.bottom, Theme.Spacing.l)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .safeAreaInset(edge: .bottom) {
            footer
        }
        .opaqueStatusBar()
        .screenBackground()
        .animation(Theme.Motion.standard(reduceMotion: reduceMotion), value: step)
        .onChange(of: step) {
            isTitleFocused = true
        }
        .alert(
            Text("Setting up did not work", comment: "Onboarding: title of the alert shown when the first set-up failed"),
            isPresented: $isFailureShown
        ) {
            Button(role: .cancel) {} label: {
                Text("OK", comment: "Button: dismiss an alert")
            }
        } message: {
            Text(verbatim: failureDetails)
        }
    }

    // MARK: Header and footer

    private var header: some View {
        HStack(spacing: Theme.Spacing.s) {
            if step != .welcome {
                Button {
                    goBack()
                } label: {
                    Label {
                        Text("Back", comment: "Onboarding: go to the previous step")
                    } icon: {
                        Image(systemName: "chevron.backward")
                    }
                    .labelStyle(.iconOnly)
                    .font(.headline)
                    .minimumHitTarget()
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("onboarding.back")
            }
            Spacer(minLength: 0)
            Text(
                "Step \(step.rawValue + 1) of \(Step.allCases.count)",
                comment: "Onboarding progress, for example: Step 2 of 3"
            )
            .font(.subheadline)
            .foregroundStyle(.secondary)
            .accessibilityIdentifier("onboarding.progress")
        }
        .frame(minHeight: Theme.Size.minHitTarget)
    }

    private var footer: some View {
        Group {
            switch step {
            case .welcome, .plan:
                PrimaryButton("Continue") {
                    goForward()
                }
                .accessibilityIdentifier("onboarding.continue")
            case .units:
                PrimaryButton("Start training", systemImage: "checkmark") {
                    finish()
                }
                .accessibilityIdentifier("onboarding.done")
            }
        }
        .padding(.horizontal, Theme.Spacing.l)
        .padding(.vertical, Theme.Spacing.s)
        .background(Theme.background)
    }

    // MARK: Steps

    private var welcome: some View {
        VStack(alignment: .leading, spacing: Theme.Spacing.l) {
            Image(systemName: AppTab.today.systemImage)
                .font(.system(.largeTitle).weight(.semibold))
                .foregroundStyle(.primary)
                .accessibilityHidden(true)
            title(Text("Welcome to NextSet", comment: "Onboarding step 1 title"), identifier: "onboarding.welcome")
            Text(
                "A training log for the gym: fast between sets, clear about what to lift next.",
                comment: "Onboarding step 1: what the app is"
            )
            .foregroundStyle(.secondary)
            VStack(alignment: .leading, spacing: Theme.Spacing.m) {
                feature("checkmark.circle", text: "Log a set with one tap.")
                feature("arrow.up.right", text: "See the next weight and reps, with the reason.")
                feature("chart.line.uptrend.xyaxis", text: "Follow your progress and records.")
                feature("lock", text: "Your data stays with you. No account, no server.")
            }
        }
    }

    private var planStep: some View {
        VStack(alignment: .leading, spacing: Theme.Spacing.l) {
            title(Text("Choose your plan", comment: "Onboarding step 2 title"), identifier: "onboarding.plan")
            VStack(spacing: Theme.Spacing.s) {
                OnboardingOption(
                    title: "Start with the example plan",
                    detail: "Upper/Lower, four workouts a week. You can change everything later.",
                    isSelected: planChoice == .examplePlan
                ) {
                    planChoice = .examplePlan
                }
                .accessibilityIdentifier("onboarding.plan.example")
                OnboardingOption(
                    title: "Build my own plan",
                    detail: "Start with an empty plan and add your workouts.",
                    isSelected: planChoice == .ownPlan
                ) {
                    planChoice = .ownPlan
                }
                .accessibilityIdentifier("onboarding.plan.own")
            }
            ReasonLine(.info, text: "The exercise library is included either way.")
        }
    }

    private var unitsStep: some View {
        VStack(alignment: .leading, spacing: Theme.Spacing.l) {
            title(Text("Choose your units", comment: "Onboarding step 3 title"), identifier: "onboarding.units")
            VStack(spacing: Theme.Spacing.s) {
                ForEach(SettingsView.units, id: \.self) { option in
                    OnboardingOption(
                        title: option.localizedName,
                        detail: nil,
                        isSelected: selectedUnit == option
                    ) {
                        unit = option
                    }
                    .accessibilityIdentifier("onboarding.unit.\(option.rawValue)")
                }
            }
            ReasonLine(.info, text: "You can change this later in Settings.")
        }
    }

    private func title(_ text: Text, identifier: String) -> some View {
        text
            .font(.largeTitle.weight(.bold))
            .fixedSize(horizontal: false, vertical: true)
            .accessibilityAddTraits(.isHeader)
            .accessibilityFocused($isTitleFocused)
            .accessibilityIdentifier(identifier)
    }

    /// One line of the welcome list. The icon has a fixed column, so the texts start at the same place
    /// whatever the symbol is.
    private func feature(_ systemImage: String, text: LocalizedStringResource) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: Theme.Spacing.s) {
            Image(systemName: systemImage)
                .foregroundStyle(.secondary)
                .frame(width: featureIconWidth)
                .accessibilityHidden(true)
            Text(text)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    // MARK: Actions

    private func goForward() {
        if let next = Step(rawValue: step.rawValue + 1) {
            step = next
        }
    }

    private func goBack() {
        if let previous = Step(rawValue: step.rawValue - 1) {
            step = previous
        }
    }

    private func finish() {
        do {
            try OnboardingSetup(context: services.context, settings: settings).complete(
                plan: planChoice,
                unit: selectedUnit,
                ownPlanName: String(localized: "My plan", comment: "Name of the empty plan created by 'Build my own plan'")
            )
        } catch {
            failureDetails = String(describing: error)
            isFailureShown = true
        }
    }
}

/// One selectable option of an onboarding step: a title, an optional detail line and a selection mark.
private struct OnboardingOption: View {
    let title: LocalizedStringResource
    let detail: LocalizedStringResource?
    let isSelected: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(alignment: .firstTextBaseline, spacing: Theme.Spacing.s) {
                Image(systemName: isSelected ? Theme.Symbol.done : Theme.Symbol.open)
                    .font(.title3)
                    .foregroundStyle(isSelected ? Theme.ink : Color.secondary)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: Theme.Spacing.xxs) {
                    Text(title)
                        .font(.headline)
                        .foregroundStyle(.primary)
                    if let detail {
                        Text(detail)
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    }
                }
                .multilineTextAlignment(.leading)
                .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 0)
            }
            .padding(Theme.Spacing.m)
            .frame(maxWidth: .infinity, minHeight: Theme.Size.primaryControl, alignment: .leading)
            .background(
                Theme.cardBackground,
                in: RoundedRectangle(cornerRadius: Theme.Radius.card, style: .continuous)
            )
            .overlay {
                RoundedRectangle(cornerRadius: Theme.Radius.card, style: .continuous)
                    .strokeBorder(isSelected ? Theme.ink : Color.clear, lineWidth: 2)
            }
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}

#Preview("Onboarding") {
    OnboardingView()
        .shellPreviewEnvironment()
}

#Preview("Onboarding, Hebrew") {
    OnboardingView()
        .shellPreviewEnvironment()
        .environment(\.locale, Locale(identifier: "he"))
        .environment(\.layoutDirection, .rightToLeft)
}
