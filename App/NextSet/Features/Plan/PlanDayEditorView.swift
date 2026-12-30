import LiftCore
import LiftData
import SwiftUI

/// The weekday of a workout: "Any day" or one of the seven days, in the order of the user's week.
/// The selection is 0 for "any day", else 1 (Sunday) … 7 (Saturday).
struct PlanWeekdayPicker: View {
    @Binding var selection: Int
    /// 1 (Sunday) … 7 (Saturday): `SharedSettings.firstWeekday`.
    let firstWeekday: Int

    var body: some View {
        Picker(selection: $selection) {
            Text("Any day", comment: "Plan editor: a workout without a fixed weekday")
                .tag(0)
            ForEach(DateText.orderedWeekdays(firstWeekday: firstWeekday), id: \.self) { weekday in
                Text(verbatim: DateText.weekdayName(weekday)).tag(weekday)
            }
        } label: {
            Text("Weekday", comment: "Plan editor: the weekday a workout is planned for")
        }
    }
}

/// The row that shows the plate colour of a workout and opens the colour picker.
struct PlateColorRow: View {
    let hex: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            LabeledContent {
                PlateColorLabel(hex: hex)
            } label: {
                Text("Plate colour", comment: "Plan editor: title of the colour picker and of the colour row of a workout")
                    .foregroundStyle(.primary)
            }
            .contentShape(.rect)
        }
        .accessibilityValue(Text(verbatim: PlanText.colorName(hex: hex)))
    }
}

/// The sheet that adds a workout to a plan: name, weekday (optional) and plate colour. The colour
/// starts as the next one no workout of the plan uses.
///
/// Identifiers: `planDayForm.name`, `planDayForm.weekday`, `planDayForm.color`, `planDayForm.add`,
/// `planDayForm.cancel`.
struct PlanDayFormSheet: View {
    private let plan: PlanRecord
    private let onCreated: (PlanDayRecord) -> Void

    @Environment(AppServices.self) private var services
    @Environment(SharedSettings.self) private var settings
    @Environment(\.dismiss) private var dismiss

    @State private var name = ""
    @State private var weekday = 0
    @State private var colorHex: String
    @State private var isChoosingColor = false
    @State private var saveError: String?
    @FocusState private var isNameFocused: Bool

    /// Creates the sheet.
    /// - Parameters:
    ///   - plan: The plan the workout is added to.
    ///   - onCreated: Called with the new workout after it was saved; the sheet closes itself.
    init(plan: PlanRecord, onCreated: @escaping (PlanDayRecord) -> Void) {
        self.plan = plan
        self.onCreated = onCreated
        _colorHex = State(initialValue: SeedData.nextPlateColor(avoiding: plan.days.map(\.colorHex)))
    }

    private var trimmedName: String {
        name.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField(
                        text: $name,
                        prompt: Text("Workout name", comment: "Plan editor: the name field of a workout")
                    ) {
                        Text("Workout name", comment: "Plan editor: the name field of a workout")
                    }
                    .typedTextFollowsLayout()
                    .focused($isNameFocused)
                    .submitLabel(.done)
                    .accessibilityIdentifier("planDayForm.name")
                } footer: {
                    Text("For example Push, Legs or Upper A.", comment: "Plan editor: hint under the name field of a new workout")
                }

                Section {
                    PlanWeekdayPicker(selection: $weekday, firstWeekday: settings.firstWeekday)
                        .accessibilityIdentifier("planDayForm.weekday")
                    PlateColorRow(hex: colorHex) {
                        isChoosingColor = true
                    }
                    .accessibilityIdentifier("planDayForm.color")
                } footer: {
                    Text(
                        "Several workouts can share a weekday. A workout for any day can be started whenever you like.",
                        comment: "Plan editor: hint under the weekday of a workout"
                    )
                }
            }
            .navigationTitle(Text("Add workout", comment: "Plan editor: button that adds a workout to the plan; also the title of the sheet"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button {
                        dismiss()
                    } label: {
                        Text("Cancel", comment: "Button: close a sheet without changing anything")
                    }
                    .accessibilityIdentifier("planDayForm.cancel")
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button {
                        add()
                    } label: {
                        Text("Add", comment: "Plan editor: button that saves a new workout")
                    }
                    .disabled(trimmedName.isEmpty)
                    .accessibilityIdentifier("planDayForm.add")
                }
            }
            .sheet(isPresented: $isChoosingColor) {
                PlateColorPickerSheet(selection: colorHex, usedBy: PlanDayEditorView.colorUsage(in: plan, except: nil)) { hex in
                    colorHex = hex
                }
            }
            .planSaveErrorAlert($saveError)
        }
        .task {
            isNameFocused = true
        }
    }

    private func add() {
        do {
            let day = try services.plans.addDay(
                toPlan: plan.id,
                name: trimmedName,
                weekday: weekday == 0 ? nil : weekday,
                colorHex: colorHex,
                now: services.now()
            )
            dismiss()
            onCreated(day)
        } catch {
            saveError = String(describing: error)
        }
    }
}

/// An exercise of a workout as a list row: its name and below it what is planned
/// ("3 sets · 8–12 reps · Rest 1:30"). One element for VoiceOver.
struct PlanItemLabel: View {
    let item: PlanItemRecord
    let exercise: ExerciseRecord?

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.Spacing.xxs) {
            // An exercise name is data: shown as typed, in any language.
            Text(verbatim: name)
                .font(.body)
                .foregroundStyle(.primary)
            Text(verbatim: PlanText.itemSummary(item, exercise: exercise))
                .font(.footnote)
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, minHeight: Theme.Size.minHitTarget, alignment: .leading)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: "\(name), \(PlanText.spokenItemSummary(item, exercise: exercise))"))
    }

    private var name: String {
        exercise?.name ?? String(localized: "Exercise not found", comment: "Title shown when an exercise no longer exists")
    }
}

/// The editor of one workout of a plan (a plan day): name, weekday, plate colour and its exercises.
///
/// Every change is saved at once. Exercises are added from the library (`ExercisePickerSheet`),
/// removed with a swipe (with Undo), reordered by dragging or with the up and down buttons of the
/// reorder mode, and opened to change sets, rep range, rest and weight step (``PlanItemEditorView``).
///
/// Identifiers: `screen.plan.day` (the list), `planDay.name`, `planDay.weekday`, `planDay.color`,
/// `planDay.item.<index>` (an exercise row, in order), `planDay.addExercise`, `planDay.reorder`,
/// `planDay.duplicate`, `planDay.delete`.
struct PlanDayEditorView: View {
    let dayID: UUID

    @Environment(AppServices.self) private var services
    @Environment(SharedSettings.self) private var settings
    @Environment(\.dismiss) private var dismiss

    @State private var plan: PlanRecord?
    @State private var day: PlanDayRecord?
    @State private var exercises: [UUID: ExerciseRecord] = [:]
    @State private var failure: (any Error)?
    @State private var hasLoaded = false
    @State private var saveError: String?
    @State private var nameDraft = ""
    @State private var isAddingExercise = false
    @State private var isChoosingColor = false
    @State private var isReordering = false
    @FocusState private var isNameFocused: Bool

    var body: some View {
        List {
            if let failure {
                Section {
                    ErrorState(failure) { load() }
                        .listRowBackground(Color.clear)
                }
            } else if let day {
                detailsSection(day)
                exercisesSection(day)
                actionsSection(day)
            } else if hasLoaded {
                Section {
                    VStack(alignment: .leading, spacing: Theme.Spacing.xs) {
                        Text("Workout not found", comment: "Title shown when a workout no longer exists")
                            .font(.headline)
                            .accessibilityIdentifier("planDay.notFound")
                        Text("It may have been deleted.", comment: "Shown under 'not found' titles")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    }
                }
            }
        }
        .accessibilityIdentifier("screen.plan.day")
        .navigationTitle(Text(verbatim: day?.name ?? ""))
        .navigationBarTitleDisplayMode(.inline)
        .task(id: Stamp(plans: services.changes.plans, exercises: services.changes.exercises)) {
            load()
        }
        .onChange(of: nameDraft) { _, newValue in
            saveName(newValue)
        }
        .onChange(of: isNameFocused) { _, isFocused in
            if !isFocused {
                nameDraft = day?.name ?? ""
            }
        }
        .sheet(isPresented: $isAddingExercise) {
            ExercisePickerSheet(title: "Add exercise") { exercise in
                perform { try services.plans.addItem(toDay: dayID, exerciseID: exercise.id, now: services.now()) }
            }
        }
        .sheet(isPresented: $isChoosingColor) {
            PlateColorPickerSheet(
                selection: day?.colorHex ?? "",
                usedBy: plan.map { Self.colorUsage(in: $0, except: dayID) } ?? [:]
            ) { hex in
                perform { try services.plans.setColor(hex, ofDay: dayID, now: services.now()) }
            }
        }
        .planSaveErrorAlert($saveError)
    }

    /// The names of the workouts of a plan by the plate colour they use (normalized hex).
    /// - Parameter excluded: A workout that is left out: the one whose colour is being chosen.
    static func colorUsage(in plan: PlanRecord, except excluded: UUID?) -> [String: [String]] {
        var usage: [String: [String]] = [:]
        for day in plan.orderedDays where day.id != excluded {
            usage[PlateColor(hex: day.colorHex).hex, default: []].append(day.name)
        }
        return usage
    }

    // MARK: Sections

    private func detailsSection(_ day: PlanDayRecord) -> some View {
        Section {
            TextField(
                text: $nameDraft,
                prompt: Text("Workout name", comment: "Plan editor: the name field of a workout")
            ) {
                Text("Workout name", comment: "Plan editor: the name field of a workout")
            }
            .typedTextFollowsLayout()
            .focused($isNameFocused)
            .submitLabel(.done)
            .accessibilityIdentifier("planDay.name")

            PlanWeekdayPicker(
                selection: Binding(
                    get: { PlanEditing.validWeekday(day.weekday) ?? 0 },
                    set: { newValue in
                        perform { try services.plans.setWeekday(newValue == 0 ? nil : newValue, ofDay: dayID, now: services.now()) }
                    }
                ),
                firstWeekday: settings.firstWeekday
            )
            .accessibilityIdentifier("planDay.weekday")

            PlateColorRow(hex: day.colorHex) {
                isChoosingColor = true
            }
            .accessibilityIdentifier("planDay.color")
        } header: {
            Text("Workout", comment: "Plan editor: header of the name, weekday and colour of a workout")
        } footer: {
            Text(
                "Several workouts can share a weekday. A workout for any day can be started whenever you like.",
                comment: "Plan editor: hint under the weekday of a workout"
            )
        }
    }

    private func exercisesSection(_ day: PlanDayRecord) -> some View {
        let items = day.orderedItems
        return Section {
            if items.isEmpty {
                VStack(alignment: .leading, spacing: Theme.Spacing.xs) {
                    Text("No exercises yet", comment: "Plan editor: title of a workout without exercises")
                        .font(.headline)
                        .accessibilityIdentifier("planDay.empty")
                    Text("Add the exercises of this workout from the library.", comment: "Plan editor: explanation shown in a workout without exercises")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
                .padding(.vertical, Theme.Spacing.xs)
            } else {
                ForEach(Array(items.enumerated()), id: \.element.id) { index, item in
                    itemRow(item, at: index, of: items)
                }
                .onMove { offsets, destination in
                    perform { try services.plans.moveItems(inDay: dayID, fromOffsets: offsets, toOffset: destination, now: services.now()) }
                }
                .onDelete { offsets in
                    for index in offsets where items.indices.contains(index) {
                        let itemID = items[index].id
                        perform { try services.plans.deleteItem(itemID, now: services.now(), undo: services.undo) }
                    }
                }
            }

            Button {
                isAddingExercise = true
            } label: {
                Label {
                    Text("Add exercise", comment: "Button and sheet title: add an exercise from the library")
                } icon: {
                    Image(systemName: "plus")
                        .accessibilityHidden(true)
                }
            }
            .accessibilityIdentifier("planDay.addExercise")

            if items.count > 1 {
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
                .accessibilityIdentifier("planDay.reorder")
            }
        } header: {
            Text("Exercises", comment: "Plan editor: header of the exercises of a workout")
        } footer: {
            PlanChangeNote()
        }
    }

    @ViewBuilder
    private func itemRow(_ item: PlanItemRecord, at index: Int, of items: [PlanItemRecord]) -> some View {
        let exercise = exercises[item.exerciseID]
        if isReordering {
            PlanReorderRow(
                name: exercise?.name ?? "",
                identifier: "planDay.item.\(index)",
                canMoveUp: index > 0,
                canMoveDown: index < items.count - 1,
                onMoveUp: { move(item, by: -1, in: items) },
                onMoveDown: { move(item, by: 1, in: items) }
            ) {
                PlanItemLabel(item: item, exercise: exercise)
            }
        } else {
            NavigationLink(value: PlanRoute.item(day: dayID, item: item.id)) {
                PlanItemLabel(item: item, exercise: exercise)
            }
            .accessibilityIdentifier("planDay.item.\(index)")
        }
    }

    private func actionsSection(_ day: PlanDayRecord) -> some View {
        Section {
            Button {
                duplicate(day)
            } label: {
                Label {
                    Text("Duplicate workout", comment: "Plan editor: button that copies a workout with its exercises")
                } icon: {
                    Image(systemName: "plus.square.on.square")
                        .accessibilityHidden(true)
                }
            }
            .accessibilityIdentifier("planDay.duplicate")

            Button(role: .destructive) {
                delete(day)
            } label: {
                Label {
                    Text("Delete workout", comment: "Plan editor: button that deletes a workout from the plan; it can be undone")
                } icon: {
                    Image(systemName: "trash")
                        .accessibilityHidden(true)
                }
                .foregroundStyle(Theme.negative)
            }
            .accessibilityIdentifier("planDay.delete")
        } footer: {
            Text("Deleting a workout from the plan keeps your workout history.", comment: "Plan editor: footer under the delete button of a workout")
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
            failure = nil
            if !isNameFocused {
                nameDraft = foundDay?.name ?? ""
            }
            if (foundDay?.items.count ?? 0) < 2 {
                isReordering = false
            }
        } catch {
            failure = error
        }
        hasLoaded = true
    }

    /// What the screen depends on.
    private struct Stamp: Equatable {
        var plans: Int
        var exercises: Int
    }

    // MARK: Writing

    /// Runs a change, shows why it failed if it did, and reads the workout again.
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
        guard let day else { return }
        let name = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty, name != day.name else { return }
        perform { try services.plans.renameDay(dayID, to: name, now: services.now()) }
    }

    private func move(_ item: PlanItemRecord, by offset: Int, in items: [PlanItemRecord]) {
        guard let order = PlanEditing.order(of: items.map(\.id), moving: item.id, by: offset) else { return }
        perform { try services.plans.reorderItems(inDay: dayID, order: order, now: services.now()) }
    }

    private func duplicate(_ day: PlanDayRecord) {
        var isCopied = false
        perform {
            let taken = plan?.days.map(\.name) ?? []
            let name = PlanText.copyName(of: day.name, taken: taken)
            try PlanEditing.duplicateDay(
                dayID,
                named: name,
                in: services.plans,
                knownExercises: Set(exercises.keys),
                now: services.now()
            )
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
        PlanDayEditorView(dayID: SeedData.PlanID.upperA)
    }
    .shellPreviewEnvironment()
}

#Preview("Workout of a plan, Hebrew") {
    NavigationStack {
        PlanDayEditorView(dayID: SeedData.PlanID.upperA)
    }
    .shellPreviewEnvironment()
    .environment(\.locale, Locale(identifier: "he"))
    .environment(\.layoutDirection, .rightToLeft)
}
