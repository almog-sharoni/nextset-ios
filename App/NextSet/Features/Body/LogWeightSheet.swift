import LiftCore
import LiftData
import SwiftUI

/// A sheet to log one body weight (docs/DESIGN.md 4.5): the weight in the user's unit with −/+ 0.1,
/// when it was measured, whether it is approximate, and a note. Used by the Body tab, by Today's
/// reminder and by the "log weight" shortcut.
///
/// ```swift
/// .sheet(isPresented: $isLogging) {
///     LogWeightSheet { measurement in
///         highlight(measurement.id)
///     }
/// }
/// ```
///
/// **Save** stores the weight at once (`BodyStore.logWeight`), calls `onSaved` with the stored
/// measurement and closes the sheet; `services.changes.body` moves, so every screen that shows weights
/// reads again by itself. **Cancel** stores nothing. An error is shown in the sheet, which stays open.
///
/// The field starts empty and shows the last weigh-in, which is also where − and + start from. **Save** stores what
/// is shown and names it ("Save 83 kg"), so that the same weight as last time is one tap. Without an earlier
/// weigh-in Save waits for a number.
///
/// `init(editing:onSaved:)` opens a stored weigh-in instead: **Save** changes it, **Delete** removes it
/// through the undo service and closes the sheet (the Undo toast of the shell appears behind it).
///
/// Identifiers for UI tests: `logWeight.sheet` (the form), `logWeight.value` (the text field),
/// `logWeight.minus`, `logWeight.plus`, `logWeight.date`, `logWeight.approximate`, `logWeight.note`,
/// `logWeight.save`, `logWeight.cancel`, `logWeight.delete`, `logWeight.error`.
struct LogWeightSheet: View {
    private let editing: BodyMeasurementRecord?
    private let onSaved: (BodyMeasurementRecord) -> Void

    /// Creates the sheet for a new weigh-in.
    /// - Parameter onSaved: Called with the stored measurement after **Save**, before the sheet closes.
    init(onSaved: @escaping (BodyMeasurementRecord) -> Void = { _ in }) {
        editing = nil
        self.onSaved = onSaved
    }

    /// Creates the sheet for a stored weigh-in.
    /// - Parameters:
    ///   - measurement: The weigh-in to change or delete.
    ///   - onSaved: Called with the stored measurement after **Save**, before the sheet closes.
    init(editing measurement: BodyMeasurementRecord, onSaved: @escaping (BodyMeasurementRecord) -> Void = { _ in }) {
        editing = measurement
        self.onSaved = onSaved
    }

    var body: some View {
        MeasurementSheet(kind: .weight, editing: editing, onSaved: onSaved)
    }

    // MARK: Logic

    /// The weight in kg for what was typed in `unit`; `nil` unless it is a positive number.
    static func kilograms(fromInput text: String, unit: WeightUnit) -> Double? {
        MeasurementInput.storedValue(fromInput: text, kind: .weight, unit: unit)
    }

    /// Stores a weight typed in `unit`.
    /// - Parameters:
    ///   - text: The number as typed.
    ///   - unit: The unit the user works in.
    ///   - date: When it was measured; `nil` for `now`.
    ///   - isApproximate: Whether the value is marked approximate.
    ///   - note: A note; spaces around it are dropped.
    ///   - now: The current time.
    ///   - store: The body store.
    /// - Returns: The stored measurement.
    /// - Throws: ``StoreError/invalidValue(field:)`` when the text is not a positive number.
    @discardableResult
    static func log(
        _ text: String,
        unit: WeightUnit,
        date: Date?,
        isApproximate: Bool = false,
        note: String = "",
        now: Date,
        in store: BodyStore
    ) throws(StoreError) -> BodyMeasurementRecord {
        try MeasurementInput.save(
            text, kind: .weight, unit: unit, date: date, isApproximate: isApproximate, note: note, now: now, in: store
        )
    }

    /// The sentence shown when saving failed.
    static func message(for error: any Error, language: DisplayLanguage = .app) -> String {
        MeasurementInput.message(for: error, kind: .weight, language: language)
    }
}

/// A sheet to log one waist measurement in cm, or to change or delete a stored one. Same form as
/// ``LogWeightSheet``.
///
/// Identifiers for UI tests: as for the weight sheet with the prefix `logWaist.`.
struct LogWaistSheet: View {
    private let editing: BodyMeasurementRecord?
    private let onSaved: (BodyMeasurementRecord) -> Void

    /// Creates the sheet.
    /// - Parameters:
    ///   - measurement: A stored waist measurement to change or delete; `nil` for a new one.
    ///   - onSaved: Called with the stored measurement after **Save**, before the sheet closes.
    init(editing measurement: BodyMeasurementRecord? = nil, onSaved: @escaping (BodyMeasurementRecord) -> Void = { _ in }) {
        editing = measurement
        self.onSaved = onSaved
    }

    var body: some View {
        MeasurementSheet(kind: .waist, editing: editing, onSaved: onSaved)
    }
}

// MARK: - Input rules

/// What the measurement sheets do with the text that was typed. Pure functions, covered by unit tests.
enum MeasurementInput {
    /// What one tap on − or + changes, in the unit that is typed: 0.1 for a weight, 0.5 cm for a waist.
    static func step(for kind: MeasurementKind) -> Double {
        kind == .weight ? 0.1 : 0.5
    }

    /// The symbol next to the field: the weight unit, or cm for a waist.
    static func unitSymbol(for kind: MeasurementKind, unit: WeightUnit) -> String {
        kind == .weight ? unit.shortName() : BodyText.centimetreSymbol()
    }

    /// The value to store for what was typed: kg for a weight typed in `unit`, cm for a waist. `nil`
    /// unless the text is a positive number.
    static func storedValue(fromInput text: String, kind: MeasurementKind, unit: WeightUnit) -> Double? {
        let value = kind == .weight ? NumberInput.kilograms(text, unit: unit) : NumberInput.decimal(text)
        guard let value, value.isFinite, value > 0 else { return nil }
        return value
    }

    /// The value a new entry's Save button names, "83 kg": only when there is an earlier value, so that a tap
    /// without looking is seen for what it stores. `nil` for plain "Save".
    static func namedValue(
        _ entered: String, kind: MeasurementKind, unit: WeightUnit, language: DisplayLanguage = .app
    ) -> String? {
        guard storedValue(fromInput: entered, kind: kind, unit: unit) != nil, let value = NumberInput.decimal(entered) else {
            return nil
        }
        let number = Formatting.number(value, maxDecimals: 2)
        return kind == .weight
            ? unit.measure(number, in: language)
            : LTR.measure(number, unit: BodyText.centimetreSymbol(in: language), in: language)
    }

    /// A stored value as the text of the field: `"82.4"`, in lb `"181.7"`, a waist `"88.5"`.
    static func inputText(forStored value: Double, kind: MeasurementKind, unit: WeightUnit) -> String {
        kind == .weight
            ? Formatting.weight(kilograms: value, in: unit, purpose: .body)
            : BodyText.centimetreNumber(value)
    }

    /// The text after one tap on − or +.
    /// - Parameters:
    ///   - text: The field as it is.
    ///   - delta: The change, negative for −.
    ///   - fallback: Where to start when the field holds no number: the last measurement, as text.
    /// - Returns: The new text; `nil` when there is nothing to start from or the result would not be
    ///   above zero.
    static func stepped(_ text: String, by delta: Double, startingFrom fallback: String? = nil) -> String? {
        guard let current = NumberInput.decimal(text) ?? fallback.flatMap({ NumberInput.decimal($0) }) else {
            return nil
        }
        let next = ((current + delta) * 100).rounded() / 100
        guard next > 0 else { return nil }
        return Formatting.number(next, maxDecimals: 2)
    }

    /// Stores what the sheet holds: a new measurement, or a change of `original`.
    /// - Parameters:
    ///   - text: The number as typed.
    ///   - kind: Weight or waist.
    ///   - unit: The weight unit the user works in (not used for a waist).
    ///   - date: When it was measured; `nil` for `now` (new) or unchanged (edit).
    ///   - isApproximate: Whether the value is marked approximate.
    ///   - note: A note; spaces around it are dropped.
    ///   - original: The stored measurement that is edited; `nil` to log a new one.
    ///   - originalText: The text the field started with. While the text is still that, the stored value
    ///     is kept exactly: showing a weight in lb and saving it again must not move it.
    ///   - now: The current time.
    ///   - store: The body store.
    /// - Throws: ``StoreError/invalidValue(field:)`` when the text is not a positive number.
    @MainActor
    @discardableResult
    static func save(
        _ text: String,
        kind: MeasurementKind,
        unit: WeightUnit,
        date: Date?,
        isApproximate: Bool,
        note: String,
        replacing original: BodyMeasurementRecord? = nil,
        originalText: String? = nil,
        now: Date,
        in store: BodyStore
    ) throws(StoreError) -> BodyMeasurementRecord {
        guard let value = storedValue(fromInput: text, kind: kind, unit: unit) else {
            throw StoreError.invalidValue(field: kind == .weight ? "weight" : "waist")
        }
        let cleanNote = note.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let original else {
            return try store.log(
                kind: kind, value: value, date: date, isApproximate: isApproximate, note: cleanNote, now: now
            )
        }
        let keepsValue = originalText != nil && text == originalText
        return try store.update(original.id, now: now) { record in
            if !keepsValue {
                record.value = value
            }
            if let date {
                record.date = date
            }
            record.isApproximate = isApproximate
            record.note = cleanNote
        }
    }

    /// The sentence shown when saving failed.
    static func message(for error: any Error, kind: MeasurementKind, language: DisplayLanguage = .app) -> String {
        let bundle = language.bundle
        if case .invalidValue? = error as? StoreError {
            return kind == .weight
                ? String(localized: "Enter a weight above zero.", bundle: bundle)
                : String(localized: "Enter a measurement above zero.", bundle: bundle)
        }
        let details = LTR.isolate(String(describing: error))
        return kind == .weight
            ? String(localized: "The weight was not saved. \(details)", bundle: bundle)
            : String(localized: "The measurement was not saved. \(details)", bundle: bundle)
    }

    /// The sentence shown when deleting failed.
    static func deleteMessage(for error: any Error, language: DisplayLanguage = .app) -> String {
        let details = LTR.isolate(String(describing: error))
        return String(localized: "The measurement was not deleted. \(details)", bundle: language.bundle)
    }
}

// MARK: - The form

/// The sheet behind ``LogWeightSheet`` and ``LogWaistSheet`` (drawings 40 and 42): the last value; minus and plus;
/// when; for a weight "Not exact".
struct MeasurementSheet: View {
    let kind: MeasurementKind
    let editing: BodyMeasurementRecord?
    let onSaved: (BodyMeasurementRecord) -> Void

    @Environment(AppServices.self) private var services
    @Environment(SharedSettings.self) private var settings
    @Environment(\.dismiss) private var dismiss
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    /// What was typed or stepped; empty while the last value stands.
    @State private var text = ""
    @State private var originalText: String?
    @State private var date: Date?
    @State private var isApproximate = false
    @State private var note = ""
    @State private var failureMessage: String?
    @State private var reference: BodyMeasurementRecord?
    @State private var isPrepared = false
    @FocusState private var isTyping: Bool

    /// The start of the identifiers: `logWeight` or `logWaist`.
    private var prefix: String {
        kind == .weight ? "logWeight" : "logWaist"
    }

    private var unit: WeightUnit { settings.weightUnit }

    /// The last measurement as the field shows it.
    private var referenceText: String? {
        reference.map { MeasurementInput.inputText(forStored: $0.value, kind: kind, unit: unit) }
    }

    /// What Save would store, as text.
    private var entered: String {
        text.isEmpty ? referenceText ?? "" : text
    }

    private var canSave: Bool {
        MeasurementInput.storedValue(fromInput: entered, kind: kind, unit: unit) != nil
    }

    private var saveTitle: LocalizedStringResource {
        if editing == nil, reference != nil, let value = MeasurementInput.namedValue(entered, kind: kind, unit: unit) {
            return LocalizedStringResource("Save \(value)", comment: "Weigh-in and waist sheet: the button names what it stores")
        }
        return LocalizedStringResource("Save", comment: "Button: store what was entered and close the sheet")
    }

    var body: some View {
        ScrollView {
            VStack(spacing: Theme.Spacing.s) {
                SheetHeader(kind == .weight
                    ? LocalizedStringResource("Your weight", comment: "Title of the weigh-in sheet")
                    : LocalizedStringResource("Your waist", comment: "Title of the waist sheet")) { dismiss() }
                value
                if let line = lastLine {
                    Text(verbatim: line)
                        .typeStyle(.second)
                        .foregroundStyle(Theme.sub)
                        .multilineTextAlignment(.center)
                        .accessibilityIdentifier("\(prefix).last")
                }
                StepperCapsule { steps in step(steps) }
                    .frame(maxWidth: 240)
                    .padding(.bottom, Theme.Spacing.xs)
                RowLine()
                DateRow("When", identifier: "\(prefix).date") {
                    DatePicker(
                        selection: Binding(get: { date ?? services.now() }, set: { date = $0 }),
                        in: ...max(services.now(), date ?? services.now()),
                        displayedComponents: [.date, .hourAndMinute]
                    ) {
                        Text("When", comment: "Body: the date and time of a measurement")
                    }
                }
                if kind == .weight {
                    RowLine()
                    Toggle(isOn: $isApproximate) {
                        Text("Not exact (clothes, other scale)", comment: "Body: a weigh-in that is less exact")
                            .typeStyle(.body)
                    }
                    .tint(WorkoutColors.plain.plate)
                    .frame(minHeight: 52)
                    .toggleStyle(.nextSet)
                    .accessibilityIdentifier("\(prefix).approximate")
                }
                if editing?.note.isEmpty == false {
                    RowLine()
                    TextField(text: $note, axis: .vertical) {
                        Text("Note", comment: "Body measurement: label of the note field")
                    }
                    .typedTextFollowsLayout()
                    .frame(minHeight: 52)
                    .accessibilityIdentifier("\(prefix).note")
                }
                if let failureMessage {
                    Text(verbatim: failureMessage)
                        .typeStyle(.second)
                        .foregroundStyle(Theme.destructive)
                        .accessibilityIdentifier("\(prefix).error")
                }
                if editing != nil {
                    TextButton("Delete", systemImage: "trash", kind: .destructive) { delete() }
                        .accessibilityIdentifier("\(prefix).delete")
                }
            }
            .foregroundStyle(Theme.ink)
            .padding(.horizontal, Theme.Spacing.margin)
            .padding(.bottom, Theme.Spacing.l)
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("\(prefix).sheet")
        }
        .scrollDismissesKeyboard(.interactively)
        .safeAreaInset(edge: .bottom) {
            MainButton(saveTitle) { save() }
                .disabled(!canSave)
                .padding(.horizontal, Theme.Spacing.margin)
                .padding(.vertical, Theme.Spacing.s)
                .background(Theme.page)
                .accessibilityIdentifier("\(prefix).save")
        }
        .screenBackground()
        .workoutColors(.plain)
        .presentationDetents(dynamicTypeSize.isAccessibilitySize ? [.large] : [.height(620), .large])
        .presentationDragIndicator(.visible)
        .onAppear { prepare() }
        .onChange(of: isTyping) { _, typing in
            guard typing else { return }
            // The first digit replaces the number.
            if text == originalText { text = "" }
        }
    }

    private var value: some View {
        VStack(spacing: 0) {
            TextField(
                text: $text,
                prompt: Text(verbatim: referenceText ?? Formatting.blank)
                    .foregroundStyle(referenceText == nil ? Theme.sub : Theme.ink)
            ) {
                Text(verbatim: kind.displayName())
            }
            .keyboardType(.decimalPad)
            .multilineTextAlignment(.center)
            .font(.system(size: 104, design: .rounded))
            .tracking(104 * TypeStyle.digitTracking)
            .minimumScaleFactor(0.5)
            .foregroundStyle(Theme.ink)
            .focused($isTyping)
            .numbersLeftToRight()
            .accessibilityIdentifier("\(prefix).value")
            .accessibilityAdjustableAction { direction in
                step(direction == .increment ? 1 : -1)
            }
            Text(verbatim: MeasurementInput.unitSymbol(for: kind, unit: unit))
                .typeStyle(.body)
                .foregroundStyle(Theme.sub)
        }
    }

    /// "Last time 81.5 kg, on Friday".
    private var lastLine: String? {
        guard editing == nil, let reference else { return nil }
        let value = BodyText.value(of: reference, unit: unit)
        let when = Self.ago(reference.date, now: services.now())
        return String(localized: "Last time \(value), \(when)", bundle: .appLanguage, comment: "Body sheet: the previous measurement and when")
    }

    /// "today", "on Friday", "a week ago", "on Mar 2".
    static func ago(
        _ date: Date, now: Date, calendar: Calendar = .current, language: DisplayLanguage = .app
    ) -> String {
        let bundle = language.bundle
        let days = DayKey(date, calendar: calendar).days(to: DayKey(now, calendar: calendar))
        switch days {
        case 0: return String(localized: "today", bundle: bundle)
        case 1: return String(localized: "yesterday", bundle: bundle)
        case 2...6:
            let weekday = DateText.weekdayName(DayKey(date, calendar: calendar).weekday, language: language)
            return String(localized: "on \(weekday)", bundle: bundle)
        case 7...13: return String(localized: "a week ago", bundle: bundle)
        default:
            let day = DateText.day(date, relativeTo: now, calendar: calendar, language: language)
            return String(localized: "on \(day)", bundle: bundle)
        }
    }

    private func step(_ steps: Int) {
        let delta = Double(steps) * MeasurementInput.step(for: kind)
        if let next = MeasurementInput.stepped(text, by: delta, startingFrom: referenceText) {
            text = next
        }
    }

    // MARK: Actions

    private func prepare() {
        guard !isPrepared else { return }
        isPrepared = true
        if let editing {
            reference = editing
            let stored = MeasurementInput.inputText(forStored: editing.value, kind: kind, unit: unit)
            originalText = stored
            text = stored
            date = editing.date
            isApproximate = editing.isApproximate
            note = editing.note
        } else {
            reference = try? services.body.measurements(kind: kind).last
            isTyping = reference == nil
        }
    }

    private func save() {
        do {
            let stored = try MeasurementInput.save(
                entered, kind: kind, unit: unit, date: date, isApproximate: isApproximate, note: note,
                replacing: editing, originalText: originalText, now: services.now(), in: services.body
            )
            Haptics.play(.setDone, settings: settings)
            onSaved(stored)
            dismiss()
        } catch {
            failureMessage = MeasurementInput.message(for: error, kind: kind)
        }
    }

    private func delete() {
        guard let editing else { return }
        do {
            try services.body.delete(editing.id, now: services.now(), undo: services.undo)
            Haptics.play(.destructiveConfirm, settings: settings)
            dismiss()
        } catch {
            failureMessage = MeasurementInput.deleteMessage(for: error)
        }
    }
}

#Preview("Weigh in") {
    LogWeightSheet()
        .shellPreviewEnvironment()
}
