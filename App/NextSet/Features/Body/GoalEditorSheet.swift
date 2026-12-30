import LiftCore
import LiftData
import SwiftUI

/// What the goal editor holds while it is open: the weights as typed in the display unit, the dates as
/// picked. An empty field means "not set"; nothing is assumed in its place.
struct GoalInput: Equatable {
    /// What is wrong with the input. **Save** is refused while there is a problem.
    enum Problem: Equatable, CaseIterable {
        /// A weight field holds something that is not a number above zero.
        case invalidWeight
        /// The lowest weight of the range is above the highest.
        case rangeOrder
    }

    var targetMin = ""
    var targetMax = ""
    var targetDate: Date?
    var startWeight = ""
    var startDate: Date?

    /// An empty editor.
    init() {}

    /// The editor of a stored goal, with its weights shown in `unit`.
    init(goal: GoalRecord?, unit: WeightUnit) {
        func text(_ kilograms: Double?) -> String {
            kilograms.map { Formatting.weight(kilograms: $0, in: unit, purpose: .body) } ?? ""
        }
        targetMin = text(goal?.targetMinKg)
        targetMax = text(goal?.targetMaxKg)
        targetDate = goal?.targetDate
        startWeight = text(goal?.startWeightKg)
        startDate = goal?.startDate
    }

    /// One weight field: empty, a weight in kg, or something that cannot be stored.
    enum Parsed: Equatable {
        case empty
        case kilograms(Double)
        case invalid
    }

    /// Reads one weight field typed in `unit`.
    static func parse(_ text: String, unit: WeightUnit) -> Parsed {
        if text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            return .empty
        }
        guard let value = NumberInput.kilograms(text, unit: unit), value.isFinite, value > 0 else {
            return .invalid
        }
        return .kilograms(value)
    }

    /// What is wrong, in the order the messages are shown. Empty when the goal can be saved.
    func problems(unit: WeightUnit) -> [Problem] {
        var problems: [Problem] = []
        let fields = [targetMin, targetMax, startWeight].map { Self.parse($0, unit: unit) }
        if fields.contains(.invalid) {
            problems.append(.invalidWeight)
        }
        if case .kilograms(let low) = fields[0], case .kilograms(let high) = fields[1], low > high {
            problems.append(.rangeOrder)
        }
        return problems
    }

    /// Writes the input into a goal. Fields the editor does not show (the daily targets of Release 2)
    /// are left as they are.
    /// - Parameters:
    ///   - goal: The stored goal, or an empty one.
    ///   - unit: The unit the weights were typed in.
    ///   - original: The input the editor started with. A weight whose text was not touched keeps its
    ///     stored value exactly: showing a goal in lb and saving it again must not move it.
    func apply(to goal: inout GoalRecord, unit: WeightUnit, original: GoalInput? = nil) {
        func resolve(_ text: String, _ originalText: String?, _ stored: Double?) -> Double? {
            if let originalText, originalText == text {
                return stored
            }
            if case .kilograms(let value) = Self.parse(text, unit: unit) {
                return value
            }
            return nil
        }
        goal.targetMinKg = resolve(targetMin, original?.targetMin, goal.targetMinKg)
        goal.targetMaxKg = resolve(targetMax, original?.targetMax, goal.targetMaxKg)
        goal.startWeightKg = resolve(startWeight, original?.startWeight, goal.startWeightKg)
        goal.targetDate = targetDate
        goal.startDate = startDate
    }

    /// The sentence of a problem.
    static func message(for problem: Problem, language: DisplayLanguage = .app) -> String {
        switch problem {
        case .invalidWeight:
            String(localized: "Enter a weight above zero, or leave the field empty.", bundle: language.bundle)
        case .rangeOrder:
            String(localized: "The lowest weight cannot be above the highest.", bundle: language.bundle)
        }
    }
}

/// The goal editor (docs/DESIGN.md 4.5): target range, target date, start weight and start date.
/// **Save** stores the goal at once (`BodyStore.setGoal`); **Cancel** changes nothing. The daily targets
/// of Release 2 are not shown and keep their stored values (docs/decisions/body.md).
///
/// Identifiers for UI tests: `goal.sheet`, `goal.min`, `goal.max`, `goal.startWeight` (text fields, each
/// with a `.clear` button while it holds text), `goal.targetDate.toggle`, `goal.targetDate`,
/// `goal.startDate.toggle`, `goal.startDate`, `goal.save`, `goal.cancel`, `goal.error`.
struct GoalEditorSheet: View {
    private enum Field: Hashable {
        case targetMin
        case targetMax
        case startWeight
    }

    /// How far ahead a new target date starts: twelve weeks.
    static let defaultTargetDays = 84
    private static let errorID = "goal.error"

    @Environment(AppServices.self) private var services
    @Environment(SharedSettings.self) private var settings
    @Environment(\.dismiss) private var dismiss
    @State private var input = GoalInput()
    @State private var original: GoalInput?
    @State private var showsProblems = false
    @State private var failureMessage: String?
    @State private var isPrepared = false
    /// Counts the refused saves: each one scrolls the messages into view.
    @State private var refusals = 0
    @FocusState private var focus: Field?

    private var unit: WeightUnit { settings.weightUnit }

    /// The problems to show: none before the first refused **Save**, afterwards they follow the input.
    private var shownProblems: [GoalInput.Problem] {
        showsProblems ? input.problems(unit: unit) : []
    }

    private var today: Date {
        Calendar.current.startOfDay(for: services.now())
    }

    private var targetDateHasPassed: Bool {
        guard let date = input.targetDate else { return false }
        let calendar = Calendar.current
        return DayKey(date, calendar: calendar) <= DayKey(services.now(), calendar: calendar)
    }

    var body: some View {
        NavigationStack {
            ScrollViewReader { proxy in
                Form {
                    // What is wrong comes first, right under the bar with Save, so it is in view whatever
                    // the keyboard covers.
                    if !shownProblems.isEmpty || failureMessage != nil {
                        Section {
                            ForEach(shownProblems, id: \.self) { problem in
                                ReasonLine(.warning, verbatim: GoalInput.message(for: problem))
                            }
                            if let failureMessage {
                                ReasonLine(.warning, verbatim: failureMessage)
                            }
                        }
                        .accessibilityIdentifier("goal.error")
                        .id(Self.errorID)
                    }

                    Section {
                        weightField(
                            Text("Lowest weight", comment: "Goal editor: the lower end of the target range"),
                            text: $input.targetMin,
                            field: .targetMin,
                            identifier: "goal.min"
                        )
                        weightField(
                            Text("Highest weight", comment: "Goal editor: the upper end of the target range"),
                            text: $input.targetMax,
                            field: .targetMax,
                            identifier: "goal.max"
                        )
                    } header: {
                        Text("Target range", comment: "Goal editor: heading of the lowest and highest target weight")
                    } footer: {
                        Text(
                            "Your 7-day average is compared with this range. For one target weight, enter the same number twice.",
                            comment: "Goal editor: explains the target range"
                        )
                    }

                    Section {
                        dateRows(
                            Text("Target date", comment: "Goal: the date by which the target range should be reached"),
                            date: $input.targetDate,
                            start: Calendar.current.date(byAdding: .day, value: Self.defaultTargetDays, to: today) ?? today,
                            identifier: "goal.targetDate"
                        )
                        if targetDateHasPassed {
                            ReasonLine(.warning, text: "The target date has passed")
                                .accessibilityIdentifier("goal.targetDate.passed")
                        }
                    } footer: {
                        Text(
                            "The rate you need is the distance to the range divided by the weeks until this date.",
                            comment: "Goal editor: explains what the target date is used for"
                        )
                    }

                    Section {
                        weightField(
                            Text("Start weight", comment: "Goal: the body weight at the start"),
                            text: $input.startWeight,
                            field: .startWeight,
                            identifier: "goal.startWeight"
                        )
                        dateRows(
                            Text("Start date", comment: "Goal: the date the start weight was measured"),
                            date: $input.startDate,
                            start: today,
                            identifier: "goal.startDate"
                        )
                    } header: {
                        Text("Start", comment: "Goal editor: heading of the start weight and start date")
                    }
                }
                .accessibilityIdentifier("goal.sheet")
                .onChange(of: refusals) {
                    // What is wrong is said at the top: bring it into view.
                    proxy.scrollTo(Self.errorID, anchor: .top)
                }
            }
            .navigationTitle(Text("Goal", comment: "Body: heading of the weight goal and title of its editor"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button {
                        dismiss()
                    } label: {
                        Text("Cancel", comment: "Button: close a sheet without changing anything")
                    }
                    .accessibilityIdentifier("goal.cancel")
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button {
                        save()
                    } label: {
                        Text("Save", comment: "Button: store what was entered and close the sheet")
                    }
                    .accessibilityIdentifier("goal.save")
                }
                ToolbarItemGroup(placement: .keyboard) {
                    Spacer()
                    Button {
                        focus = nil
                    } label: {
                        Text("Done", comment: "Button: close a sheet or dismiss a message")
                    }
                    .accessibilityIdentifier("goal.keyboardDone")
                }
            }
            .onAppear {
                prepare()
            }
        }
    }

    // MARK: Rows

    private func weightField(_ title: Text, text: Binding<String>, field: Field, identifier: String) -> some View {
        LabeledContent {
            HStack(spacing: Theme.Spacing.xs) {
                TextField(text: text, prompt: Text(verbatim: Formatting.blank)) {
                    title
                }
                .keyboardType(.decimalPad)
                .multilineTextAlignment(.trailing)
                .font(.numberBody)
                .focused($focus, equals: field)
                .frame(minWidth: Theme.Size.minHitTarget)
                .fixedSize(horizontal: true, vertical: false)
                .accessibilityIdentifier(identifier)
                Text(verbatim: unit.symbol)
                    .foregroundStyle(.secondary)
                    .accessibilityLabel(Text(unit.localizedName))
                if !text.wrappedValue.isEmpty {
                    Button {
                        text.wrappedValue = ""
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                            .foregroundStyle(.secondary)
                            .frame(minWidth: Theme.Size.minHitTarget, minHeight: Theme.Size.minHitTarget)
                            .contentShape(.rect)
                    }
                    .buttonStyle(.borderless)
                    .accessibilityLabel(Text("Clear", comment: "Button: empty a text field"))
                    .accessibilityIdentifier("\(identifier).clear")
                }
            }
            .numbersLeftToRight()
        } label: {
            title
        }
        .frame(minHeight: Theme.Size.minHitTarget)
    }

    /// A switch that says whether the date is set, and the date under it while it is.
    @ViewBuilder
    private func dateRows(_ title: Text, date: Binding<Date?>, start: Date, identifier: String) -> some View {
        Toggle(isOn: Binding(
            get: { date.wrappedValue != nil },
            set: { isOn in date.wrappedValue = isOn ? (date.wrappedValue ?? start) : nil }
        )) {
            title
        }
        .accessibilityIdentifier("\(identifier).toggle")
        if let value = date.wrappedValue {
            DatePicker(
                selection: Binding(get: { value }, set: { date.wrappedValue = $0 }),
                displayedComponents: .date
            ) {
                Text("Date", comment: "Goal editor: label of a date picker")
            }
            .accessibilityIdentifier(identifier)
        }
    }

    // MARK: Actions

    private func prepare() {
        guard !isPrepared else { return }
        isPrepared = true
        do {
            let stored = GoalInput(goal: try services.body.goal(), unit: unit)
            input = stored
            original = stored
        } catch {
            failureMessage = LTR.isolate(String(describing: error))
        }
    }

    private func save() {
        guard input.problems(unit: unit).isEmpty else {
            showsProblems = true
            refusals += 1
            return
        }
        do {
            let edited = self.input
            let started = self.original
            let typedIn = self.unit
            try services.body.setGoal(now: services.now()) { goal in
                edited.apply(to: &goal, unit: typedIn, original: started)
            }
            dismiss()
        } catch {
            let details = LTR.isolate(String(describing: error))
            failureMessage = String(localized: "The goal was not saved. \(details)")
            refusals += 1
        }
    }
}

#Preview("Goal") {
    GoalEditorSheet()
        .shellPreviewEnvironment()
}
