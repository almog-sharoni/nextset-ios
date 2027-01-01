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
            String(localized: "The first number must be the smaller one.", bundle: language.bundle)
        }
    }
}

/// The goal (drawing 43): a range with two big numbers, the date to reach it by (optional) and where it started.
/// **Save** stores it; closing changes nothing. The daily targets are not shown and keep their stored values (D-427).
///
/// Identifiers for UI tests: `goal.sheet`, `goal.min`, `goal.max`, `goal.hasTargetDate`, `goal.targetDate`, `goal.start`,
/// `goal.startWeight`, `goal.startDate`, `goal.rate`, `goal.save`, `goal.error`.
struct GoalEditorSheet: View {
    /// How far ahead a new target date starts: 12 weeks.
    static let defaultTargetDays = 84

    @Environment(AppServices.self) private var services
    @Environment(SharedSettings.self) private var settings
    @Environment(\.dismiss) private var dismiss
    @State private var input = GoalInput()
    @State private var original: GoalInput?
    @State private var showsProblems = false
    @State private var showsStart = false
    @State private var failureMessage: String?
    @State private var isPrepared = false
    @State private var measurements: [BodyMeasurementRecord] = []

    private var unit: WeightUnit { settings.weightUnit }

    private var today: Date {
        Calendar.current.startOfDay(for: services.now())
    }

    private var problems: [GoalInput.Problem] {
        let found = input.problems(unit: unit)
        // A range the wrong way round is said at once; the rest only after Save.
        return showsProblems ? found : found.filter { $0 == .rangeOrder }
    }

    var body: some View {
        ScrollView {
            VStack(spacing: Theme.Spacing.m) {
                SheetHeader("Your goal", second: "A range, not one number.") { dismiss() }
                AdaptiveStack(spacing: Theme.Spacing.m, rowAlignment: .top) {
                    number(
                        LocalizedStringResource("From", comment: "Goal: the lowest weight of the range"),
                        text: $input.targetMin, identifier: "goal.min"
                    )
                    number(
                        LocalizedStringResource("To", comment: "Goal: the highest weight of the range"),
                        text: $input.targetMax, identifier: "goal.max"
                    )
                }
                ForEach(problems, id: \.self) { problem in
                    Text(verbatim: GoalInput.message(for: problem))
                        .typeStyle(.second)
                        .foregroundStyle(Theme.destructive)
                        .accessibilityIdentifier("goal.error")
                }
                RowLine()
                targetDateRow
                RowLine()
                startRows
                if let rate = rateLine {
                    Text(verbatim: rate)
                        .typeStyle(.sentence)
                        .foregroundStyle(Theme.sub)
                        .multilineTextAlignment(.center)
                        .accessibilityIdentifier("goal.rate")
                }
                if let failureMessage {
                    Text(verbatim: failureMessage)
                        .typeStyle(.second)
                        .foregroundStyle(Theme.destructive)
                        .accessibilityIdentifier("goal.error")
                }
            }
            .foregroundStyle(Theme.ink)
            .padding(.horizontal, Theme.Spacing.margin)
            .padding(.bottom, Theme.Spacing.l)
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("goal.sheet")
        }
        .scrollDismissesKeyboard(.interactively)
        .safeAreaInset(edge: .bottom) {
            MainButton("Save") { save() }
                .padding(.horizontal, Theme.Spacing.margin)
                .padding(.vertical, Theme.Spacing.s)
                .background(Theme.page)
                .accessibilityIdentifier("goal.save")
        }
        .screenBackground()
        .workoutColors(.plain)
        // Full height: in a lower sheet the swipe that puts the keyboard away also closed the sheet, and what was typed was lost.
        .presentationDetents([.large])
        .presentationDragIndicator(.visible)
        .onAppear { prepare() }
    }

    private func number(_ title: LocalizedStringResource, text: Binding<String>, identifier: String) -> some View {
        VStack(spacing: Theme.Spacing.xxs) {
            Text(title)
                .typeStyle(.body)
                .foregroundStyle(Theme.sub)
            TextField(text: text, prompt: Text(verbatim: Formatting.blank)) {
                Text(title)
            }
            .keyboardType(.decimalPad)
            .multilineTextAlignment(.center)
            .font(.system(size: 80, design: .rounded))
            .tracking(80 * TypeStyle.digitTracking)
            .minimumScaleFactor(0.5)
            .numbersLeftToRight()
            .accessibilityIdentifier(identifier)
            .accessibilityAdjustableAction { direction in
                step(text, direction == .increment ? 1 : -1)
            }
            Text(verbatim: unit.shortName())
                .typeStyle(.body)
                .foregroundStyle(Theme.sub)
            // Not left to right: minus is on the leading side everywhere.
            StepperCapsule { steps in step(text, steps) }
        }
        .frame(maxWidth: .infinity)
    }

    private var targetDateRow: some View {
        AdaptiveStack(spacing: Theme.Spacing.xs) {
            Text("Reach it by", comment: "Goal: the date the goal should be reached")
                .typeStyle(.body)
                .frame(maxWidth: .infinity, alignment: .leading)
            HStack(spacing: Theme.Spacing.s) {
                if let date = input.targetDate {
                    DatePicker(
                        selection: Binding(get: { date }, set: { input.targetDate = $0 }),
                        in: min(date, today)...,
                        displayedComponents: .date
                    ) {
                        Text("Reach it by", comment: "Goal: the date the goal should be reached")
                    }
                    .labelsHidden()
                    .accessibilityIdentifier("goal.targetDate")
                }
                Toggle(isOn: Binding(
                    get: { input.targetDate != nil },
                    set: { isOn in
                        input.targetDate = isOn
                            ? Calendar.current.date(byAdding: .day, value: Self.defaultTargetDays, to: today)
                            : nil
                    }
                )) {
                    Text("Reach it by", comment: "Goal: the date the goal should be reached")
                }
                .labelsHidden()
                .tint(WorkoutColors.plain.plate)
                .toggleStyle(.nextSet)
                .accessibilityIdentifier("goal.hasTargetDate")
            }
        }
        .frame(minHeight: 52)
    }

    @ViewBuilder
    private var startRows: some View {
        Button { showsStart.toggle() } label: {
            AdaptiveStack(spacing: Theme.Spacing.xs) {
                Text("Started at", comment: "Goal: the weight and day the goal started from")
                    .typeStyle(.body)
                    .foregroundStyle(Theme.ink)
                    .frame(maxWidth: .infinity, alignment: .leading)
                Text(verbatim: startText)
                    .typeStyle(.body)
                    .foregroundStyle(Theme.ink)
                    .padding(.horizontal, Theme.Spacing.m)
                    .frame(minHeight: 36)
                    .background(Theme.soft, in: Capsule())
            }
            .frame(minHeight: 52)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("goal.start")
        if showsStart {
            TextField(text: $input.startWeight) {
                Text("Start weight", comment: "Goal: the weight the goal started from")
            }
            .keyboardType(.decimalPad)
            .typedTextFollowsLayout()
            .frame(minHeight: 52)
            .accessibilityIdentifier("goal.startWeight")
            DateRow("Date", identifier: "goal.startDate") {
                DatePicker(
                    selection: Binding(get: { input.startDate ?? today }, set: { input.startDate = $0 }),
                    in: ...max(today, input.startDate ?? today),
                    displayedComponents: .date
                ) {
                    Text("Date", comment: "Name of the date of something")
                }
            }
        }
    }

    /// "83.2 kg, Jan 18"; "–" while nothing is set.
    private var startText: String {
        var parts: [String] = []
        if !input.startWeight.isEmpty {
            parts.append(unit.measure(input.startWeight))
        }
        if let date = input.startDate {
            parts.append(ShortDate.day(date, now: services.now()))
        }
        return parts.isEmpty ? Formatting.blank : parts.joined(separator: ", ")
    }

    /// "That is 0.14 kg a week from now on."; `nil` when LiftCore cannot say.
    private var rateLine: String? {
        guard input.problems(unit: unit).isEmpty else { return nil }
        var goal = GoalRecord(updatedAt: services.now())
        input.apply(to: &goal, unit: unit)
        let summary = Trend.weightSummary(
            measurements: measurements, goal: goal, now: services.now(), calendar: .current
        )
        guard let needed = summary.neededWeeklyRateKg else { return nil }
        let number = Formatting.number(abs(Units.convert(needed, from: .kg, to: unit)), maxDecimals: 2)
        let amount = unit.measure(number)
        return String(localized: "That is \(amount) a week from now on.", bundle: .appLanguage, comment: "Goal: the needed weekly change")
    }

    private func step(_ text: Binding<String>, _ steps: Int) {
        let delta = Double(steps) * (unit == .kg ? 0.5 : 1)
        // An empty field starts from the last weigh-in.
        let last = measurements.last { $0.kind == .weight }.map {
            MeasurementInput.inputText(forStored: $0.value, kind: .weight, unit: unit)
        }
        if let next = MeasurementInput.stepped(text.wrappedValue, by: delta, startingFrom: last) {
            text.wrappedValue = next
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
            measurements = try services.body.measurements()
        } catch {
            failureMessage = LTR.isolate(String(describing: error))
        }
    }

    private func save() {
        guard input.problems(unit: unit).isEmpty else {
            showsProblems = true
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
            failureMessage = String(localized: "The goal was not saved. \(details)", bundle: .appLanguage)
        }
    }
}

#Preview("Goal") {
    GoalEditorSheet()
        .shellPreviewEnvironment()
}
