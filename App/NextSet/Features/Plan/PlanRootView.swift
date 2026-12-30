import LiftCore
import LiftData
import SwiftUI

/// The plan editor (docs/DESIGN.md 4.6): the active plan with its workouts.
///
/// Root of the Plan tab (`AppTab.plan`). It registers the destinations
/// of the screens below it (``PlanRoute``): a workout, an exercise of a workout, the list of all plans
/// and a plan that is not the active one. Everything is saved at once through `PlanStore`; a past
/// workout or a workout in progress is never changed by an edit here.
///
/// Identifiers for UI tests: `screen.plan` (the list), `plan.name`, `plan.status`,
/// `plan.day.<index>` (a workout row, in plan order), `plan.addWorkout`, `plan.addExample`,
/// `plan.reorder`, `plan.sortByWeekday`, `plan.allPlans`, `plan.duplicate`, `plan.delete`,
/// `plan.setActive`, `plan.create`. A workout row has a leading swipe action "Duplicate" and the
/// trailing "Delete".
struct PlanRootView: View {
    var body: some View {
        PlanScreen(planID: nil)
            .navigationDestination(for: PlanRoute.self) { route in
                switch route {
                case .plans: PlansListView()
                case .plan(let id): PlanScreen(planID: id)
                case .day(let id): PlanDayEditorView(dayID: id)
                case .item(let dayID, let itemID): PlanItemEditorView(dayID: dayID, itemID: itemID)
                }
            }
    }
}

/// One plan: its name, whether it is the active one, its workouts and what can be done with it.
///
/// With `planID` `nil` it shows the active plan and is the root of the plan editor; when no plan is
/// active it offers to create one or to choose one.
struct PlanScreen: View {
    /// The plan to show; `nil` for the active plan.
    let planID: UUID?

    @Environment(AppServices.self) private var services
    @Environment(SharedSettings.self) private var settings
    @Environment(AppRouter.self) private var router
    @Environment(\.dismiss) private var dismiss

    @State private var plan: PlanRecord?
    @State private var planCount = 0
    @State private var failure: (any Error)?
    @State private var hasLoaded = false
    @State private var saveError: String?
    @State private var nameDraft = ""
    @State private var isAddingWorkout = false
    @State private var isReordering = false
    @FocusState private var isNameFocused: Bool

    private var isRoot: Bool { planID == nil }

    var body: some View {
        List {
            if let failure {
                Section {
                    ErrorState(failure) { load() }
                        .listRowBackground(Color.clear)
                }
            } else if let plan {
                nameSection(plan)
                workoutsSection(plan)
                actionsSection(plan)
            } else if hasLoaded {
                missingPlanSection
            }
            if isRoot, failure == nil, hasLoaded, planCount > 0 {
                allPlansSection
            }
        }
        .accessibilityIdentifier(isRoot ? AppTab.plan.screenAccessibilityIdentifier : "screen.plan.detail")
        .navigationTitle(isRoot ? Text(AppTab.plan.title) : Text(verbatim: plan?.name ?? ""))
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            if isRoot {
                // Until Plan is rebuilt with its row "All exercises" (docs/DESIGN.md 6.2) the library opens from here.
                ToolbarItem(placement: .topBarTrailing) { DestinationLink(destination: .library) }
            }
        }
        .task(id: services.changes.plans) {
            load()
        }
        .onChange(of: nameDraft) { _, newValue in
            saveName(newValue)
        }
        .onChange(of: isNameFocused) { _, isFocused in
            if !isFocused {
                nameDraft = plan?.name ?? ""
            }
        }
        .sheet(isPresented: $isAddingWorkout) {
            if let plan {
                PlanDayFormSheet(plan: plan) { day in
                    open(.day(day.id))
                }
            }
        }
        .planSaveErrorAlert($saveError)
    }

    // MARK: Sections

    private func nameSection(_ plan: PlanRecord) -> some View {
        Section {
            TextField(
                text: $nameDraft,
                prompt: Text("Plan name", comment: "Plan editor: the name field of a plan, also its section header")
            ) {
                Text("Plan name", comment: "Plan editor: the name field of a plan, also its section header")
            }
            .typedTextFollowsLayout()
            .focused($isNameFocused)
            .submitLabel(.done)
            .accessibilityIdentifier("plan.name")

            if plan.isActive {
                Label {
                    Text("Active plan", comment: "Plan editor: marks the plan whose workouts Today shows")
                } icon: {
                    Image(systemName: Theme.Symbol.positive)
                        .accessibilityHidden(true)
                        .foregroundStyle(Theme.positive)
                }
                .accessibilityElement(children: .combine)
                .accessibilityIdentifier("plan.status")
            } else {
                Button {
                    perform { try services.plans.setActivePlan(plan.id, now: services.now()) }
                } label: {
                    Label {
                        Text("Set as active plan", comment: "Plan editor: button that makes this plan the one Today shows")
                    } icon: {
                        Image(systemName: Theme.Symbol.open)
                            .accessibilityHidden(true)
                    }
                }
                .accessibilityIdentifier("plan.setActive")
            }
        } header: {
            Text("Plan name", comment: "Plan editor: the name field of a plan, also its section header")
        } footer: {
            Text("Today shows the workouts of the active plan.", comment: "Plan editor: footer under the plan name and its active state")
        }
    }

    private func workoutsSection(_ plan: PlanRecord) -> some View {
        let days = plan.orderedDays
        return Section {
            if days.isEmpty {
                emptyWorkouts(plan)
            } else {
                ForEach(Array(days.enumerated()), id: \.element.id) { index, day in
                    dayRow(day, at: index, of: days, in: plan)
                }
                .onMove { offsets, destination in
                    perform { try services.plans.moveDays(inPlan: plan.id, fromOffsets: offsets, toOffset: destination, now: services.now()) }
                }
                .onDelete { offsets in
                    for index in offsets where days.indices.contains(index) {
                        delete(days[index])
                    }
                }

                Button {
                    isAddingWorkout = true
                } label: {
                    Label {
                        Text("Add workout", comment: "Plan editor: button that adds a workout to the plan; also the title of the sheet")
                    } icon: {
                        Image(systemName: "plus")
                            .accessibilityHidden(true)
                    }
                }
                .accessibilityIdentifier("plan.addWorkout")

                if days.count > 1 {
                    Button {
                        isReordering.toggle()
                    } label: {
                        Label {
                            if isReordering {
                                Text("Done reordering", comment: "Plan editor: button that leaves the reorder mode")
                            } else {
                                Text("Change the order", comment: "Plan editor: button that shows up and down buttons on every row")
                            }
                        } icon: {
                            Image(systemName: isReordering ? "checkmark" : "arrow.up.arrow.down")
                                .accessibilityHidden(true)
                        }
                    }
                    .accessibilityIdentifier("plan.reorder")

                    if !PlanEditing.isInWeekOrder(days, firstWeekday: settings.firstWeekday) {
                        Button {
                            let order = PlanEditing.weekOrder(of: days, firstWeekday: settings.firstWeekday)
                            perform { try services.plans.reorderDays(inPlan: plan.id, order: order, now: services.now()) }
                        } label: {
                            Label {
                                Text("Sort by weekday", comment: "Plan editor: button that puts the workouts into the order of the week")
                            } icon: {
                                Image(systemName: "calendar")
                                    .accessibilityHidden(true)
                            }
                        }
                        .accessibilityIdentifier("plan.sortByWeekday")
                    }
                }
            }
        } header: {
            Text("Workouts", comment: "Plan editor: header of the list of workouts of a plan")
        } footer: {
            if !days.isEmpty {
                PlanChangeNote()
            }
        }
    }

    @ViewBuilder
    private func dayRow(_ day: PlanDayRecord, at index: Int, of days: [PlanDayRecord], in plan: PlanRecord) -> some View {
        if isReordering {
            PlanReorderRow(
                name: day.name,
                identifier: "plan.day.\(index)",
                canMoveUp: index > 0,
                canMoveDown: index < days.count - 1,
                onMoveUp: { move(day, by: -1, in: plan) },
                onMoveDown: { move(day, by: 1, in: plan) }
            ) {
                PlanDayLabel(day: day)
            }
        } else {
            NavigationLink(value: PlanRoute.day(day.id)) {
                PlanDayLabel(day: day)
            }
            .accessibilityIdentifier("plan.day.\(index)")
            // Swipe actions of its own replace the Delete that `onDelete` would add: both are given here.
            .swipeActions(edge: .trailing) {
                Button(role: .destructive) {
                    delete(day)
                } label: {
                    Label {
                        Text("Delete", comment: "Swipe action and button that deletes something; it can be undone")
                    } icon: {
                        Image(systemName: "trash")
                            .accessibilityHidden(true)
                    }
                }
            }
            .swipeActions(edge: .leading) {
                Button {
                    duplicate(day, in: plan)
                } label: {
                    Label {
                        Text("Duplicate", comment: "Plan editor: swipe action that copies a workout of the plan")
                    } icon: {
                        Image(systemName: "plus.square.on.square")
                            .accessibilityHidden(true)
                    }
                }
            }
        }
    }

    /// An empty plan: what to do first, and the example as a shortcut.
    private func emptyWorkouts(_ plan: PlanRecord) -> some View {
        VStack(alignment: .leading, spacing: Theme.Spacing.m) {
            VStack(alignment: .leading, spacing: Theme.Spacing.xs) {
                Text("No workouts yet", comment: "Plan editor: title of an empty plan")
                    .font(.headline)
                    .accessibilityIdentifier("plan.empty")
                Text(
                    "Add your first workout and choose its exercises. Or start from the example and change it.",
                    comment: "Plan editor: explanation shown in an empty plan"
                )
                .font(.subheadline)
                .foregroundStyle(.secondary)
            }
            PrimaryButton("Add workout", systemImage: "plus") {
                isAddingWorkout = true
            }
            .accessibilityIdentifier("plan.addWorkout")
            SecondaryButton("Add the example Upper/Lower workouts", systemImage: "square.on.square") {
                addExample(to: plan)
            }
            .accessibilityIdentifier("plan.addExample")
        }
        .padding(.vertical, Theme.Spacing.xs)
    }

    private func actionsSection(_ plan: PlanRecord) -> some View {
        Section {
            Button {
                duplicate(plan)
            } label: {
                Label {
                    Text("Duplicate plan", comment: "Plan editor: button that copies the plan with all its workouts")
                } icon: {
                    Image(systemName: "plus.square.on.square")
                        .accessibilityHidden(true)
                }
            }
            .accessibilityIdentifier("plan.duplicate")

            Button(role: .destructive) {
                delete(plan)
            } label: {
                Label {
                    Text("Delete plan", comment: "Plan editor: button that deletes the plan; it can be undone")
                } icon: {
                    Image(systemName: "trash")
                        .accessibilityHidden(true)
                }
                .foregroundStyle(Theme.negative)
            }
            .accessibilityIdentifier("plan.delete")
        } footer: {
            Text("Deleting a plan keeps your workout history.", comment: "Plan editor: footer under the delete button of a plan")
        }
    }

    /// No plan to show: on the root no plan is active; on a pushed screen the plan was deleted.
    @ViewBuilder
    private var missingPlanSection: some View {
        Section {
            if isRoot {
                VStack(alignment: .leading, spacing: Theme.Spacing.m) {
                    VStack(alignment: .leading, spacing: Theme.Spacing.xs) {
                        Text("No active plan", comment: "Plan editor: title shown when no plan is active")
                            .font(.headline)
                            .accessibilityIdentifier("plan.noActivePlan")
                        if planCount > 0 {
                            Text(
                                "Choose one of your plans under All plans, or create a new one.",
                                comment: "Plan editor: explanation shown when plans exist but none is active"
                            )
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                        } else {
                            Text("Create a plan to see your workouts here.", comment: "Empty state message: no plan exists")
                                .font(.subheadline)
                                .foregroundStyle(.secondary)
                        }
                    }
                    PrimaryButton("Create a plan", systemImage: "plus") {
                        createPlan()
                    }
                    .accessibilityIdentifier("plan.create")
                }
                .padding(.vertical, Theme.Spacing.xs)
            } else {
                VStack(alignment: .leading, spacing: Theme.Spacing.xs) {
                    Text("Plan not found", comment: "Plan editor: the plan of this screen no longer exists")
                        .font(.headline)
                        .accessibilityIdentifier("plan.notFound")
                    Text("It may have been deleted.", comment: "Shown under 'not found' titles")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
            }
        }
    }

    private var allPlansSection: some View {
        Section {
            NavigationLink(value: PlanRoute.plans) {
                LabeledContent {
                    Text(verbatim: LTR.isolate(String(planCount)))
                } label: {
                    Label {
                        Text("All plans", comment: "Plan editor: row that opens the list of all plans; also that screen's title")
                    } icon: {
                        Image(systemName: "square.stack")
                            .accessibilityHidden(true)
                    }
                }
            }
            .accessibilityIdentifier("plan.allPlans")
        }
    }

    // MARK: Reading

    private func load() {
        do {
            let all = try services.plans.plans()
            planCount = all.count
            if let planID {
                plan = all.first { $0.id == planID }
            } else {
                plan = try services.plans.activePlan()
            }
            failure = nil
            if !isNameFocused {
                nameDraft = plan?.name ?? ""
            }
            if (plan?.days.count ?? 0) < 2 {
                isReordering = false
            }
        } catch {
            failure = error
        }
        hasLoaded = true
    }

    // MARK: Writing

    /// Runs a change, shows why it failed if it did, and reads the plan again.
    private func perform(_ change: () throws -> Void) {
        do {
            try change()
        } catch {
            saveError = String(describing: error)
        }
        load()
    }

    /// Saves the name as it is typed. A blank name is not saved; the field takes the stored name back
    /// when it loses the focus.
    private func saveName(_ text: String) {
        guard let plan else { return }
        let name = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty, name != plan.name else { return }
        perform { try services.plans.renamePlan(plan.id, to: name, now: services.now()) }
    }

    private func move(_ day: PlanDayRecord, by offset: Int, in plan: PlanRecord) {
        guard let order = PlanEditing.order(of: plan.orderedDays.map(\.id), moving: day.id, by: offset) else { return }
        perform { try services.plans.reorderDays(inPlan: plan.id, order: order, now: services.now()) }
    }

    private func delete(_ day: PlanDayRecord) {
        perform { try services.plans.deleteDay(day.id, now: services.now(), undo: services.undo) }
    }

    /// Copies a workout; the copy comes right after it (``PlanEditing/duplicateDay(_:named:in:knownExercises:now:newID:)``).
    private func duplicate(_ day: PlanDayRecord, in plan: PlanRecord) {
        perform {
            let known = try Set(services.exercises.exercisesByID().keys)
            let name = PlanText.copyName(of: day.name, taken: plan.days.map(\.name))
            try PlanEditing.duplicateDay(day.id, named: name, in: services.plans, knownExercises: known, now: services.now())
        }
    }

    private func addExample(to plan: PlanRecord) {
        perform {
            let known = try Set(services.exercises.exercisesByID().keys)
            try PlanEditing.addExampleWorkouts(toPlan: plan.id, in: services.plans, knownExercises: known, now: services.now())
        }
    }

    private func duplicate(_ plan: PlanRecord) {
        var copyID: UUID?
        perform {
            let known = try Set(services.exercises.exercisesByID().keys)
            let taken = try services.plans.plans().map(\.name)
            let name = PlanText.copyName(of: plan.name, taken: taken)
            copyID = try PlanEditing.duplicatePlan(plan.id, named: name, in: services.plans, knownExercises: known, now: services.now()).id
        }
        if let copyID {
            open(.plan(copyID))
        }
    }

    private func delete(_ plan: PlanRecord) {
        var isDeleted = false
        perform {
            try services.plans.deletePlan(plan.id, now: services.now(), undo: services.undo)
            isDeleted = true
        }
        if isDeleted, !isRoot {
            dismiss()
        }
    }

    private func createPlan() {
        perform {
            let name = String(localized: "My plan", comment: "Name of the plan created for a user who builds their own")
            try services.plans.createPlan(name: name, activate: true, now: services.now())
        }
    }

    /// Pushes a screen of the plan editor. The editor lives on the stack of the Plan tab; when it is shown
    /// somewhere else nothing is pushed and the user opens the row instead.
    private func open(_ route: PlanRoute) {
        guard router.selectedTab == .plan else { return }
        router[path: .plan].append(route)
    }
}

#Preview("Plan") {
    NavigationStack {
        PlanRootView()
    }
    .shellPreviewEnvironment()
}

#Preview("Plan, Hebrew") {
    NavigationStack {
        PlanRootView()
    }
    .shellPreviewEnvironment()
    .environment(\.locale, Locale(identifier: "he"))
    .environment(\.layoutDirection, .rightToLeft)
}
