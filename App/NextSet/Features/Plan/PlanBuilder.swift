import LiftCore
import LiftData
import SwiftUI

/// A plan without exercises (drawing 58): the days are chosen, one workout per day appears, and the button names the
/// next step. With no plan at all, the first day chosen creates one.
struct PlanBuilder: View {
    let plan: PlanRecord?
    let exercises: [UUID: ExerciseRecord]
    let open: (PlanRoute) -> Void
    /// Runs a change, shows why it failed and reads the plan again.
    let perform: (() throws -> Void) -> Void

    @Environment(AppServices.self) private var services
    @Environment(SharedSettings.self) private var settings
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    private var days: [PlanDayRecord] { plan?.orderedDays ?? [] }

    var body: some View {
        VStack(spacing: 0) {
            weekdays
                .padding(.top, 28)
            if !days.isEmpty {
                VStack(spacing: 0) {
                    RowLine()
                    ForEach(Array(days.enumerated()), id: \.element.id) { index, day in
                        row(day)
                            .accessibilityIdentifier("plan.workout.\(index)")
                        RowLine()
                    }
                }
                .padding(.top, 22)
            }
            if let person {
                // Decoration: the person draws beyond its frame and must not take the taps of the days above.
                PlateStage(person, size: PlateStage.Size.today.fitted(to: 196))
                    .allowsHitTesting(false)
                    .padding(.top, 26)
            }
            if let first = days.first {
                MainButton("Add exercises to \(PlanText.unbroken(first.name))", systemImage: "plus") {
                    open(.day(first.id, adds: true))
                }
                .padding(.top, 24)
                .accessibilityIdentifier("plan.addExercises")
            }
            TextButton(days.isEmpty ? "Use the example" : "Use the example instead") {
                useExample()
            }
            .padding(.top, 10)
            .accessibilityIdentifier("plan.addExample")
        }
        .workoutColors(.petrol)
    }

    private var person: ExerciseVisual? {
        ExerciseVisual.choices.first { $0.id == "one-arm-db-row" }.map { ExerciseVisual($0) }
    }

    private var weekdays: some View {
        HStack(spacing: 0) {
            ForEach(Array(DateText.orderedWeekdays(firstWeekday: settings.firstWeekday).enumerated()), id: \.element) { index, weekday in
                if index > 0 { Spacer(minLength: 2) }
                let isChosen = days.contains { $0.weekday == weekday }
                Button {
                    toggle(weekday)
                } label: {
                    Text(verbatim: PlanText.weekdayLetter(weekday))
                        .font(.system(size: 17, weight: isChosen ? .semibold : .medium, design: .rounded))
                        .foregroundStyle(isChosen ? WorkoutColors.petrol.onPlate : Theme.ink)
                        .frame(width: 46, height: 46)
                        .background(isChosen ? WorkoutColors.petrol.plate : Theme.soft, in: Circle())
                        .contentShape(Circle())
                }
                .buttonStyle(FadingButtonStyle())
                .dynamicTypeSize(...DynamicTypeSize.accessibility1)
                .accessibilityLabel(Text(verbatim: DateText.weekdayName(weekday)))
                .accessibilityAddTraits(isChosen ? .isSelected : [])
                .accessibilityIdentifier("plan.weekday.\(weekday)")
            }
        }
    }

    private func row(_ day: PlanDayRecord) -> some View {
        let second = PlanText.builderLine(day)
        return Button {
            open(.day(day.id))
        } label: {
            HStack(spacing: Theme.Spacing.m) {
                WeekPlate(.waiting, size: 34)
                    .workoutColors(WorkoutColors(hex: day.colorHex))
                VStack(alignment: .leading, spacing: 1) {
                    Text(verbatim: day.name)
                        .typeStyle(.rowTitle)
                        .foregroundStyle(Theme.ink)
                    Text(verbatim: second)
                        .typeStyle(.second)
                        .foregroundStyle(Theme.sub)
                }
                .multilineTextAlignment(.leading)
                .frame(maxWidth: .infinity, alignment: .leading)
                RowChevron()
            }
            .padding(.vertical, 14)
            .frame(minHeight: 80)
            .contentShape(.rect)
        }
        .buttonStyle(FadingButtonStyle())
        .accessibilityElement(children: .ignore)
        .accessibilityAddTraits(.isButton)
        .accessibilityLabel(Text(verbatim: "\(day.name), \(second)"))
    }

    /// A chosen day gets a workout; a day chosen again loses it, with Undo when the workout had exercises.
    private func toggle(_ weekday: Int) {
        perform {
            if let day = days.first(where: { $0.weekday == weekday }) {
                let canComeBack = !day.items.isEmpty
                try services.plans.deleteDay(day.id, now: services.now(), undo: canComeBack ? services.undo : nil)
                // A workout that Undo can bring back keeps its name and colour to itself.
                if let planID = plan?.id { try renumber(inPlan: planID, reserved: canComeBack ? [day] : []) }
                return
            }
            let planID = try plan?.id ?? createPlan().id
            let added = try services.plans.addDay(
                toPlan: planID,
                name: PlanText.newWorkoutName(taken: days.map(\.name)),
                weekday: weekday,
                colorHex: SeedData.nextPlateColor(avoiding: days.map(\.colorHex)),
                now: services.now()
            )
            // The workouts stand in the order of the week.
            if let stored = try services.plans.plan(id: planID), stored.days.contains(where: { $0.id == added.id }) {
                let order = PlanEditing.weekOrder(of: stored.orderedDays, firstWeekday: settings.firstWeekday)
                try services.plans.reorderDays(inPlan: planID, order: order, now: services.now())
            }
            try renumber(inPlan: planID)
        }
    }

    /// Empty workouts with an automatic name are numbered and coloured in week order again.
    private func renumber(inPlan planID: UUID, reserved: [PlanDayRecord] = []) throws {
        guard let stored = try services.plans.plan(id: planID) else { return }
        for change in PlanEditing.renumbered(stored.orderedDays, reserved: reserved) {
            try services.plans.updateDay(change.id, now: services.now()) {
                $0.name = change.name
                $0.colorHex = change.colorHex
            }
        }
    }

    private func createPlan() throws -> PlanRecord {
        let name = String(localized: "My plan", bundle: .appLanguage, comment: "Name of the plan created for a user who builds their own")
        return try services.plans.createPlan(name: name, activate: true, now: services.now())
    }

    private func useExample() {
        perform {
            let known = try Set(services.exercises.exercisesByID().keys)
            let planID = try plan?.id ?? createPlan().id
            for day in days where day.items.isEmpty {
                try services.plans.deleteDay(day.id, now: services.now())
            }
            try PlanEditing.addExampleWorkouts(toPlan: planID, in: services.plans, knownExercises: known, now: services.now())
        }
    }
}
