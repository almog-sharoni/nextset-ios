import LiftCore
import LiftData
import SwiftUI

/// One workout of the plan (docs/DESIGN.md 6.2, drawings 51, 51c, 52). A tap on an exercise opens its numbers in the
/// same place; one row at a time. Rows are held and dragged, swiped or tapped. Every change is saved at once.
///
/// Identifiers for UI tests: `screen.plan.day`, `planDay.name`, `planDay.weekday`, `planDay.summary`,
/// `planDay.item.<index>`, `planDay.addExercise`, `planDay.menu` with `planDay.rename`, `planDay.color`,
/// `planDay.reorder`, `planDay.start`, `planDay.duplicate`, `planDay.delete`, `planDay.reorderDone`, and those of
/// ``PlanItemCard``.
struct PlanDayView: View {
    let dayID: UUID
    var opensLibrary = false
    /// Start and go on as the screen around it does it; `nil`: at once. A sheet has to close first.
    var onStart: (() -> Void)?
    var onContinue: (() -> Void)?

    @Environment(AppServices.self) private var services
    @Environment(SharedSettings.self) private var settings
    @Environment(ActiveWorkoutCoordinator.self) private var coordinator
    @Environment(\.dismiss) private var dismiss
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var plan: PlanRecord?
    @State private var day: PlanDayRecord?
    @State private var exercises: [UUID: ExerciseRecord] = [:]
    @State private var minutes = 0
    @State private var failure: (any Error)?
    @State private var hasLoaded = false
    @State private var saveError: String?
    @State private var prompt: TextPrompt?
    @State private var expanded: UUID?
    @State private var picker: PickerUse?
    /// The exercise whose page "How to do it" shows.
    @State private var howTo: UUID?
    @State private var isChoosingColor = false
    @State private var isReordering = false
    @State private var otherWorkout: UUID?
    @State private var showsTitle = false
    @State private var hasOpenedLibrary = false

    private enum PickerUse: Identifiable {
        case add
        case swap(PlanItemRecord)
        var id: String {
            switch self {
            case .add: "add"
            case .swap(let item): item.id.uuidString
            }
        }
    }

    private var colors: WorkoutColors { WorkoutColors(hex: day?.colorHex ?? "") }

    var body: some View {
        Group {
            if isReordering, let day {
                reorderList(day)
            } else {
                list
            }
        }
        .background(Theme.page)
        .workoutColors(colors)
        .navigationBarTitleDisplayMode(.inline)
        .navigationBarBackButtonHidden(isReordering)
        .toolbar { toolbar }
        .task(id: Stamp(plans: services.changes.plans, exercises: services.changes.exercises, history: services.changes.history)) {
            load()
            if opensLibrary, !hasOpenedLibrary, day != nil {
                hasOpenedLibrary = true
                picker = .add
            }
        }
        .navigationDestination(item: $howTo) { ExerciseDetailView(exerciseID: $0) }
        .sheet(item: $picker) { use in
            library(use)
        }
        .sheet(isPresented: $isChoosingColor) {
            if let day {
                PlanColorSheet(
                    name: day.name,
                    selection: day.colorHex,
                    usedBy: plan.map { PlanEditing.colorUsage(in: $0, except: dayID) } ?? [:]
                ) { hex in
                    perform { try services.plans.setColor(hex, ofDay: dayID, now: services.now()) }
                }
            }
        }
        .alert(
            Text("Another workout is open.", comment: "Shown when a workout is started while one is open"),
            isPresented: Binding(get: { otherWorkout != nil }, set: { if !$0 { otherWorkout = nil } }),
            presenting: otherWorkout
        ) { id in
            Button {
                if let onContinue { onContinue() } else { coordinator.open(workoutID: id) }
            } label: {
                Text("Continue", comment: "Button: go back to the open workout")
            }
            Button(role: .cancel) {} label: {
                Text("Not now", comment: "Button: close a message without doing anything")
            }
        }
        .textPrompt($prompt)
        .planSaveErrorAlert($saveError)
    }

    @ToolbarContentBuilder
    private var toolbar: some ToolbarContent {
        ToolbarItem(placement: .principal) {
            Group {
                if isReordering {
                    Text("Change the order", comment: "Plan editor: the mode in which rows are dragged")
                } else {
                    Text(verbatim: day?.name ?? "")
                        .opacity(showsTitle ? 1 : 0)
                        .accessibilityHidden(!showsTitle)
                }
            }
            .typeStyle(.link)
            .foregroundStyle(Theme.ink)
        }
        if isReordering {
            ToolbarItem(placement: .confirmationAction) {
                Button {
                    isReordering = false
                } label: {
                    Text("Done", comment: "Button: close a sheet or dismiss a message")
                        .foregroundStyle(colors.text)
                }
                .accessibilityIdentifier("planDay.reorderDone")
            }
        } else if let day {
            ToolbarItem(placement: .topBarTrailing) {
                Menu {
                    menuItems(day)
                } label: {
                    Image(systemName: "ellipsis")
                }
                .accessibilityLabel(Text("More", comment: "VoiceOver: the button with further actions"))
                .accessibilityIdentifier("planDay.menu")
            }
        }
    }

    @ViewBuilder
    private func menuItems(_ day: PlanDayRecord) -> some View {
        Button {
            rename(day)
        } label: {
            Label {
                Text("Rename", comment: "Menu: change the name")
            } icon: {
                Image(systemName: "pencil")
            }
        }
        .accessibilityIdentifier("planDay.rename")
        Button {
            isChoosingColor = true
        } label: {
            Label {
                Text("Colour", comment: "Workout menu: choose the colour of the workout")
            } icon: {
                Image(systemName: "paintpalette")
            }
        }
        .accessibilityIdentifier("planDay.color")
        if day.items.count > 1 {
            Button {
                expanded = nil
                isReordering = true
            } label: {
                Label {
                    Text("Change the order", comment: "Plan editor: the mode in which rows are dragged")
                } icon: {
                    Image(systemName: "equal")
                }
            }
            .accessibilityIdentifier("planDay.reorder")
        }
        if !day.items.isEmpty {
            Button {
                start()
            } label: {
                Label {
                    Text("Start this workout", comment: "Workout menu: start training this workout now")
                } icon: {
                    Image(systemName: "play")
                }
            }
            .accessibilityIdentifier("planDay.start")
        }
        Button {
            duplicate(day)
        } label: {
            Label {
                Text("Copy this workout", comment: "Workout menu: copy the workout with its exercises")
            } icon: {
                Image(systemName: "square.on.square")
            }
        }
        .accessibilityIdentifier("planDay.duplicate")
        Divider()
        Button(role: .destructive) {
            delete(day)
        } label: {
            Label {
                Text("Delete this workout", comment: "Workout menu: take the workout out of the plan; it can be undone")
            } icon: {
                Image(systemName: "trash")
            }
        }
        .accessibilityIdentifier("planDay.delete")
    }

    // MARK: The list

    private var list: some View {
        ScrollViewReader { proxy in
            List {
                if let failure {
                    ErrorState(failure) { load() }
                        .plainRow()
                } else if let day {
                    header(day)
                        .plainRow()
                    items(day, proxy: proxy)
                    addRow
                        .plainRow()
                } else if hasLoaded {
                    EmptyHint("This workout is no longer there")
                        .accessibilityIdentifier("planDay.notFound")
                        .plainRow()
                }
            }
            .listStyle(.plain)
            .scrollContentBackground(.hidden)
            .environment(\.defaultMinListRowHeight, 1)
            .contentMargins(.bottom, Theme.Spacing.xxl, for: .scrollContent)
            .onScrollGeometryChange(for: Bool.self) { geometry in
                geometry.contentOffset.y + geometry.contentInsets.top > 60
            } action: { _, isScrolled in
                showsTitle = isScrolled
            }
            .accessibilityIdentifier("screen.plan.day")
        }
    }

    private func header(_ day: PlanDayRecord) -> some View {
        AdaptiveStack(spacing: Theme.Spacing.xs, rowAlignment: .top) {
            VStack(alignment: .leading, spacing: 4) {
                Button {
                    rename(day)
                } label: {
                    Text(verbatim: day.name)
                        .typeStyle(.title)
                        .foregroundStyle(Theme.ink)
                        .multilineTextAlignment(.leading)
                }
                .buttonStyle(FadingButtonStyle())
                .accessibilityAddTraits(.isHeader)
                .accessibilityIdentifier("planDay.name")
                weekdayMenu(day)
                Text(verbatim: PlanText.daySummary(day, minutes: minutes))
                    .typeStyle(.sentence)
                    .foregroundStyle(Theme.sub)
                    .balanced()
                    .padding(.top, 4)
                    .accessibilityIdentifier("planDay.summary")
            }
            .padding(.top, dynamicTypeSize.isAccessibilitySize ? 0 : 8)
            .frame(maxWidth: .infinity, alignment: .leading)
            if !dynamicTypeSize.isAccessibilitySize {
                // The plate stands a little over the edge of the screen (drawing 51).
                PlateStage(
                    day.orderedItems.lazy.compactMap({ exercises[$0.exerciseID] }).first.map(ExerciseVisual.init),
                    size: .planDay
                )
                .padding(.trailing, -25)
                .allowsHitTesting(false)
            }
        }
        // The plate starts right under the bar (drawing 51).
        .padding(.top, dynamicTypeSize.isAccessibilitySize ? 0 : -22)
        .padding(.bottom, 12)
    }

    private func weekdayMenu(_ day: PlanDayRecord) -> some View {
        Menu {
            Picker(selection: Binding(
                get: { PlanEditing.validWeekday(day.weekday) ?? 0 },
                set: { value in
                    perform { try services.plans.setWeekday(value == 0 ? nil : value, ofDay: dayID, now: services.now()) }
                }
            )) {
                Text("Any day", comment: "Plan editor: a workout without a fixed weekday").tag(0)
                ForEach(DateText.orderedWeekdays(firstWeekday: settings.firstWeekday), id: \.self) { weekday in
                    Text(verbatim: DateText.weekdayName(weekday)).tag(weekday)
                }
            } label: {
                Text("Weekday", comment: "Plan editor: the weekday a workout is planned for")
            }
        } label: {
            HStack(spacing: 6) {
                Text(verbatim: PlanText.everyWeekday(day.weekday))
                    .multilineTextAlignment(.leading)
                Image(systemName: "chevron.down")
                    .imageScale(.small)
                    .accessibilityHidden(true)
            }
            .typeStyle(.body)
            .foregroundStyle(colors.text)
            .minimumHitTarget()
        }
        .accessibilityIdentifier("planDay.weekday")
    }

    private func items(_ day: PlanDayRecord, proxy: ScrollViewProxy) -> some View {
        let items = day.orderedItems
        return ForEach(Array(items.enumerated()), id: \.element.id) { index, item in
            Group {
                if expanded == item.id {
                    PlanItemCard(
                        item: item,
                        exercise: exercises[item.exerciseID],
                        identifier: "planDay.item.\(index)",
                        onCollapse: { toggle(item.id, proxy: proxy) },
                        onChange: { edit in
                            perform { try services.plans.updateItem(item.id, now: services.now(), edit) }
                        },
                        onType: { prompt = $0 },
                        onSwap: { picker = .swap(item) },
                        onTakeOut: { takeOut(item) },
                        onHowTo: { howTo = item.exerciseID }
                    )
                } else {
                    row(item, at: index, proxy: proxy)
                }
            }
            .id(item.id)
            .plainRow()
            .swipeActions(edge: .trailing) {
                Button(role: .destructive) {
                    takeOut(item)
                } label: {
                    Label {
                        Text("Take out", comment: "Plan: take an exercise out of the workout")
                    } icon: {
                        Image(systemName: "trash")
                    }
                }
            }
        }
        .onMove { offsets, destination in
            perform { try services.plans.moveItems(inDay: dayID, fromOffsets: offsets, toOffset: destination, now: services.now()) }
        }
    }

    private func row(_ item: PlanItemRecord, at index: Int, proxy: ScrollViewProxy) -> some View {
        let exercise = exercises[item.exerciseID]
        let name = PlanText.name(of: exercise)
        let second = PlanText.setsOfReps(item, exercise: exercise)
        return Button {
            toggle(item.id, proxy: proxy)
        } label: {
            ExerciseRow(
                exercise.map(ExerciseVisual.init) ?? ExerciseVisual(group: .other),
                name: name, second: second, pictureSize: 50, minHeight: 61, padding: 4
            ) {
                RowChevron()
            }
        }
        .buttonStyle(FadingButtonStyle())
        .accessibilityElement(children: .ignore)
        .accessibilityAddTraits(.isButton)
        .accessibilityLabel(Text(verbatim: "\(name), \(second)"))
        .accessibilityIdentifier("planDay.item.\(index)")
    }

    private var addRow: some View {
        Button {
            picker = .add
        } label: {
            HStack(spacing: 14) {
                Image(systemName: "plus")
                    .font(.system(size: 22, weight: .medium))
                    .foregroundStyle(colors.text)
                    .frame(width: 52)
                    .accessibilityHidden(true)
                Text("Add exercise", comment: "Button and sheet title: add an exercise from the library")
                    .typeStyle(.body)
                    .foregroundStyle(Theme.ink)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            .frame(minHeight: 60)
            .contentShape(.rect)
        }
        .buttonStyle(FadingButtonStyle())
        .accessibilityIdentifier("planDay.addExercise")
    }

    @ViewBuilder
    private func library(_ use: PickerUse) -> some View {
        switch use {
        case .add:
            ExercisePickerSheet(adding: "Add exercise") { chosen in
                // One write each: what was saved stays when a later one fails.
                perform {
                    for exercise in chosen {
                        _ = try services.plans.addItem(toDay: dayID, exerciseID: exercise.id, now: services.now())
                    }
                }
            }
        case .swap(let item):
            ExercisePickerSheet(title: "Swap exercise", excluding: [item.exerciseID], replacing: exercises[item.exerciseID]) { exercise in
                perform { try services.plans.replaceExercise(ofItem: item.id, with: exercise.id, now: services.now()) }
            }
        }
    }

    private func reorderList(_ day: PlanDayRecord) -> some View {
        let rows = day.orderedItems.map { item in
            let exercise = exercises[item.exerciseID]
            return PlanReorderRow(
                id: item.id,
                visual: exercise.map(ExerciseVisual.init) ?? ExerciseVisual(group: .other),
                name: PlanText.name(of: exercise),
                second: PlanText.setsOfReps(item, exercise: exercise),
                colors: colors
            )
        }
        return PlanReorderList(rows: rows, identifierPrefix: "planDay.item") { offsets, destination in
            perform { try services.plans.moveItems(inDay: dayID, fromOffsets: offsets, toOffset: destination, now: services.now()) }
        } footer: {
            EmptyView()
        }
    }

    // MARK: Reading

    private func load() {
        do {
            var foundPlan: PlanRecord?
            var foundDay: PlanDayRecord?
            for candidate in try services.plans.plans() {
                if let match = candidate.days.first(where: { $0.id == dayID }) {
                    foundPlan = candidate
                    foundDay = match
                    break
                }
            }
            plan = foundPlan
            day = foundDay
            exercises = try services.exercises.exercisesByID()
            if let foundDay {
                minutes = UsualDuration.of(
                    planDay: foundDay, history: try services.workouts.history(), now: services.now()
                )?.minutes ?? 0
            }
            failure = nil
            if (foundDay?.items.count ?? 0) < 2 {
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
        var history: Int
    }

    // MARK: Writing

    private func perform(_ change: () throws -> Void) {
        do {
            try change()
        } catch {
            saveError = String(describing: error)
        }
        load()
    }

    private func toggle(_ id: UUID, proxy: ScrollViewProxy) {
        withAnimation(Theme.Motion.standard(reduceMotion: reduceMotion)) {
            expanded = expanded == id ? nil : id
        }
        guard expanded == id else { return }
        Task {
            // After the row has its new height.
            try? await Task.sleep(for: .milliseconds(80))
            withAnimation(Theme.Motion.standard(reduceMotion: reduceMotion)) {
                proxy.scrollTo(id, anchor: .top)
            }
        }
    }

    private func rename(_ day: PlanDayRecord) {
        prompt = TextPrompt(
            title: String(localized: "Name of the workout", bundle: .appLanguage, comment: "Alert: the new name of a workout"),
            text: day.name
        ) { name in
            guard !name.isEmpty, name != day.name else { return }
            perform { try services.plans.renameDay(dayID, to: name, now: services.now()) }
        }
    }

    private func takeOut(_ item: PlanItemRecord) {
        // Undo brings the row back closed.
        expanded = nil
        perform { try services.plans.deleteItem(item.id, now: services.now(), undo: services.undo) }
    }

    private func start() {
        do {
            if let onStart {
                if let open = try services.workouts.openWorkout() { otherWorkout = open.id } else { onStart() }
                return
            }
            // As from Today: with the lighter week and "take it easy".
            let workout = try TodayController(services: services).start(planDay: dayID)
            coordinator.open(workoutID: workout.id)
        } catch StoreError.openWorkoutExists(let id) {
            otherWorkout = id
        } catch {
            saveError = String(describing: error)
        }
    }

    private func duplicate(_ day: PlanDayRecord) {
        var isCopied = false
        perform {
            let name = PlanText.copyName(of: day.name, taken: plan?.days.map(\.name) ?? [])
            try PlanEditing.duplicateDay(dayID, named: name, in: services.plans, knownExercises: Set(exercises.keys), now: services.now())
            isCopied = true
        }
        if isCopied {
            dismiss()
        }
    }

    private func delete(_ day: PlanDayRecord) {
        var isDeleted = false
        perform {
            try services.plans.deleteDay(day.id, now: services.now(), undo: services.undo)
            isDeleted = true
        }
        if isDeleted {
            dismiss()
        }
    }
}

#Preview("Workout of a plan") {
    NavigationStack {
        PlanDayView(dayID: SeedData.PlanID.upperA)
    }
    .shellPreviewEnvironment()
}
