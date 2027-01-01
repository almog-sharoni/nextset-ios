import LiftCore
import LiftData
import SwiftUI

/// The screens of the Plan tab below ``PlanRootView``. Pushed with `NavigationLink(value:)` or through the router;
/// ``PlanRootView`` registers the destinations.
enum PlanRoute: Hashable, Sendable {
    /// All plans.
    case plans
    /// One plan, active or not.
    case plan(UUID)
    /// One workout (plan day). With `adds` the exercise library opens at once.
    case day(UUID, adds: Bool = false)
}

/// Root of the Plan tab (`AppTab.plan`): "Your week" (docs/DESIGN.md 6.2, drawings 50, 57, 58).
///
/// Identifiers for UI tests: `screen.plan`, `plan.title`, `plan.sentence`, `plan.day.<index>` (a plate, in plan
/// order), `plan.addWorkout`, `open.library`, `plan.menu` with `plan.rename`, `plan.reorder`, `plan.duplicate`,
/// `plan.allPlans`, `plan.delete`; building a plan: `plan.weekday.<1…7>`, `plan.workout.<index>`,
/// `plan.addExercises`, `plan.addExample`; `plan.setActive`, `plan.choose`, `plan.sortByWeekday`, `plan.reorderDone`.
struct PlanRootView: View {
    var body: some View {
        PlanScreen(planID: nil)
            .navigationDestination(for: PlanRoute.self) { route in
                switch route {
                case .plans: PlansListView()
                case .plan(let id): PlanScreen(planID: id)
                case .day(let id, let adds): PlanDayView(dayID: id, opensLibrary: adds)
                }
            }
    }
}

/// One plan as a week of plates. With `planID` `nil` it shows the plan in use.
struct PlanScreen: View {
    let planID: UUID?

    @Environment(AppServices.self) private var services
    @Environment(SharedSettings.self) private var settings
    @Environment(AppRouter.self) private var router
    @Environment(\.dismiss) private var dismiss
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    @State private var plan: PlanRecord?
    @State private var planCount = 0
    @State private var exercises: [UUID: ExerciseRecord] = [:]
    @State private var failure: (any Error)?
    @State private var hasLoaded = false
    @State private var saveError: String?
    @State private var prompt: TextPrompt?
    @State private var isReordering = false

    private var isRoot: Bool { planID == nil }

    /// No workout of the plan has an exercise yet: the plan is still being put together (drawing 58).
    private var isBuilding: Bool {
        if let plan { return plan.days.allSatisfy(\.items.isEmpty) }
        return isRoot && planCount == 0
    }

    var body: some View {
        Group {
            if isReordering, let plan {
                reorderList(plan)
            } else {
                scroll
            }
        }
        .background(Theme.page)
        .toolbarVisibility(isRoot && !isReordering ? .hidden : .visible, for: .navigationBar)
        .navigationBarTitleDisplayMode(.inline)
        .navigationTitle(isReordering ? Text("Change the order", comment: "Plan editor: the mode in which rows are dragged") : Text(verbatim: ""))
        .navigationBarBackButtonHidden(isReordering)
        .toolbar {
            if isReordering {
                ToolbarItem(placement: .confirmationAction) {
                    Button {
                        isReordering = false
                    } label: {
                        Text("Done", comment: "Button: close a sheet or dismiss a message")
                    }
                    .accessibilityIdentifier("plan.reorderDone")
                }
            } else if !isRoot, let plan {
                ToolbarItem(placement: .topBarTrailing) {
                    Menu {
                        menuItems(plan)
                    } label: {
                        Image(systemName: "ellipsis")
                    }
                    .accessibilityLabel(Text("More", comment: "VoiceOver: the button with further actions"))
                    .accessibilityIdentifier("plan.menu")
                }
            }
        }
        .task(id: Stamp(plans: services.changes.plans, exercises: services.changes.exercises)) {
            load()
        }
        .textPrompt($prompt)
        .planSaveErrorAlert($saveError)
    }

    private var scroll: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                if let failure {
                    ErrorState(failure) { load() }
                } else if hasLoaded {
                    header
                    if isBuilding {
                        PlanBuilder(plan: plan, exercises: exercises, open: open, perform: perform)
                    } else if let plan {
                        week(plan)
                    } else if isRoot {
                        EmptyHint("No plan is in use", more: "Choose one of your plans, or start a new one.")
                            .padding(.top, Theme.Spacing.xl)
                        MainButton("Choose a plan") { open(.plans) }
                            .padding(.top, Theme.Spacing.l)
                            .accessibilityIdentifier("plan.choose")
                    } else {
                        EmptyHint("This plan is no longer there")
                            .accessibilityIdentifier("plan.notFound")
                    }
                }
            }
            .padding(.horizontal, Theme.Spacing.margin)
            .padding(.bottom, Theme.Spacing.xxl)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .opaqueStatusBar()
        .accessibilityIdentifier(isRoot ? AppTab.plan.screenAccessibilityIdentifier : "screen.plan.detail")
    }

    // MARK: Header

    private var title: String {
        if isRoot { return String(localized: "Your week", bundle: .appLanguage, comment: "Plan: the headline of the week") }
        return plan?.name ?? ""
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack(alignment: .top, spacing: Theme.Spacing.s) {
                Text(verbatim: title)
                    .typeStyle(isRoot ? .title : .innerTitle)
                    .foregroundStyle(Theme.ink)
                    .accessibilityAddTraits(.isHeader)
                    .accessibilityIdentifier("plan.title")
                    .frame(maxWidth: .infinity, alignment: .leading)
                // One button for both states (drawings 50 and 58): a menu whose button leaves the screen while it
                // closes can keep swallowing taps.
                if isRoot {
                    Menu {
                        if let plan {
                            menuItems(plan)
                        } else {
                            allPlansButton
                        }
                    } label: {
                        GlassCircleLabel(systemImage: "ellipsis")
                    }
                    .accessibilityLabel(Text("More", comment: "VoiceOver: the button with further actions"))
                    .accessibilityIdentifier("plan.menu")
                }
            }
            if let sentence {
                Text(verbatim: sentence)
                    .typeStyle(.sentence)
                    .foregroundStyle(Theme.sub)
                    .balanced()
                    .accessibilityIdentifier("plan.sentence")
            }
            if let plan, !plan.isActive {
                TextButton("Use this", systemImage: "checkmark") {
                    perform { try services.plans.setActivePlan(plan.id, now: services.now()) }
                }
                .accessibilityIdentifier("plan.setActive")
            }
        }
    }

    private var sentence: String? {
        if isBuilding {
            return String(localized: "Which days do you train?", bundle: .appLanguage, comment: "Plan: asks for the days of a new plan")
        }
        guard let plan else { return nil }
        return PlanText.weekSentence(of: plan)
    }

    // MARK: Week

    private func week(_ plan: PlanRecord) -> some View {
        let days = plan.orderedDays
        let columns = dynamicTypeSize.isAccessibilitySize ? 1 : 2
        return VStack(spacing: 0) {
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 14, alignment: .top), count: columns), spacing: 18) {
                ForEach(Array(days.enumerated()), id: \.element.id) { index, day in
                    dayCell(day)
                        .accessibilityIdentifier("plan.day.\(index)")
                }
            }
            .padding(.top, 22)

            // The first workout that still has no exercises: one button leads to it.
            if let empty = days.first(where: { $0.items.isEmpty }) {
                // Without the plus at the accessibility sizes: the words need the width.
                MainButton("Add exercises to \(PlanText.unbroken(empty.name))", systemImage: dynamicTypeSize.isAccessibilitySize ? nil : "plus") {
                    open(.day(empty.id, adds: true))
                }
                .workoutColors(.petrol)
                .padding(.top, 24)
                .accessibilityIdentifier("plan.addExercises")
            }

            VStack(spacing: 0) {
                RowLine()
                Button {
                    addWorkout(to: plan)
                } label: {
                    FactRow("Add a workout", systemImage: "plus", showsChevron: false)
                }
                .buttonStyle(FadingButtonStyle())
                .accessibilityIdentifier("plan.addWorkout")
                RowLine()
                NavigationLink(value: AppDestination.library) {
                    FactRow(
                        "All exercises",
                        value: exercises.isEmpty ? nil : LTR.isolate(String(exercises.values.filter { !$0.isArchived }.count)),
                        systemImage: "magnifyingglass"
                    )
                }
                .buttonStyle(FadingButtonStyle())
                .accessibilityIdentifier(AppDestination.library.entryAccessibilityIdentifier)
            }
            .padding(.top, 32)
        }
    }

    private func dayCell(_ day: PlanDayRecord) -> some View {
        let trains = day.items.isEmpty
            ? String(localized: "No exercises yet", bundle: .appLanguage, comment: "Plan: a workout without exercises")
            : BodyPartWords.line(for: day, exercises: exercises)
        return Button {
            open(.day(day.id))
        } label: {
            VStack(spacing: 0) {
                Group {
                    if let exercise = day.orderedItems.lazy.compactMap({ exercises[$0.exerciseID] }).first {
                        PersonCircle(ExerciseVisual(exercise), size: 148, rim: 5)
                    } else if day.items.isEmpty {
                        Image(systemName: "plus")
                            .font(.system(size: 44, weight: .medium))
                            .foregroundStyle(WorkoutColors(hex: day.colorHex).text)
                            .frame(width: 148, height: 148)
                            .background(Theme.soft, in: Circle())
                    } else {
                        PlateDisc().frame(width: 148, height: 148)
                    }
                }
                Text(verbatim: day.name)
                    .typeStyle(.rowTitle)
                    .foregroundStyle(Theme.ink)
                    .padding(.top, 10)
                if let trains {
                    Text(verbatim: trains)
                        .typeStyle(.second)
                        .foregroundStyle(Theme.sub)
                        .lineLimit(dynamicTypeSize.isAccessibilitySize ? nil : 2)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Text(verbatim: PlanText.weekday(day.weekday))
                    .typeStyle(.second)
                    .foregroundStyle(Theme.sub)
            }
            .multilineTextAlignment(.center)
            .frame(maxWidth: .infinity)
            .contentShape(.rect)
        }
        .buttonStyle(FadingButtonStyle())
        .workoutColors(WorkoutColors(hex: day.colorHex))
        .accessibilityElement(children: .ignore)
        .accessibilityAddTraits(.isButton)
        .accessibilityLabel(Text(verbatim: [day.name, trains, PlanText.weekday(day.weekday)].compactMap { $0 }.joined(separator: ", ")))
    }

    // MARK: Menu (drawing 57)

    @ViewBuilder
    private func menuItems(_ plan: PlanRecord) -> some View {
        Button {
            rename(plan)
        } label: {
            Label {
                Text("Rename plan", comment: "Plan menu: change the name of the plan")
            } icon: {
                Image(systemName: "pencil")
            }
        }
        .accessibilityIdentifier("plan.rename")
        if plan.days.count > 1 {
            Button {
                isReordering = true
            } label: {
                Label {
                    Text("Change the order", comment: "Plan editor: the mode in which rows are dragged")
                } icon: {
                    Image(systemName: "equal")
                }
            }
            .accessibilityIdentifier("plan.reorder")
        }
        Button {
            duplicate(plan)
        } label: {
            Label {
                Text("Copy this plan", comment: "Plan menu: copy the plan with all its workouts")
            } icon: {
                Image(systemName: "square.on.square")
            }
        }
        .accessibilityIdentifier("plan.duplicate")
        allPlansButton
        Divider()
        Button(role: .destructive) {
            delete(plan)
        } label: {
            Label {
                Text("Delete plan", comment: "Plan editor: button that deletes the plan; it can be undone")
            } icon: {
                Image(systemName: "trash")
            }
        }
        .accessibilityIdentifier("plan.delete")
    }

    private var allPlansButton: some View {
        Button {
            open(.plans)
        } label: {
            Label {
                Text("My other plans", comment: "Plan menu: opens the list of all plans")
            } icon: {
                Image(systemName: "list.bullet.rectangle")
            }
        }
        .accessibilityIdentifier("plan.allPlans")
    }

    // MARK: Order

    private func reorderList(_ plan: PlanRecord) -> some View {
        let days = plan.orderedDays
        let rows = days.map { day in
            PlanReorderRow(
                id: day.id,
                visual: day.orderedItems.lazy.compactMap({ exercises[$0.exerciseID] }).first.map(ExerciseVisual.init),
                name: day.name,
                second: PlanText.weekday(day.weekday),
                colors: WorkoutColors(hex: day.colorHex)
            )
        }
        return PlanReorderList(rows: rows, identifierPrefix: "plan.order") { offsets, destination in
            perform { try services.plans.moveDays(inPlan: plan.id, fromOffsets: offsets, toOffset: destination, now: services.now()) }
        } footer: {
            if !PlanEditing.isInWeekOrder(days, firstWeekday: settings.firstWeekday) {
                TextButton("Sort by day", systemImage: "calendar") {
                    let order = PlanEditing.weekOrder(of: days, firstWeekday: settings.firstWeekday)
                    perform { try services.plans.reorderDays(inPlan: plan.id, order: order, now: services.now()) }
                }
                .accessibilityIdentifier("plan.sortByWeekday")
            }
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
            exercises = try services.exercises.exercisesByID()
            failure = nil
            if (plan?.days.count ?? 0) < 2 {
                isReordering = false
            }
        } catch {
            failure = error
        }
        hasLoaded = true
    }

    private struct Stamp: Equatable {
        var plans: Int
        var exercises: Int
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

    private func rename(_ plan: PlanRecord) {
        prompt = TextPrompt(
            title: String(localized: "Rename plan", bundle: .appLanguage, comment: "Plan menu: change the name of the plan"),
            text: plan.name
        ) { name in
            guard !name.isEmpty, name != plan.name else { return }
            perform { try services.plans.renamePlan(plan.id, to: name, now: services.now()) }
        }
    }

    /// A new workout takes the next colour and opens at once, ready to be named.
    private func addWorkout(to plan: PlanRecord) {
        var newID: UUID?
        perform {
            newID = try services.plans.addDay(
                toPlan: plan.id,
                name: PlanText.newWorkoutName(taken: plan.days.map(\.name)),
                weekday: nil,
                colorHex: SeedData.nextPlateColor(avoiding: plan.days.map(\.colorHex)),
                now: services.now()
            ).id
        }
        if let newID {
            open(.day(newID))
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

    /// Pushes a screen of the plan on the stack of the Plan tab.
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
