import Foundation
import LiftCore

/// Turns a LiftCore `LastResult` (what was done the last time) into text.
///
/// ```swift
/// if let last = try services.workouts.lastResult(ofExercise: id, planDayID: day.id) {
///     Text(verbatim: LastResultPresenter.text(for: last, unit: settings.weightUnit))
/// } else {
///     Text(verbatim: LastResultPresenter.blank)   // "–": never invent a result
/// }
/// ```
enum LastResultPresenter {
    /// What is shown when there is no last result: `"–"`.
    static let blank = Formatting.blank

    /// The working sets in one compact left-to-right line: `"40 kg × 12, 12, 11 · RIR 2"`.
    ///
    /// Sets are grouped by weight in the order they were done (`"40 kg × 12, 12 · 37.5 kg × 10"`). A
    /// value that was not recorded is `"–"`. The RIR shown is the lowest one recorded, the number the
    /// progression rules look at; when no set has an RIR the part is left out.
    /// - Parameter includesUnit: `false` leaves the unit out (`"40 × 12, 12, 11 · RIR 2"`) where space is tight.
    static func text(for result: LastResult, unit: WeightUnit, includesUnit: Bool = true) -> String {
        var line = Formatting.lastResult(result, in: unit, unitSymbol: includesUnit ? unit.symbol : nil)
        if let lowest = lowestRIR(of: result) {
            line += " \u{00B7} RIR \(RIR.display(lowest))"
        }
        return LTR.isolate(line)
    }

    /// The same for an optional result: `"–"` when there is none.
    static func text(for result: LastResult?, unit: WeightUnit, includesUnit: Bool = true) -> String {
        guard let result else { return blank }
        return text(for: result, unit: unit, includesUnit: includesUnit)
    }

    /// The lowest RIR recorded among the sets; `nil` when no set has one.
    static func lowestRIR(of result: LastResult) -> Double? {
        result.sets.compactMap(\.rir).min()
    }

    /// When and where the result comes from: "Yesterday", "14 Nov · another workout",
    /// "3 Nov · lighter week".
    /// - Parameters:
    ///   - now: The current time: `services.now()`.
    ///   - calendar: Decides where a day starts.
    static func caption(
        for result: LastResult,
        now: Date,
        calendar: Calendar = .current,
        language: DisplayLanguage = .app
    ) -> String {
        var parts = [DateText.relativeDay(result.date, now: now, calendar: calendar, language: language)]
        if !result.isSamePlanDay {
            parts.append(String(localized: "another workout", bundle: language.bundle))
        }
        if result.isDeload {
            parts.append(String(localized: "lighter week", bundle: language.bundle))
        }
        return parts.joined(separator: " \u{00B7} ")
    }

    /// What VoiceOver says for the result: "Last time: 40 kilograms, 12, 12 and 11 reps, RIR 2".
    static func spoken(for result: LastResult, unit: WeightUnit, language: DisplayLanguage = .app) -> String {
        var groups: [(weight: Double?, reps: [Int?])] = []
        for set in result.sets {
            if let last = groups.last, sameWeight(last.weight, set.weightKg) {
                groups[groups.count - 1].reps.append(set.reps)
            } else {
                groups.append((set.weightKg, [set.reps]))
            }
        }
        var parts = groups.map { group -> String in
            let weight = WeightDisplay.spoken(group.weight, unit: unit, language: language)
            guard group.reps.contains(where: { $0 != nil }) else {
                return "\(weight), \(RepsText.spoken(nil, language: language))"
            }
            let missing = String(localized: "Not recorded", bundle: language.bundle)
            let reps = group.reps.map { $0.map(String.init) ?? missing }.joined(separator: ", ")
            let repsText = String(localized: "\(reps) reps", bundle: language.bundle)
            return "\(weight), \(repsText)"
        }
        let rir = RIRText.spoken(lowestRIR(of: result), language: language)
        if !rir.isEmpty {
            parts.append(rir)
        }
        let summary = parts.joined(separator: ", ")
        return String(localized: "Last time: \(summary)", bundle: language.bundle)
    }

    private static func sameWeight(_ lhs: Double?, _ rhs: Double?) -> Bool {
        switch (lhs, rhs) {
        case let (lhs?, rhs?): Units.isSameWeight(lhs, rhs)
        case (nil, nil): true
        default: false
        }
    }
}

/// One set as text: the compact summary and the long VoiceOver form.
enum SetPresenter {
    /// Weight, reps and RIR of a set as one left-to-right fragment: `"45 kg × 12 · RIR 2–3"`.
    /// A value that was not recorded is `"–"` (`"45 kg × –"`); a blank RIR is left out; a set with
    /// nothing recorded is `"–"`.
    static func summary(weightKg: Double?, reps: Int?, rir: Double? = nil, unit: WeightUnit) -> String {
        guard weightKg != nil || reps != nil else {
            return rir == nil ? Formatting.blank : RIRText.label(rir)
        }
        var load = WeightFormat.number(kilograms: weightKg, in: unit)
        if weightKg != nil {
            load += " \(unit.symbol)"
        }
        var line = "\(load) \(Formatting.timesSign) \(RepsText.value(reps))"
        if let rir = RIR.normalized(rir) {
            line += " \u{00B7} RIR \(RIR.display(rir))"
        }
        return LTR.isolate(line)
    }

    /// The summary of a stored set.
    static func summary(of set: SetRecord, unit: WeightUnit) -> String {
        summary(weightKg: set.weightKg, reps: set.reps, rir: set.rir, unit: unit)
    }

    /// The long form VoiceOver reads for a set row: "Set 2, 45 kilograms, 12 reps, RIR 2 to 3, not done".
    /// - Parameters:
    ///   - type: The set's type; a warm-up reads "Warm-up set".
    ///   - number: For a working set, its number among the working sets, counting from 1.
    ///   - isDone: `nil` leaves the done state out (history, where every set is done).
    static func spoken(
        type: SetType = .working,
        number: Int?,
        weightKg: Double?,
        reps: Int?,
        rir: Double?,
        isDone: Bool?,
        unit: WeightUnit,
        language: DisplayLanguage = .app
    ) -> String {
        var parts = [
            type.spokenName(number: number, in: language),
            WeightDisplay.spoken(weightKg, unit: unit, language: language),
            RepsText.spoken(reps, language: language),
        ]
        let rirText = RIRText.spoken(rir, language: language)
        if !rirText.isEmpty {
            parts.append(rirText)
        }
        if let isDone {
            parts.append(
                isDone
                    ? String(localized: "done", bundle: language.bundle)
                    : String(localized: "not done", bundle: language.bundle)
            )
        }
        return parts.joined(separator: ", ")
    }

    /// The long VoiceOver form of a stored set.
    /// - Parameter includesDoneState: `false` in history, where every set is done.
    static func spoken(
        of set: SetRecord,
        number: Int?,
        includesDoneState: Bool = true,
        unit: WeightUnit,
        language: DisplayLanguage = .app
    ) -> String {
        spoken(
            type: set.type,
            number: number,
            weightKg: set.weightKg,
            reps: set.reps,
            rir: set.rir,
            isDone: includesDoneState ? set.isDone : nil,
            unit: unit,
            language: language
        )
    }
}
