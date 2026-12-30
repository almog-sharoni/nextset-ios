import LiftCore
import LiftData
import SwiftUI

/// Cardio entries as text.
enum WorkoutCardioText {
    /// "20 min · 6 km/h · 3%": what was recorded, in that order. A value that was not recorded is left
    /// out; an entry with nothing recorded gives `"–"`. Speed is always in km/h (the weight unit does
    /// not change it).
    static func details(of entry: CardioRecord, language: DisplayLanguage = .app) -> String {
        var parts: [String] = []
        if let minutes = entry.minutes {
            parts.append(DurationText.minutes(minutes, language: language))
        }
        if let speed = entry.speedKmh {
            parts.append(LTR.isolate("\(Formatting.number(speed, maxDecimals: 1)) km/h"))
        }
        if let incline = entry.inclinePercent {
            parts.append(LTR.isolate("\(Formatting.number(incline, maxDecimals: 1))%"))
        }
        return parts.isEmpty ? Formatting.blank : parts.joined(separator: " \u{00B7} ")
    }
}

/// The cardio entries of the workout as a section of the list. A tap edits an entry; swipe, long press
/// or the VoiceOver action deletes it, and the Undo toast brings it back.
///
/// Identifiers: `workout.cardio.<index>`.
struct WorkoutCardioSection: View {
    let model: WorkoutScreenModel
    let cardio: [CardioRecord]

    var body: some View {
        Section {
            ForEach(Array(cardio.enumerated()), id: \.element.id) { index, entry in
                Button {
                    model.sheet = .cardio(cardioID: entry.id)
                } label: {
                    HStack(spacing: Theme.Spacing.s) {
                        Image(systemName: "figure.run")
                            .foregroundStyle(.secondary)
                            .accessibilityHidden(true)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(verbatim: CardioType.displayName(ofStoredType: entry.type))
                                .font(.body)
                            Text(verbatim: WorkoutCardioText.details(of: entry))
                                .font(.subheadline.monospacedDigit())
                                .foregroundStyle(.secondary)
                        }
                        Spacer(minLength: 0)
                    }
                    .frame(maxWidth: .infinity, minHeight: Theme.Size.minHitTarget, alignment: .leading)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .swipeActions(edge: .trailing, allowsFullSwipe: true) {
                    Button(role: .destructive) {
                        model.removeCardio(entry.id)
                    } label: {
                        Label {
                            Text("Delete", comment: "Button: delete an item")
                        } icon: {
                            Image(systemName: "trash")
                        }
                    }
                    .accessibilityIdentifier("workout.cardio.delete")
                }
                .contextMenu {
                    Button(role: .destructive) {
                        model.removeCardio(entry.id)
                    } label: {
                        Label {
                            Text("Delete", comment: "Button: delete an item")
                        } icon: {
                            Image(systemName: "trash")
                        }
                    }
                }
                .accessibilityElement(children: .combine)
                .accessibilityAddTraits(.isButton)
                .accessibilityAction(named: Text("Delete", comment: "Button: delete an item")) {
                    model.removeCardio(entry.id)
                }
                .accessibilityIdentifier("workout.cardio.\(index)")
            }
        } header: {
            Text("Cardio", comment: "Workout: header of the cardio entries of the workout")
        }
    }
}

/// The sheet that adds a cardio entry to the workout or changes one: type, minutes, speed and incline.
/// Nothing but the type is required; a field left empty is stored as "not recorded", never as 0.
///
/// The entry is written when **Save** is tapped; **Cancel** leaves the workout as it was.
///
/// Identifiers: `cardio.type`, `cardio.minutes`, `cardio.speed`, `cardio.incline`, `cardio.save`,
/// `cardio.cancel`.
struct WorkoutCardioSheet: View {
    let model: WorkoutScreenModel
    /// The entry to change; `nil` adds a new one.
    let cardioID: UUID?

    @Environment(\.dismiss) private var dismiss
    @Environment(\.layoutDirection) private var layoutDirection

    @State private var type = CardioType.treadmill.rawValue
    @State private var minutes = ""
    @State private var speed = ""
    @State private var incline = ""
    @State private var hasLoaded = false

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Picker(selection: $type) {
                        ForEach(typeOptions, id: \.self) { option in
                            Text(verbatim: CardioType.displayName(ofStoredType: option)).tag(option)
                        }
                    } label: {
                        Text("Type", comment: "Cardio: caption of the kind of cardio (walk, treadmill, bike)")
                    }
                    .accessibilityIdentifier("cardio.type")
                }
                Section {
                    field(
                        Text("Minutes", comment: "Cardio: caption of the duration in minutes"),
                        text: $minutes,
                        unit: nil,
                        identifier: "cardio.minutes"
                    )
                    field(
                        Text("Speed", comment: "Cardio: caption of the speed"),
                        text: $speed,
                        unit: "km/h",
                        identifier: "cardio.speed"
                    )
                    field(
                        Text("Incline", comment: "Cardio: caption of the incline of a treadmill"),
                        text: $incline,
                        unit: "%",
                        identifier: "cardio.incline"
                    )
                } footer: {
                    Text("Leave a field empty when you did not track it.", comment: "Cardio: footer under minutes, speed and incline")
                }
            }
            .navigationTitle(
                cardioID == nil
                    ? Text("Add cardio", comment: "Workout: add a cardio entry (walk, treadmill) to the workout")
                    : Text("Edit cardio", comment: "Workout: title of the sheet that changes a cardio entry")
            )
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button {
                        dismiss()
                    } label: {
                        Text("Cancel", comment: "Button: close a sheet without changing anything")
                    }
                    .accessibilityIdentifier("cardio.cancel")
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button {
                        if model.saveCardio(values, cardioID: cardioID) {
                            dismiss()
                        }
                    } label: {
                        Text("Save", comment: "Button: save what was entered")
                    }
                    .accessibilityIdentifier("cardio.save")
                }
            }
        }
        .presentationDetents([.medium, .large])
        .presentationBackground(Theme.background)
        .onAppear(perform: loadOnce)
        .onChange(of: minutes) { _, text in clean(text, into: $minutes) }
        .onChange(of: speed) { _, text in clean(text, into: $speed) }
        .onChange(of: incline) { _, text in clean(text, into: $incline) }
    }

    /// The known types, and the stored type of the entry when it is a name of its own.
    private var typeOptions: [String] {
        var options = CardioType.allCases.map(\.rawValue)
        if !options.contains(type) {
            options.insert(type, at: 0)
        }
        return options
    }

    private var values: WorkoutScreenModel.CardioValues {
        WorkoutScreenModel.CardioValues(
            type: type,
            minutes: NumberInput.decimal(minutes),
            speedKmh: NumberInput.decimal(speed),
            inclinePercent: NumberInput.decimal(incline)
        )
    }

    private func field(_ title: Text, text: Binding<String>, unit: String?, identifier: String) -> some View {
        HStack(spacing: Theme.Spacing.xs) {
            title
            Spacer(minLength: Theme.Spacing.xs)
            TextField(text: text, prompt: Text(verbatim: Formatting.blank)) {
                title
            }
            .keyboardType(.decimalPad)
            // The field is laid out left to right for its number, so the side next to the unit is named
            // by the direction of the screen: right in English, left in Hebrew.
            .multilineTextAlignment(layoutDirection == .rightToLeft ? .leading : .trailing)
            .font(.body.monospacedDigit())
            .frame(maxWidth: 120)
            .environment(\.layoutDirection, .leftToRight)
            .accessibilityIdentifier(identifier)
            if let unit {
                // A unit symbol is the same in every language.
                Text(verbatim: unit)
                    .foregroundStyle(.secondary)
            }
        }
        .frame(minHeight: Theme.Size.minHitTarget)
    }

    /// Fills the fields from the stored entry, once.
    private func loadOnce() {
        guard !hasLoaded else { return }
        hasLoaded = true
        guard let cardioID, let entry = model.cardio(cardioID) else { return }
        type = entry.type
        minutes = entry.minutes.map { Formatting.number($0, maxDecimals: 1) } ?? ""
        speed = entry.speedKmh.map { Formatting.number($0, maxDecimals: 1) } ?? ""
        incline = entry.inclinePercent.map { Formatting.number($0, maxDecimals: 1) } ?? ""
    }

    private func clean(_ text: String, into binding: Binding<String>) {
        let cleaned = WorkoutLogic.sanitizedDecimal(text, maxIntegerDigits: 4, maxFractionDigits: 1)
        if cleaned != text {
            binding.wrappedValue = cleaned
        }
    }
}
