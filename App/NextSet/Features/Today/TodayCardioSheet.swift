import LiftCore
import LiftData
import SwiftUI

/// A sheet to log cardio that is not part of a workout (docs/DESIGN.md 4.1 "Log cardio"): the type,
/// minutes, speed, incline and when it was done.
///
/// Only the type is needed. A field that is left empty is stored as unknown and shown as "–", never
/// as 0. The speed is in km/h and the incline in percent, as they are stored; the weight unit of the
/// settings does not apply to them.
///
/// **Save** stores the entry at once (`WorkoutStore.addCardio(toWorkout: nil, …)`) and closes the
/// sheet; `services.changes.cardio` moves, so Today and History read again by themselves. **Cancel**
/// stores nothing. An error is shown in the sheet, which stays open.
///
/// Identifiers: `todayCardio.sheet` (the form), `todayCardio.type`, `todayCardio.minutes`,
/// `todayCardio.speed`, `todayCardio.incline`, `todayCardio.date`, `todayCardio.save`,
/// `todayCardio.cancel`, `todayCardio.error`.
struct TodayCardioSheet: View {
    /// A number field of the sheet.
    enum Field: Hashable, Sendable {
        case minutes
        case speed
        case incline
    }

    /// What a number field holds.
    enum Input: Equatable, Sendable {
        /// Nothing typed: the value is unknown.
        case empty
        /// A number that can be stored.
        case value(Double)
        /// Text that is not a number that can be stored.
        case invalid
    }

    @Environment(AppServices.self) private var services
    @Environment(\.dismiss) private var dismiss

    /// An entry of today to change; `nil` logs a new one.
    let editing: CardioRecord?

    init(editing: CardioRecord? = nil) {
        self.editing = editing
    }

    @State private var type: CardioType = .walk
    @State private var minutes = ""
    @State private var speed = ""
    @State private var incline = ""
    @State private var date: Date?
    @State private var failure: (any Error)?
    @FocusState private var focus: Field?

    private var canSave: Bool {
        Self.isValid(minutes: minutes, speed: speed, incline: incline)
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Picker(selection: $type) {
                        ForEach(CardioType.allCases, id: \.self) { type in
                            Text(verbatim: type.displayName())
                                .tag(type)
                        }
                    } label: {
                        Text("Type", comment: "Log cardio: label of the picker for the kind of cardio")
                    }
                    .frame(minHeight: Theme.Size.minHitTarget)
                    .accessibilityIdentifier("todayCardio.type")
                }

                Section {
                    numberRow(
                        title: String(localized: "Minutes"),
                        unit: nil,
                        text: $minutes,
                        field: .minutes
                    )
                    numberRow(
                        title: String(localized: "Speed"),
                        unit: "km/h",
                        text: $speed,
                        field: .speed
                    )
                    numberRow(
                        title: String(localized: "Incline"),
                        unit: "%",
                        text: $incline,
                        field: .incline
                    )
                } footer: {
                    Text(
                        "Leave a field empty when you do not know the value.",
                        comment: "Log cardio: footer under the number fields"
                    )
                }

                Section {
                    DatePicker(
                        selection: Binding(
                            get: { date ?? services.now() },
                            set: { date = $0 }
                        ),
                        in: ...services.now(),
                        displayedComponents: [.date, .hourAndMinute]
                    ) {
                        Text("Date", comment: "Log cardio: label of the date and time the cardio was done")
                    }
                    .accessibilityIdentifier("todayCardio.date")
                }

                if editing != nil {
                    Section {
                        Button(role: .destructive) {
                            delete()
                        } label: {
                            Label {
                                Text("Delete", comment: "Button: delete this entry")
                            } icon: {
                                Image(systemName: "trash")
                            }
                            .foregroundStyle(Theme.destructive)
                            .frame(maxWidth: .infinity, minHeight: Theme.Size.minHitTarget)
                        }
                        .accessibilityIdentifier("todayCardio.delete")
                    }
                }

                if let failure {
                    Section {
                        ReasonLine(.warning, verbatim: Self.message(for: failure))
                            .accessibilityIdentifier("todayCardio.error")
                    }
                }
            }
            .accessibilityIdentifier("todayCardio.sheet")
            .navigationTitle(Text("Walk or run"))
            .scrollContentBackground(.hidden)
            .screenBackground()
            .onAppear { prefill() }
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button {
                        dismiss()
                    } label: {
                        Text("Cancel", comment: "Button: close a sheet without changing anything")
                    }
                    .accessibilityIdentifier("todayCardio.cancel")
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button {
                        save()
                    } label: {
                        Text("Save", comment: "Button: store what was entered and close the sheet")
                    }
                    .disabled(!canSave)
                    .accessibilityIdentifier("todayCardio.save")
                }
            }
        }
    }

    private func prefill() {
        guard let editing, date == nil else { return }
        type = CardioType(rawValue: editing.type) ?? .other
        minutes = editing.minutes.map { Formatting.number($0, maxDecimals: 1) } ?? ""
        speed = editing.speedKmh.map { Formatting.number($0, maxDecimals: 1) } ?? ""
        incline = editing.inclinePercent.map { Formatting.number($0, maxDecimals: 1) } ?? ""
        date = editing.date
    }

    private func delete() {
        guard let editing else { return }
        do {
            try services.workouts.removeCardio(editing.id, now: services.now(), undo: services.undo)
            dismiss()
        } catch {
            failure = error
        }
    }

    /// Writes the changed values into the entry. A typed kind that is not in the list stays as it is.
    private func update(_ entry: CardioRecord) throws(StoreError) {
        let minutesValue = try Self.number(minutes, field: "minutes")
        let speedValue = try Self.number(speed, field: "speedKmh")
        let inclineValue = try Self.number(incline, field: "inclinePercent")
        let kind = type == .other && CardioType(rawValue: entry.type) == nil ? entry.type : type.rawValue
        try services.workouts.updateCardio(entry.id, now: services.now()) { changed in
            changed.type = kind
            changed.minutes = minutesValue
            changed.speedKmh = speedValue
            changed.inclinePercent = inclineValue
            if let date { changed.date = date }
        }
    }

    /// A row with a title, a number field and, when it has one, the unit.
    private func numberRow(title: String, unit: String?, text: Binding<String>, field: Field) -> some View {
        let isInvalid = Self.input(text.wrappedValue) == .invalid
        return LabeledContent {
            HStack(spacing: Theme.Spacing.xs) {
                TextField(text: text, prompt: Text(verbatim: Formatting.blank)) {
                    Text(verbatim: title)
                }
                .keyboardType(.decimalPad)
                .multilineTextAlignment(.trailing)
                .font(.numberBody)
                .focused($focus, equals: field)
                .frame(minWidth: Theme.Size.minHitTarget)
                .fixedSize(horizontal: true, vertical: false)
                .accessibilityIdentifier(Self.identifier(of: field))
                if let unit {
                    Text(verbatim: unit)
                        .foregroundStyle(.secondary)
                        .accessibilityHidden(true)
                }
                if isInvalid {
                    Image(systemName: Theme.Symbol.warning)
                        .foregroundStyle(Theme.warning)
                        .accessibilityLabel(Text("Not a number", comment: "Log cardio, VoiceOver: the field holds text that is not a number"))
                }
            }
            .numbersLeftToRight()
        } label: {
            Text(verbatim: title)
        }
        .frame(minHeight: Theme.Size.minHitTarget)
        .contentShape(.rect)
        .onTapGesture {
            focus = field
        }
    }

    // MARK: Logic

    /// The accessibility identifier of a number field.
    static func identifier(of field: Field) -> String {
        switch field {
        case .minutes: "todayCardio.minutes"
        case .speed: "todayCardio.speed"
        case .incline: "todayCardio.incline"
        }
    }

    /// Reads a number field: empty is unknown; a number that is finite and not negative is a value;
    /// everything else cannot be stored.
    static func input(_ text: String) -> Input {
        if text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            return .empty
        }
        guard let value = NumberInput.decimal(text), value >= 0 else {
            return .invalid
        }
        return .value(value)
    }

    /// `true` when every field is empty or a number that can be stored.
    static func isValid(minutes: String, speed: String, incline: String) -> Bool {
        ![minutes, speed, incline].contains { input($0) == .invalid }
    }

    /// The number of a field; `nil` when the field is empty.
    /// - Throws: ``StoreError/invalidValue(field:)`` when the text is not a number that can be stored.
    static func number(_ text: String, field: String) throws(StoreError) -> Double? {
        switch input(text) {
        case .empty: return nil
        case .value(let value): return value
        case .invalid: throw StoreError.invalidValue(field: field)
        }
    }

    /// Stores a cardio entry that is not part of a workout.
    /// - Parameters:
    ///   - type: The kind of cardio.
    ///   - minutes: The duration as typed; empty for unknown.
    ///   - speed: The speed in km/h as typed; empty for unknown.
    ///   - incline: The incline in percent as typed; empty for unknown.
    ///   - date: When it was done; `nil` for `now`.
    ///   - now: The current time.
    ///   - store: The workout store.
    /// - Returns: The stored entry.
    /// - Throws: ``StoreError/invalidValue(field:)`` when a field holds text that is not a number of
    ///   zero or more.
    @discardableResult
    static func log(
        type: CardioType,
        minutes: String,
        speed: String,
        incline: String,
        date: Date?,
        now: Date,
        in store: WorkoutStore
    ) throws(StoreError) -> CardioRecord {
        let minutesValue = try number(minutes, field: "minutes")
        let speedValue = try number(speed, field: "speedKmh")
        let inclineValue = try number(incline, field: "inclinePercent")
        return try store.addCardio(
            toWorkout: nil,
            type: type.rawValue,
            date: date,
            minutes: minutesValue,
            speedKmh: speedValue,
            inclinePercent: inclineValue,
            now: now
        )
    }

    /// The sentence shown when saving failed.
    static func message(for error: any Error, language: DisplayLanguage = .app) -> String {
        if case .invalidValue? = error as? StoreError {
            return String(localized: "Enter numbers of zero or more, or leave the field empty.", bundle: language.bundle)
        }
        let details = LTR.isolate(String(describing: error))
        return String(localized: "The cardio was not saved. \(details)", bundle: language.bundle)
    }

    private func save() {
        do {
            if let editing {
                try update(editing)
            } else {
                try Self.log(
                type: type,
                minutes: minutes,
                speed: speed,
                incline: incline,
                date: date,
                now: services.now(),
                in: services.workouts
            )
            }
            failure = nil
            dismiss()
        } catch {
            failure = error
        }
    }
}

#Preview("Log cardio") {
    TodayCardioSheet()
        .shellPreviewEnvironment()
}
