import LiftCore
import LiftData
import SwiftUI

/// The preview of one workout of the plan: its exercises with last results and suggestions, and
/// **Start workout** (docs/DESIGN.md 4.1 "tap → workout preview"). Any workout of the plan can be
/// started on any day from here.
///
/// Nothing is stored to show the preview: the rows come from `WorkoutStore.previews`, which builds the
/// workout that **Start workout** would store. The sheet reads by itself and reads again when a store
/// or the "not feeling well" switch changes.
///
/// While another workout is open, nothing can be started: the sheet says so. The preview of the
/// workout that is open offers **Resume workout** instead.
///
/// Identifiers: `today.preview.sheet` (the state line at the top), `today.preview.exercise.<index>.<direction>`,
/// `today.preview.increaseNotice`, `today.preview.notFeelingWell`, `today.preview.start`,
/// `today.preview.resume`, `today.preview.blocked`, `today.preview.close`.
struct TodayPreviewSheet: View {
    private let planDayID: UUID
    private let onStart: (UUID) -> Void
    private let onResume: () -> Void

    @Environment(AppServices.self) private var services
    @Environment(SharedSettings.self) private var settings
    @Environment(\.dismiss) private var dismiss

    @State private var content: TodayContent?
    @State private var failure: (any Error)?

    /// Creates the sheet.
    /// - Parameters:
    ///   - planDayID: The plan day to preview.
    ///   - onStart: Called with the plan day when **Start workout** is tapped. The caller closes the
    ///     sheet and starts the workout.
    ///   - onResume: Called when **Resume workout** is tapped. The caller closes the sheet and brings
    ///     the open workout to the front.
    init(planDayID: UUID, onStart: @escaping (UUID) -> Void, onResume: @escaping () -> Void) {
        self.planDayID = planDayID
        self.onStart = onStart
        self.onResume = onResume
    }

    private var reloadToken: TodayReloadToken {
        let changes = services.changes
        return TodayReloadToken(
            openWorkout: changes.openWorkout,
            history: changes.history,
            cardio: changes.cardio,
            plans: changes.plans,
            exercises: changes.exercises,
            body: changes.body,
            notFeelingWell: settings.notFeelingWell,
            firstWeekday: settings.firstWeekday,
            refresh: 0
        )
    }

    private var status: PlanDayStatus? {
        content?.status(of: planDayID)
    }

    private var preview: PlanDayPreview? {
        content?.preview(of: planDayID)
    }

    /// `true` while a workout other than this one is open.
    private var isBlocked: Bool {
        guard let content, content.openWorkout != nil else { return false }
        return status?.state != .inProgress
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: Theme.Spacing.m) {
                    if let failure {
                        ErrorState(failure) { reload() }
                    } else if let content, let status, let preview {
                        stateLine(status)
                        Card(padding: 0) {
                            TodayExerciseList(preview: preview, now: content.now, identifierPrefix: "today.preview")
                                .padding(.horizontal, Theme.Spacing.m)
                                .padding(.vertical, Theme.Spacing.xxs)
                        }
                        if content.openWorkout == nil {
                            TodayNotFeelingWellCard(identifier: "today.preview.notFeelingWell")
                        }
                    } else if content != nil {
                        EmptyState(
                            systemImage: "questionmark.folder",
                            title: "Workout not found",
                            message: "It may have been deleted."
                        )
                    } else {
                        ProgressView()
                            .frame(maxWidth: .infinity, minHeight: 120)
                    }
                }
                .padding(.horizontal, Theme.Spacing.m)
                .padding(.top, Theme.Spacing.xs)
                .padding(.bottom, Theme.Spacing.l)
            }
            .screenBackground()
            .navigationTitle(Text(verbatim: status?.planDay.name ?? ""))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button {
                        dismiss()
                    } label: {
                        Text("Close", comment: "Button: close a sheet that only shows something")
                    }
                    .accessibilityIdentifier("today.preview.close")
                }
            }
            .safeAreaInset(edge: .bottom, spacing: 0) {
                if failure == nil, let status {
                    action(for: status)
                }
            }
        }
        .onAppear { reload() }
        .onChange(of: reloadToken) { reload() }
    }

    // MARK: Parts

    /// Weekday and state of the plan day: "Sunday · Open".
    private func stateLine(_ status: PlanDayStatus) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: Theme.Spacing.xs) {
            Image(systemName: TodayText.stateSymbol(status.state))
                .foregroundStyle(status.state == .done ? Theme.positive : Color.secondary)
                .accessibilityHidden(true)
            Text(
                verbatim: TodayText.weekday(of: status.planDay, style: .full)
                    + TodayText.separator
                    + TodayText.stateName(status.state)
            )
            .fixedSize(horizontal: false, vertical: true)
        }
        .font(.subheadline.weight(.medium))
        .foregroundStyle(.secondary)
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("today.preview.sheet")
    }

    @ViewBuilder
    private func action(for status: PlanDayStatus) -> some View {
        let plate = PlateColor(hex: status.planDay.colorHex)
        VStack(spacing: Theme.Spacing.xs) {
            if status.state == .inProgress {
                PrimaryButton("Resume workout", systemImage: "play.fill", plate: plate) {
                    onResume()
                }
                .accessibilityIdentifier("today.preview.resume")
            } else {
                if isBlocked {
                    ReasonLine(.info, text: "Finish the open workout before you start another one.")
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .accessibilityIdentifier("today.preview.blocked")
                }
                PrimaryButton("Start workout", systemImage: "play.fill", plate: plate) {
                    onStart(planDayID)
                }
                .disabled(isBlocked)
                .accessibilityIdentifier("today.preview.start")
            }
        }
        .modifier(TodayPinnedBar())
    }

    // MARK: Reading

    private func reload() {
        do {
            content = try TodayController(services: services).load()
            failure = nil
        } catch {
            content = nil
            failure = error
        }
    }
}

#Preview("Workout preview") {
    TodayPreviewSheet(planDayID: SeedData.PlanID.upperA, onStart: { _ in }, onResume: {})
        .shellPreviewEnvironment()
}
