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
/// The field starts empty: the last weigh-in is shown as the placeholder and is where − and + start
/// from, but it is never saved unless the user enters it (D-414).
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
        kind == .weight ? unit.symbol : BodyText.centimetreSymbol
    }

    /// The value to store for what was typed: kg for a weight typed in `unit`, cm for a waist. `nil`
    /// unless the text is a positive number.
    static func storedValue(fromInput text: String, kind: MeasurementKind, unit: WeightUnit) -> Double? {
        let value = kind == .weight ? NumberInput.kilograms(text, unit: unit) : NumberInput.decimal(text)
        guard let value, value.isFinite, value > 0 else { return nil }
        return value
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

/// The form behind ``LogWeightSheet`` and ``LogWaistSheet``.
struct MeasurementSheet: View {
    private enum Field: Hashable {
        case value
        case note
    }

    let kind: MeasurementKind
    let editing: BodyMeasurementRecord?
    let onSaved: (BodyMeasurementRecord) -> Void

    @Environment(AppServices.self) private var services
    @Environment(SharedSettings.self) private var settings
    @Environment(\.dismiss) private var dismiss
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @State private var text = ""
    @State private var originalText: String?
    @State private var date: Date?
    @State private var isApproximate = false
    @State private var note = ""
    @State private var failureMessage: String?
    @State private var reference: BodyMeasurementRecord?
    @State private var isPrepared = false
    @FocusState private var focus: Field?

    /// The start of the identifiers: `logWeight` or `logWaist`.
    private var prefix: String {
        kind == .weight ? "logWeight" : "logWaist"
    }

    private var unit: WeightUnit { settings.weightUnit }

    /// The value typed so far as it would be stored; `nil` while it is not a positive number.
    private var storedValue: Double? {
        MeasurementInput.storedValue(fromInput: text, kind: kind, unit: unit)
    }

    /// The last measurement as the field would show it: the placeholder and the start of − and +.
    private var referenceText: String? {
        reference.map { MeasurementInput.inputText(forStored: $0.value, kind: kind, unit: unit) }
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    valueRow
                        .frame(minHeight: Theme.Size.minHitTarget)

                    DatePicker(
                        selection: Binding(
                            get: { date ?? services.now() },
                            set: { date = $0 }
                        ),
                        in: ...max(services.now(), date ?? services.now()),
                        displayedComponents: [.date, .hourAndMinute]
                    ) {
                        Text("Measured", comment: "Log weight: label of the date and time the weight was measured")
                    }
                    .accessibilityIdentifier("\(prefix).date")
                } footer: {
                    if editing == nil, let reference {
                        let last = [
                            BodyText.value(of: reference, unit: unit),
                            DateText.relativeDay(reference.date, now: services.now()),
                        ].joined(separator: " · ")
                        Text("Last time: \(last)", comment: "Log weight: the previous measurement, value and day")
                            .accessibilityIdentifier("\(prefix).last")
                    }
                }

                Section {
                    Toggle(isOn: $isApproximate) {
                        Text("Approximate", comment: "Body measurement: the value is not exact")
                    }
                    .accessibilityIdentifier("\(prefix).approximate")
                } footer: {
                    if kind == .weight {
                        Text(
                            "For a weigh-in that is less exact: another scale, a different time of day or with clothes on. It still counts in the averages and is marked in the chart and in the list.",
                            comment: "Log weight: explains the Approximate switch"
                        )
                    } else {
                        Text(
                            "For a measurement that is less exact. It is marked in the list.",
                            comment: "Log waist: explains the Approximate switch"
                        )
                    }
                }

                Section {
                    TextField(
                        text: $note,
                        prompt: Text("Optional", comment: "Placeholder of a field that may stay empty"),
                        axis: .vertical
                    ) {
                        Text("Note", comment: "Body measurement: label of the note field")
                    }
                    .lineLimit(1...4)
                    .typedTextFollowsLayout()
                    .focused($focus, equals: .note)
                    .accessibilityIdentifier("\(prefix).note")
                } header: {
                    Text("Note", comment: "Body measurement: label of the note field")
                }

                if let failureMessage {
                    Section {
                        ReasonLine(.warning, verbatim: failureMessage)
                            .accessibilityIdentifier("\(prefix).error")
                    }
                }

                if editing != nil {
                    Section {
                        Button(role: .destructive) {
                            delete()
                        } label: {
                            Label {
                                Text("Delete", comment: "Button: delete the item")
                            } icon: {
                                Image(systemName: "trash")
                            }
                            .frame(maxWidth: .infinity, minHeight: Theme.Size.minHitTarget)
                        }
                        .accessibilityIdentifier("\(prefix).delete")
                    }
                }
            }
            .accessibilityIdentifier("\(prefix).sheet")
            .navigationTitle(title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button {
                        dismiss()
                    } label: {
                        Text("Cancel", comment: "Button: close a sheet without changing anything")
                    }
                    .accessibilityIdentifier("\(prefix).cancel")
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button {
                        save()
                    } label: {
                        Text("Save", comment: "Button: store what was entered and close the sheet")
                    }
                    .disabled(storedValue == nil)
                    .accessibilityIdentifier("\(prefix).save")
                }
                ToolbarItemGroup(placement: .keyboard) {
                    Spacer()
                    Button {
                        focus = nil
                    } label: {
                        Text("Done", comment: "Button: close a sheet or dismiss a message")
                    }
                    .accessibilityIdentifier("\(prefix).keyboardDone")
                }
            }
            .onAppear {
                prepare()
            }
        }
    }

    private var title: Text {
        switch (kind == .weight, editing != nil) {
        case (true, false): Text("Log weight", comment: "Title of the sheet that logs a body weight")
        case (true, true): Text("Edit weight", comment: "Title of the sheet that changes a stored body weight")
        case (false, false): Text("Log waist", comment: "Title of the sheet that logs a waist measurement")
        case (false, true): Text("Edit waist", comment: "Title of the sheet that changes a stored waist measurement")
        }
    }

    // MARK: Value

    /// − · number and unit · +. Numbers read left to right in every language, so − stays on the left.
    /// At the accessibility text sizes the buttons move below the number.
    @ViewBuilder private var valueRow: some View {
        if dynamicTypeSize.isAccessibilitySize {
            VStack(spacing: Theme.Spacing.s) {
                valueField
                HStack {
                    stepButton(-1)
                    Spacer()
                    stepButton(1)
                }
            }
            .frame(maxWidth: .infinity)
            .numbersLeftToRight()
        } else {
            HStack(spacing: Theme.Spacing.s) {
                stepButton(-1)
                Spacer(minLength: 0)
                valueField
                Spacer(minLength: 0)
                stepButton(1)
            }
            .numbersLeftToRight()
        }
    }

    private var valueField: some View {
        HStack(alignment: .firstTextBaseline, spacing: Theme.Spacing.xs) {
            TextField(text: $text, prompt: Text(verbatim: referenceText ?? Formatting.blank)) {
                Text(verbatim: kind.displayName())
            }
            .keyboardType(.decimalPad)
            .multilineTextAlignment(.trailing)
            .font(.numberL)
            .focused($focus, equals: .value)
            // As wide as the number: number and unit then sit together in the middle of the row.
            .frame(minWidth: Theme.Size.minHitTarget)
            .fixedSize(horizontal: true, vertical: false)
            .accessibilityIdentifier("\(prefix).value")
            Text(verbatim: MeasurementInput.unitSymbol(for: kind, unit: unit))
                .foregroundStyle(.secondary)
                .accessibilityLabel(unitName)
        }
    }

    private var unitName: Text {
        kind == .weight
            ? Text(unit.localizedName)
            : Text("Centimeters (cm)", comment: "Length unit of a waist measurement")
    }

    private func stepButton(_ direction: Double) -> some View {
        let delta = direction * MeasurementInput.step(for: kind)
        let next = MeasurementInput.stepped(text, by: delta, startingFrom: referenceText)
        let amount = LTR.isolate(
            "\(Formatting.number(MeasurementInput.step(for: kind), maxDecimals: 1)) \(MeasurementInput.unitSymbol(for: kind, unit: unit))"
        )
        return Button {
            if let next {
                text = next
            }
        } label: {
            Image(systemName: direction < 0 ? "minus" : "plus")
                .font(.title3.weight(.semibold))
                .roundButtonSymbol()
                .frame(width: Theme.Size.minHitTarget, height: Theme.Size.minHitTarget)
                .background(Theme.fill, in: Circle())
                .contentShape(Circle())
        }
        .buttonStyle(.borderless)
        .buttonRepeatBehavior(.enabled)
        .foregroundStyle(Theme.ink)
        .disabled(next == nil)
        .accessibilityLabel(
            direction < 0
                ? Text("Decrease by \(amount)", comment: "Log weight: the minus button; the placeholder is the step, for example 0.1 kg")
                : Text("Increase by \(amount)", comment: "Log weight: the plus button; the placeholder is the step, for example 0.1 kg")
        )
        .accessibilityIdentifier("\(prefix).\(direction < 0 ? "minus" : "plus")")
    }

    // MARK: Actions

    /// Fills the form once: the stored values when editing, otherwise the last measurement as the
    /// starting point, with the keyboard up.
    private func prepare() {
        guard !isPrepared else { return }
        isPrepared = true
        if let editing {
            let shown = MeasurementInput.inputText(forStored: editing.value, kind: kind, unit: unit)
            text = shown
            originalText = shown
            date = editing.date
            isApproximate = editing.isApproximate
            note = editing.note
        } else {
            do {
                reference = try services.body.measurements(kind: kind).last
            } catch {
                // The sheet still works without the last value; the reason is shown, not hidden.
                failureMessage = LTR.isolate(String(describing: error))
            }
            focus = .value
        }
    }

    private func save() {
        do {
            let measurement = try MeasurementInput.save(
                text,
                kind: kind,
                unit: unit,
                date: date,
                isApproximate: isApproximate,
                note: note,
                replacing: editing,
                originalText: originalText,
                now: services.now(),
                in: services.body
            )
            failureMessage = nil
            onSaved(measurement)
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

#Preview("Log weight") {
    LogWeightSheet()
        .shellPreviewEnvironment()
}

#Preview("Log waist") {
    LogWaistSheet()
        .shellPreviewEnvironment()
}
