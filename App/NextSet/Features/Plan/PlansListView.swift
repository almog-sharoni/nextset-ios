import LiftCore
import LiftData
import SwiftUI

/// All plans (drawing 59): each with the small plates of its workouts. The tick marks the one Today follows; **Use
/// this** switches; a swipe deletes (with Undo); a tap opens the plan.
///
/// Identifiers for UI tests: `screen.plan.plans`, `plans.row.<index>`, `plans.use.<index>`, `plans.new`,
/// `plans.new.empty`, `plans.new.example`.
struct PlansListView: View {
    @Environment(AppServices.self) private var services
    @Environment(AppRouter.self) private var router

    @State private var plans: [PlanRecord] = []
    @State private var exercises: [UUID: ExerciseRecord] = [:]
    @State private var failure: (any Error)?
    @State private var hasLoaded = false
    @State private var saveError: String?
    @State private var isAdding = false

    var body: some View {
        List {
            VStack(alignment: .leading, spacing: 4) {
                Text("Your plans", comment: "Headline of the list of all plans")
                    .typeStyle(.innerTitle)
                    .foregroundStyle(Theme.ink)
                    .accessibilityAddTraits(.isHeader)
                Text("Today follows the ticked one. Past workouts always stay.", comment: "Under the headline of all plans")
                    .typeStyle(.sentence)
                    .foregroundStyle(Theme.sub)
                    .balanced()
                RowLine()
                    .padding(.top, Theme.Spacing.m)
            }
            .plainRow()

            if let failure {
                ErrorState(failure) { load() }
                    .plainRow()
            }

            ForEach(Array(plans.enumerated()), id: \.element.id) { index, plan in
                row(plan, at: index)
                    .plainRow()
                    .swipeActions(edge: .trailing) {
                        Button(role: .destructive) {
                            perform { try services.plans.deletePlan(plan.id, now: services.now(), undo: services.undo) }
                        } label: {
                            Label {
                                Text("Delete", comment: "Button: delete something; it can be undone")
                            } icon: {
                                Image(systemName: "trash")
                            }
                        }
                    }
            }

            if hasLoaded {
                Button {
                    isAdding = true
                } label: {
                    FactRow("New plan", systemImage: "plus", showsChevron: false)
                }
                .buttonStyle(FadingButtonStyle())
                .accessibilityIdentifier("plans.new")
                .confirmationDialog(
                    Text("New plan", comment: "Plans list: button that creates a plan; also the name the new plan starts with"),
                    isPresented: $isAdding
                ) {
                    Button {
                        create(withExample: false)
                    } label: {
                        Text("Empty", comment: "New plan: without workouts")
                    }
                    Button {
                        create(withExample: true)
                    } label: {
                        Text("Copy of the example", comment: "New plan: with the example workouts")
                    }
                }
                .plainRow()
            }
        }
        .listStyle(.plain)
        .scrollContentBackground(.hidden)
        .background(Theme.page)
        .accessibilityIdentifier("screen.plan.plans")
        .navigationBarTitleDisplayMode(.inline)
        .task(id: Stamp(plans: services.changes.plans, exercises: services.changes.exercises)) {
            load()
        }
        .planSaveErrorAlert($saveError)
    }

    private func row(_ plan: PlanRecord, at index: Int) -> some View {
        let count = PlanText.workoutCount(plan.days.count)
        let second = plan.isActive
            ? String(localized: "\(count), the one you train with", bundle: .appLanguage, comment: "All plans: the plan in use; the placeholder is e.g. 4 workouts")
            : count
        return VStack(spacing: 0) {
            AdaptiveStack(spacing: Theme.Spacing.s) {
                Button {
                    open(plan.id)
                } label: {
                    VStack(alignment: .leading, spacing: 0) {
                        plates(plan)
                        Text(verbatim: plan.name)
                            .typeStyle(.rowTitle)
                            .foregroundStyle(Theme.ink)
                            .padding(.top, plan.days.isEmpty ? 0 : 14)
                        Text(verbatim: second)
                            .typeStyle(.second)
                            .foregroundStyle(plan.isActive ? WorkoutColors.petrol.text : Theme.sub)
                    }
                    .multilineTextAlignment(.leading)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .contentShape(.rect)
                }
                .buttonStyle(FadingButtonStyle())
                .accessibilityElement(children: .ignore)
                .accessibilityAddTraits(.isButton)
                .accessibilityLabel(Text(verbatim: "\(plan.name), \(second)"))
                .accessibilityIdentifier("plans.row.\(index)")

                if plan.isActive {
                    Image(systemName: "checkmark")
                        .font(.system(size: 22, weight: .semibold))
                        .foregroundStyle(WorkoutColors.petrol.text)
                        .frame(width: 44, height: 44)
                        .accessibilityHidden(true)
                } else {
                    Button {
                        perform { try services.plans.setActivePlan(plan.id, now: services.now()) }
                    } label: {
                        Text("Use this", comment: "Button: make this plan the one Today follows")
                            .typeStyle(.link)
                            .foregroundStyle(WorkoutColors.petrol.text)
                            .padding(.horizontal, Theme.Spacing.m)
                            .frame(minHeight: 44)
                            .background(Theme.soft, in: Capsule())
                    }
                    .buttonStyle(FadingButtonStyle())
                    .accessibilityIdentifier("plans.use.\(index)")
                }
            }
            .padding(.vertical, 18)
            RowLine()
        }
    }

    /// The plates are as large as the room beside the tick or "Use this" allows: a row wider than the screen would
    /// push out on both sides.
    private func plates(_ plan: PlanRecord) -> some View {
        ViewThatFits(in: .horizontal) {
            plates(plan, size: 62, spacing: 10)
            plates(plan, size: 54, spacing: 8)
            plates(plan, size: 44, spacing: 6)
            plates(plan, size: 34, spacing: 4)
        }
        .accessibilityHidden(true)
    }

    private func plates(_ plan: PlanRecord, size: CGFloat, spacing: CGFloat) -> some View {
        HStack(spacing: spacing) {
            ForEach(plan.orderedDays.prefix(6)) { day in
                Group {
                    if let exercise = day.orderedItems.lazy.compactMap({ exercises[$0.exerciseID] }).first {
                        PersonCircle(ExerciseVisual(exercise), size: size, rim: 2.5)
                    } else {
                        PlateDisc().frame(width: size, height: size)
                    }
                }
                .workoutColors(WorkoutColors(hex: day.colorHex))
            }
        }
    }

    private func load() {
        do {
            plans = try services.plans.plans()
            exercises = try services.exercises.exercisesByID()
            failure = nil
        } catch {
            failure = error
        }
        hasLoaded = true
    }

    private struct Stamp: Equatable {
        var plans: Int
        var exercises: Int
    }

    private func perform(_ change: () throws -> Void) {
        do {
            try change()
        } catch {
            saveError = String(describing: error)
        }
        load()
    }

    /// Creates a plan and opens it. It is in use only when no other plan is.
    private func create(withExample: Bool) {
        var newID: UUID?
        perform {
            let taken = plans.map(\.name)
            var name = withExample ? SeedData.examplePlan().name
                : String(localized: "New plan", bundle: .appLanguage, comment: "Plans list: button that creates a plan; also the name the new plan starts with")
            if taken.contains(name) { name = PlanText.copyName(of: name, taken: taken) }
            let plan = try services.plans.createPlan(name: name, now: services.now())
            if withExample {
                let known = try Set(services.exercises.exercisesByID().keys)
                try PlanEditing.addExampleWorkouts(toPlan: plan.id, in: services.plans, knownExercises: known, now: services.now())
            }
            newID = plan.id
        }
        if let newID {
            open(newID)
        }
    }

    private func open(_ id: UUID) {
        guard router.selectedTab == .plan else { return }
        router[path: .plan].append(PlanRoute.plan(id))
    }
}

#Preview("All plans") {
    NavigationStack {
        PlansListView()
    }
    .shellPreviewEnvironment()
}
