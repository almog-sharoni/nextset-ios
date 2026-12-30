import LiftCore
import LiftData
import SwiftUI

/// What Today shows below the date for one ``TodayContent``: an empty state, or the week with the card
/// of the day and the quick logs. The views are laid out by the scrolling column of ``TodayRootView``.
struct TodayContentView: View {
    /// The snapshot to show.
    let content: TodayContent
    /// Opens the preview of a plan day.
    let onSelect: (UUID) -> Void
    /// Opens the "log weight" sheet.
    let onLogWeight: () -> Void
    /// Opens the "log cardio" sheet.
    let onLogCardio: () -> Void
    /// Deletes a cardio entry of today.
    let onDeleteCardio: (CardioRecord) -> Void
    /// Goes to the plan screen.
    let onOpenPlan: () -> Void

    var body: some View {
        switch content.mode {
        case .noPlan:
            TodayPlanMissing(
                title: "No plan yet",
                message: "Create a plan to see your workouts here.",
                actionTitle: "Create a plan",
                action: onOpenPlan
            )
        case .noActivePlan:
            TodayPlanMissing(
                title: "No active plan",
                message: "Choose an active plan to see your workouts here.",
                actionTitle: "Go to Plan",
                action: onOpenPlan
            )
        case .emptyPlan:
            TodayPlanMissing(
                title: "No workouts in the plan yet",
                message: "Add a workout day to your plan to start it from here.",
                actionTitle: "Go to Plan",
                action: onOpenPlan
            )
        case .resume, .due, .doneToday, .restDay:
            TodayWeekStrip(days: content.weekDays) { status in
                onSelect(status.id)
            }
            dayContent
            if !content.cardioToday.isEmpty {
                TodayCardioList(entries: content.cardioToday, onDelete: onDeleteCardio)
            }
            if !content.hasWeighInToday {
                TodayLogWeightRow(action: onLogWeight)
            }
        }
    }

    /// The card of the day and what belongs to it.
    @ViewBuilder
    private var dayContent: some View {
        switch content.mode {
        case .resume:
            if let workout = content.openWorkout {
                TodayResumeCard(workout: workout, now: content.now)
            }
        case .due:
            if let preview = content.duePreview {
                TodayPlateCard(
                    caption: "Today's workout",
                    name: preview.planDay.name,
                    plate: PlateColor(hex: preview.planDay.colorHex)
                ) {
                    TodayExerciseList(preview: preview, now: content.now, identifierPrefix: "today")
                }
                TodayNotFeelingWellCard(identifier: "today.notFeelingWell")
            }
        case .doneToday, .restDay:
            TodayRestCard(content: content, onSelect: onSelect)
            if !content.startable.isEmpty {
                TodayStartableList(days: content.startable, onSelect: onSelect)
            }
            SecondaryButton("Log cardio", systemImage: "figure.walk", action: onLogCardio)
                .accessibilityIdentifier("today.logCardio")
        case .noPlan, .noActivePlan, .emptyPlan:
            EmptyView()
        }
    }
}

/// Today without workouts to show: no plan, no active plan, or a plan without workout days. One button
/// leads to the plan screen.
struct TodayPlanMissing: View {
    let title: LocalizedStringResource
    let message: LocalizedStringResource
    let actionTitle: LocalizedStringResource
    let action: () -> Void

    var body: some View {
        VStack(spacing: Theme.Spacing.m) {
            EmptyState(systemImage: "list.bullet.clipboard", title: title, message: message)
            PrimaryButton(actionTitle, action: action)
                .accessibilityIdentifier("today.openPlan")
        }
        .frame(maxWidth: .infinity)
        .padding(.top, Theme.Spacing.l)
    }
}

#Preview("No plan") {
    ScrollView {
        TodayPlanMissing(
            title: "No plan yet",
            message: "Create a plan to see your workouts here.",
            actionTitle: "Create a plan"
        ) {}
        .padding()
    }
    .screenBackground()
}
