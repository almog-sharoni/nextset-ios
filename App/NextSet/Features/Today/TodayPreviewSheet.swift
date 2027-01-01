import LiftCore
import LiftData
import SwiftUI

/// The list of one workout of the plan (docs/DESIGN.md 6.1): every exercise with today's weight and reps
/// and last time's, **Start** and a pencil that opens the workout in the plan. Any workout can be started
/// on any day; while one is open, its list offers **Continue**.
///
/// Nothing is stored to show the list: the rows come from `WorkoutStore.previews`, which builds the
/// workout that **Start** would store.
///
/// Identifiers: `today.preview.sheet` (the header), `today.preview.exercise.<index>.<direction>`,
/// `today.preview.start`, `today.preview.resume`,
/// `today.preview.blocked`, `today.preview.edit`, `sheet.close`.
struct TodayPreviewSheet: View {
    let planDayID: UUID
    let onStart: (UUID) -> Void
    let onResume: () -> Void

    @Environment(AppServices.self) private var services
    @Environment(SharedSettings.self) private var settings
    @Environment(\.dismiss) private var dismiss

    @State private var content: TodayContent?
    @State private var failure: (any Error)?
    @State private var isEditing = false
    /// The exercise whose page is open on top of the list.
    @State private var howTo: UUID?

    private var status: PlanDayStatus? { content?.status(of: planDayID) }
    private var preview: PlanDayPreview? { content?.preview(of: planDayID) }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    if let failure {
                        ErrorState(failure) { reload() }
                    } else if let content, let preview {
                        header(content, preview)
                        list(content, preview)
                    } else if content != nil {
                        SheetHeader("Workout not found", second: "It may have been deleted.") { dismiss() }
                    }
                }
                .padding(.horizontal, Theme.Spacing.margin)
                .padding(.bottom, Theme.Spacing.m)
            }
            .screenBackground()
            .toolbar(.hidden, for: .navigationBar)
            .safeAreaInset(edge: .bottom, spacing: 0) {
                if failure == nil, let status {
                    action(for: status)
                }
            }
            .navigationDestination(item: $howTo) { ExerciseDetailView(exerciseID: $0) }
            .navigationDestination(isPresented: $isEditing) {
                PlanDayView(dayID: planDayID, onStart: { onStart(planDayID) }, onContinue: onResume)
            }
        }
        .workoutColors(WorkoutColors(hex: status?.planDay.colorHex ?? ""))
        .presentationDragIndicator(.visible)
        .undoToastHost(bottomClearance: 90)
        .onAppear { reload() }
        .onChange(of: services.changes.plans) { reload() }
        .onChange(of: services.changes.exercises) { reload() }
    }

    // MARK: Parts

    private func header(_ content: TodayContent, _ preview: PlanDayPreview) -> some View {
        let size = TodayDay(content).size(of: planDayID)
        return SheetHeader(
            verbatim: preview.planDay.name,
            second: TodayText.setSentence(sets: size.sets, minutes: size.minutes)
        ) { dismiss() }
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("today.preview.sheet")
    }

    private func list(_ content: TodayContent, _ preview: PlanDayPreview) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            let missing = preview.missingExerciseItemIDs.count
            if missing > 0 {
                note(missing == 1
                    ? String(localized: "1 exercise is no longer there.", bundle: .appLanguage, comment: "Workout list: a planned exercise that was deleted")
                    : String(localized: "\(missing) exercises are no longer there.", bundle: .appLanguage, comment: "Workout list: planned exercises that were deleted"))
            }
            if preview.items.isEmpty {
                Text("No exercises in this workout yet", comment: "Today: a workout day of the plan without exercises")
                    .typeStyle(.sentence)
                    .foregroundStyle(Theme.sub)
                    .padding(.top, Theme.Spacing.l)
            }
            ForEach(Array(preview.items.enumerated()), id: \.element.id) { index, item in
                Button {
                    howTo = item.exercise.id
                } label: {
                    HStack(spacing: Theme.Spacing.xs) {
                        TodayListRow(item: item, unit: settings.weightUnit)
                        RowChevron()
                    }
                    .contentShape(.rect)
                }
                .buttonStyle(FadingButtonStyle())
                .accessibilityIdentifier("today.preview.exercise.\(index).\(TodayText.directionName(of: item))")
            }
        }
        .padding(.top, Theme.Spacing.s)
    }

    private func note(_ text: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: Theme.Spacing.xs) {
            Image(systemName: "info.circle").accessibilityHidden(true)
            Text(verbatim: text).fixedSize(horizontal: false, vertical: true)
        }
        .typeStyle(.second)
        .foregroundStyle(Theme.sub)
        .padding(.vertical, Theme.Spacing.xs)
        .accessibilityElement(children: .combine)
    }

    private func action(for status: PlanDayStatus) -> some View {
        let isOpen = content?.openWorkout != nil
        return VStack(spacing: Theme.Spacing.xs) {
            if isOpen, status.state != .inProgress {
                Text("Another workout is open.", comment: "Workout list: why it cannot be started")
                    .typeStyle(.second)
                    .foregroundStyle(Theme.sub)
                    .accessibilityIdentifier("today.preview.blocked")
            }
            HStack(spacing: 10) {
                if isOpen {
                    MainButton("Continue") { onResume() }
                        .accessibilityIdentifier("today.preview.resume")
                } else {
                    MainButton("Start") { onStart(planDayID) }
                        .accessibilityIdentifier("today.preview.start")
                }
                RoundButton("Change this workout in the plan", systemImage: "pencil", size: 60) { isEditing = true }
                    .accessibilityIdentifier("today.preview.edit")
            }
        }
        .padding(.horizontal, Theme.Spacing.margin)
        .padding(.vertical, Theme.Spacing.xs)
        .background(Theme.page)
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

/// One exercise of the list: picture, name, today's set and last time's, and how much heavier.
///
/// The row is one accessibility element; the sheet makes it a button that opens the exercise.
struct TodayListRow: View {
    let item: PlanItemPreview
    let unit: WeightUnit

    @Environment(\.workoutColors) private var colors

    var body: some View {
        AdaptiveStack(spacing: 14) {
            PersonCircle(ExerciseVisual(item.exercise))
            HStack(alignment: .center, spacing: Theme.Spacing.xs) {
                VStack(alignment: .leading, spacing: 1) {
                    Text(verbatim: item.exercise.name)
                        .typeStyle(.body)
                        .foregroundStyle(Theme.ink)
                    ForEach(Array(lines.enumerated()), id: \.offset) { index, line in
                        Text(verbatim: line)
                            .typeStyle(.second)
                            // Two lines: today in ink, last time below it in grey.
                            .foregroundStyle(lines.count > 1 && index == 0 ? Theme.ink : Theme.sub)
                    }
                }
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
                if let increase {
                    HStack(spacing: 3) {
                        Image(systemName: "arrow.up").font(.system(size: 14, weight: .bold))
                        Text(verbatim: increase).typeStyle(TypeStyle(size: 15, line: 20, weight: .semibold, growsWith: .subheadline))
                    }
                    .foregroundStyle(colors.text)
                }
            }
        }
        .padding(.vertical, 8)
        .frame(minHeight: Theme.Size.row)
        .accessibilityElement(children: .combine)
    }

    /// The first set that counts, as it would be started.
    private var today: SetRecord? {
        item.entry.sets.sorted { $0.order < $1.order }.first { $0.type != .warmup }
    }

    private var lines: [String] {
        TodayText.listLines(
            weightKg: today?.weightKg,
            reps: today?.reps,
            lastWeightKg: item.lastResult?.topWeightKg,
            lastReps: item.lastResult?.repsAtTopWeight.first ?? nil,
            hasLast: item.lastResult != nil,
            perHand: item.exercise.loadType == .perHand,
            isBodyweight: item.exercise.equipment == .bodyweight,
            isHelp: item.exercise.loadType == .assistance,
            unit: unit
        )
    }

    private var increase: String? {
        guard item.suggestion?.isIncrease == true,
              let now = today?.weightKg, let last = item.lastResult?.topWeightKg, now != last
        else { return nil }
        return WeightDisplay.text(abs(now - last), unit: unit)
    }
}
