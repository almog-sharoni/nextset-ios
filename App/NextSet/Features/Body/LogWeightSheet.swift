import LiftCore
import LiftData
import SwiftUI

/// A sheet to log one body weight (docs/DESIGN.md 4.5): the weight in the user's unit and when it was
/// measured. Used by the Body tab, by Today's reminder and by the "log weight" shortcut.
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
/// Identifiers for UI tests: `logWeight.sheet` (the form), `logWeight.value` (the text field),
/// `logWeight.date`, `logWeight.save`, `logWeight.cancel`, `logWeight.error`.
///
/// **Seam.** A small working sheet. The Body feature replaces the inside (last value as a starting
/// point, "approximate", note, waist) and keeps the type name, `init(onSaved:)` and the identifier
/// `logWeight.sheet`.
struct LogWeightSheet: View {
    private let onSaved: (BodyMeasurementRecord) -> Void

    @Environment(AppServices.self) private var services
    @Environment(SharedSettings.self) private var settings
    @Environment(\.dismiss) private var dismiss
    @State private var text = ""
    @State private var date: Date?
    @State private var failure: (any Error)?
    @FocusState private var valueIsFocused: Bool

    /// Creates the sheet.
    /// - Parameter onSaved: Called with the stored measurement after **Save**, before the sheet closes.
    init(onSaved: @escaping (BodyMeasurementRecord) -> Void = { _ in }) {
        self.onSaved = onSaved
    }

    /// The weight typed so far in kg; `nil` while it is not a positive number.
    private var kilograms: Double? {
        Self.kilograms(fromInput: text, unit: settings.weightUnit)
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    LabeledContent {
                        HStack(spacing: Theme.Spacing.xs) {
                            TextField(text: $text, prompt: Text(verbatim: Formatting.blank)) {
                                Text(verbatim: MeasurementKind.weight.displayName())
                            }
                            .keyboardType(.decimalPad)
                            .multilineTextAlignment(.trailing)
                            .font(.numberL)
                            .focused($valueIsFocused)
                            // As wide as the number: number and unit then sit together at the far
                            // edge of the row in both writing directions.
                            .frame(minWidth: Theme.Size.minHitTarget * 2)
                            .fixedSize(horizontal: true, vertical: false)
                            .accessibilityIdentifier("logWeight.value")
                            Text(verbatim: settings.weightUnit.symbol)
                                .foregroundStyle(.secondary)
                                .accessibilityLabel(Text(settings.weightUnit.localizedName))
                        }
                        .numbersLeftToRight()
                    } label: {
                        Text(verbatim: MeasurementKind.weight.displayName())
                    }
                    .frame(minHeight: Theme.Size.minHitTarget)

                    DatePicker(
                        selection: Binding(
                            get: { date ?? services.now() },
                            set: { date = $0 }
                        ),
                        in: ...services.now(),
                        displayedComponents: [.date, .hourAndMinute]
                    ) {
                        Text("Measured", comment: "Log weight: label of the date and time the weight was measured")
                    }
                    .accessibilityIdentifier("logWeight.date")
                }

                if let failure {
                    Section {
                        ReasonLine(.warning, verbatim: Self.message(for: failure))
                            .accessibilityIdentifier("logWeight.error")
                    }
                }
            }
            .accessibilityIdentifier("logWeight.sheet")
            .navigationTitle(Text("Log weight", comment: "Title of the sheet that logs a body weight"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button {
                        dismiss()
                    } label: {
                        Text("Cancel", comment: "Button: close a sheet without changing anything")
                    }
                    .accessibilityIdentifier("logWeight.cancel")
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button {
                        save()
                    } label: {
                        Text("Save", comment: "Button: store what was entered and close the sheet")
                    }
                    .disabled(kilograms == nil)
                    .accessibilityIdentifier("logWeight.save")
                }
            }
            .onAppear {
                valueIsFocused = true
            }
        }
    }

    // MARK: Logic

    /// The weight in kg for what was typed in `unit`; `nil` unless it is a positive number.
    static func kilograms(fromInput text: String, unit: WeightUnit) -> Double? {
        guard let value = NumberInput.kilograms(text, unit: unit), value > 0 else { return nil }
        return value
    }

    /// Stores a weight typed in `unit`.
    /// - Parameters:
    ///   - text: The number as typed.
    ///   - unit: The unit the user works in.
    ///   - date: When it was measured; `nil` for `now`.
    ///   - now: The current time.
    ///   - store: The body store.
    /// - Returns: The stored measurement.
    /// - Throws: ``StoreError/invalidValue(field:)`` when the text is not a positive number.
    @discardableResult
    static func log(
        _ text: String,
        unit: WeightUnit,
        date: Date?,
        now: Date,
        in store: BodyStore
    ) throws(StoreError) -> BodyMeasurementRecord {
        guard let value = kilograms(fromInput: text, unit: unit) else {
            throw StoreError.invalidValue(field: "weight")
        }
        return try store.logWeight(value, date: date, now: now)
    }

    /// The sentence shown when saving failed.
    static func message(for error: any Error, language: DisplayLanguage = .app) -> String {
        if case .invalidValue? = error as? StoreError {
            return String(localized: "Enter a weight above zero.", bundle: language.bundle)
        }
        let details = LTR.isolate(String(describing: error))
        return String(localized: "The weight was not saved. \(details)", bundle: language.bundle)
    }

    private func save() {
        do {
            let measurement = try Self.log(
                text,
                unit: settings.weightUnit,
                date: date,
                now: services.now(),
                in: services.body
            )
            failure = nil
            onSaved(measurement)
            dismiss()
        } catch {
            failure = error
        }
    }
}

#Preview("Log weight") {
    LogWeightSheet()
        .shellPreviewEnvironment()
}
