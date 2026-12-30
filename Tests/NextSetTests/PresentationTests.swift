import Foundation
import LiftCore
import Testing
@testable import NextSet

/// The presentation layer (`App/NextSet/Presentation`): LiftCore values as English and Hebrew text.
@MainActor
@Suite("Presentation")
struct PresentationTests {
    private static let languages: [DisplayLanguage] = [.english, .hebrew]

    /// The text without the invisible left-to-right isolates.
    private func plain(_ text: String) -> String {
        text.replacingOccurrences(of: LTR.start, with: "").replacingOccurrences(of: LTR.end, with: "")
    }

    private func hasHebrewLetters(_ text: String) -> Bool {
        text.unicodeScalars.contains { (0x05D0...0x05EA).contains($0.value) }
    }

    /// A finished text: not empty, and no format placeholder left in it.
    private func isRendered(_ text: String) -> Bool {
        !plain(text).trimmingCharacters(in: .whitespaces).isEmpty && !text.contains("%")
    }

    private func expectBothLanguages(_ make: (DisplayLanguage) -> String, _ what: String) {
        let english = make(.english)
        let hebrew = make(.hebrew)
        #expect(isRendered(english), "English of \(what): \(english)")
        #expect(isRendered(hebrew), "Hebrew of \(what): \(hebrew)")
        #expect(!hasHebrewLetters(english), "English of \(what) must not be Hebrew: \(english)")
        #expect(hasHebrewLetters(hebrew), "Hebrew of \(what) is missing: \(hebrew)")
    }

    // MARK: Suggestion reasons

    /// One suggestion per reason case, with the kind the engine pairs it with.
    static let reasonSamples: [(kind: SuggestionKind, reason: SuggestionReason, english: String)] = [
        (.increase, .allSetsAtTop(sets: 3, topReps: 12, lowestRIR: 2), "All sets hit 12 with RIR 2+"),
        (.hold, .allSetsAtTop(sets: 3, topReps: 12, lowestRIR: 3), "All sets hit 12 · no further step to take"),
        (.hold, .repsBelowTop(setsAtTop: 2, sets: 3, topReps: 12), "2 of 3 sets hit 12"),
        (.hold, .lowRIR(lowestRIR: 1.5), "Lowest RIR was 1–2 · keep the weight"),
        (.hold, .missingRIR(missing: 1, sets: 3), "RIR missing on 1 set"),
        (.hold, .missingRIR(missing: 2, sets: 3), "RIR missing on 2 sets"),
        (.hold, .missingSets(done: 2, planned: 3), "Only 2 of 3 sets done"),
        (.hold, .missingWeight(missing: 1, sets: 3), "Weight missing on 1 set"),
        (.hold, .missingWeight(missing: 3, sets: 3), "Weight missing on 3 sets"),
        (.hold, .missingReps(missing: 1, sets: 3), "Reps missing on 1 set"),
        (.hold, .missingReps(missing: 2, sets: 3), "Reps missing on 2 sets"),
        (.hold, .increaseTooHard(lowestRIR: 1), "RIR fell to 1 after the increase"),
        (.firstTime, .noHistory, "No history yet · start light"),
        (.hold, .notFeelingWell, "Not feeling well · no increases"),
        (.hold, .deloadWeek, "Lighter week · less weight on purpose"),
    ]

    @Test("Every reason has one line in English and in Hebrew")
    func reasonLines() throws {
        for sample in Self.reasonSamples {
            let english = try #require(SuggestionPresenter.reason(sample.reason, kind: sample.kind, language: .english))
            #expect(plain(english) == sample.english)
            #expect(!english.contains("\n"))
            expectBothLanguages(
                { SuggestionPresenter.reason(sample.reason, kind: sample.kind, language: $0) ?? "" },
                "\(sample.reason)"
            )
        }
    }

    @Test("A reason keeps its numbers in Hebrew")
    func reasonNumbersInHebrew() throws {
        let line = try #require(
            SuggestionPresenter.reason(.repsBelowTop(setsAtTop: 2, sets: 3, topReps: 12), language: .hebrew)
        )
        #expect(line.contains("2") && line.contains("3") && line.contains("12"))
        let increase = try #require(
            SuggestionPresenter.reason(.allSetsAtTop(sets: 3, topReps: 12, lowestRIR: 2), kind: .increase, language: .hebrew)
        )
        #expect(increase.contains(LTR.isolate("RIR 2+")), "RIR 2+ stays one left-to-right fragment: \(increase)")
    }

    @Test("An unspecified reason has no line")
    func unspecifiedReason() {
        for language in DisplayLanguage.allCases {
            #expect(SuggestionPresenter.reason(.unspecified, language: language) == nil)
            #expect(SuggestionPresenter.reason(for: Suggestion(kind: .hold, weightKg: 40, reason: .unspecified), language: language) == nil)
        }
    }

    // MARK: Suggestion headline, alternative, notice

    @Test("The headline is weight × reps, left to right, in the display unit")
    func headline() {
        let increase = Suggestion(kind: .increase, weightKg: 42.5, repsLow: 10, repsHigh: 10, reason: .unspecified)
        let text = SuggestionPresenter.headline(for: increase, unit: .kg)
        #expect(plain(text) == "42.5 kg × 10")
        #expect(text.hasPrefix(LTR.start) && text.hasSuffix(LTR.end))
        #expect(plain(SuggestionPresenter.headline(for: increase, unit: .lb)) == "93.5 lb × 10")
        #expect(SuggestionPresenter.headline(for: increase, unit: .kg, language: .hebrew) == text)

        let range = Suggestion(kind: .hold, weightKg: 40, repsLow: 8, repsHigh: 12, reason: .unspecified)
        #expect(plain(SuggestionPresenter.headline(for: range, unit: .kg)) == "40 kg × 8–12")
        let weightOnly = Suggestion(kind: .hold, weightKg: 20, reason: .unspecified)
        #expect(plain(SuggestionPresenter.headline(for: weightOnly, unit: .kg)) == "20 kg")
    }

    @Test("A suggestion without a weight shows the rep target, never a zero")
    func headlineWithoutWeight() {
        let first = Suggestion(kind: .firstTime, repsLow: 8, repsHigh: 12, reason: .noHistory)
        #expect(plain(SuggestionPresenter.headline(for: first, unit: .kg, language: .english)) == "8–12 reps")
        expectBothLanguages({ SuggestionPresenter.headline(for: first, unit: .kg, language: $0) }, "headline without weight")
        let nothing = Suggestion(kind: .hold, reason: .unspecified)
        for language in Self.languages {
            #expect(SuggestionPresenter.headline(for: nothing, unit: .kg, language: language) == Formatting.blank)
            #expect(!SuggestionPresenter.headline(for: first, unit: .kg, language: language).contains("0 kg"))
        }
    }

    @Test("The direction decides the symbol")
    func direction() {
        let reason = SuggestionReason.unspecified
        #expect(SuggestionDirection(Suggestion(kind: .increase, weightKg: 42.5, reason: reason)) == .increase)
        #expect(SuggestionDirection(Suggestion(kind: .hold, weightKg: 40, reason: reason)) == .hold)
        #expect(SuggestionDirection(Suggestion(kind: .hold, weightKg: 36, reason: .deloadWeek)) == .decrease)
        #expect(SuggestionDirection(Suggestion(kind: .firstTime, reason: .noHistory)) == .firstTime)
        #expect(SuggestionDirection.increase.symbolName == "arrow.up")
        #expect(SuggestionDirection.hold.symbolName == "equal")
        #expect(SuggestionDirection.decrease.symbolName == "arrow.down")
        #expect(SuggestionDirection.firstTime.symbolName == "info.circle")
        for direction in SuggestionDirection.allCases {
            expectBothLanguages({ direction.spokenName(in: $0) }, "direction \(direction)")
        }
    }

    @Test("Rule 6: the previous weight is offered with a label")
    func alternative() throws {
        let hard = Suggestion(kind: .hold, weightKg: 42.5, repsLow: 8, repsHigh: 12, reason: .increaseTooHard(lowestRIR: 1), alternativeWeightKg: 40)
        let label = try #require(SuggestionPresenter.alternativeLabel(for: hard, unit: .kg, language: .english))
        #expect(plain(label) == "Or go back to 40 kg")
        #expect(label.contains(LTR.isolate("40 kg")))
        expectBothLanguages({ SuggestionPresenter.alternativeLabel(for: hard, unit: .kg, language: $0) ?? "" }, "alternative")
        let plainHold = Suggestion(kind: .hold, weightKg: 40, reason: .lowRIR(lowestRIR: 1))
        #expect(SuggestionPresenter.alternativeLabel(for: plainHold, unit: .kg) == nil)
    }

    @Test("Rule 7: an increase beyond the recommended number has a notice")
    func increaseNotice() throws {
        let third = Suggestion(kind: .increase, weightKg: 42.5, reason: .unspecified, exceedsRecommendedIncreases: true)
        let notice = try #require(SuggestionPresenter.increaseNotice(for: third, language: .english))
        #expect(notice == "More than 2 increases in this workout")
        expectBothLanguages({ SuggestionPresenter.increaseNotice(for: third, language: $0) ?? "" }, "notice")
        #expect(SuggestionPresenter.increaseNotice(for: Suggestion(kind: .increase, weightKg: 42.5, reason: .unspecified)) == nil)
    }

    @Test("Rule 1: a comparison with another workout is noted")
    func comparisonNote() {
        let other = Suggestion(kind: .hold, weightKg: 40, reason: .unspecified, basedOnWorkoutID: UUID(), comparedSameDay: false)
        expectBothLanguages({ SuggestionPresenter.comparisonNote(for: other, language: $0) ?? "" }, "comparison note")
        let same = Suggestion(kind: .hold, weightKg: 40, reason: .unspecified, basedOnWorkoutID: UUID(), comparedSameDay: true)
        #expect(SuggestionPresenter.comparisonNote(for: same) == nil)
        #expect(SuggestionPresenter.comparisonNote(for: Suggestion(kind: .firstTime, reason: .noHistory)) == nil)
    }

    @Test("VoiceOver reads the whole suggestion")
    func spokenSuggestion() {
        let increase = Suggestion(
            kind: .increase, weightKg: 42.5, repsLow: 10, repsHigh: 10,
            reason: .allSetsAtTop(sets: 3, topReps: 12, lowestRIR: 2), exceedsRecommendedIncreases: true
        )
        #expect(
            plain(SuggestionPresenter.spoken(for: increase, unit: .kg, language: .english))
                == "Suggestion: Increase, 42.5 kilograms, 10 reps. All sets hit 12 with RIR 2+. More than 2 increases in this workout"
        )
        expectBothLanguages({ SuggestionPresenter.spoken(for: increase, unit: .kg, language: $0) }, "spoken suggestion")
        let first = Suggestion(kind: .firstTime, repsLow: 8, repsHigh: 12, reason: .noHistory)
        #expect(
            SuggestionPresenter.spoken(for: first, unit: .kg, language: .english)
                == "Suggestion: First time, 8 to 12 reps. No history yet · start light"
        )
    }

    // MARK: Last result

    private func result(
        _ sets: [(weight: Double?, reps: Int?, rir: Double?)],
        samePlanDay: Bool = true,
        deload: Bool = false,
        date: Date = Date(timeIntervalSince1970: 1_700_000_000)
    ) -> LastResult {
        LastResult(
            workoutID: UUID(),
            date: date,
            isSamePlanDay: samePlanDay,
            isDeload: deload,
            sets: sets.map { LastResult.WorkingSet(weightKg: $0.weight, reps: $0.reps, rir: $0.rir) },
            topWeightKg: sets.compactMap(\.weight).max(),
            repsAtTopWeight: sets.map(\.reps)
        )
    }

    @Test("The last result is one compact left-to-right line")
    func lastResultText() {
        let uniform = result([(40, 12, 3), (40, 12, 2), (40, 11, 2)])
        let text = LastResultPresenter.text(for: uniform, unit: .kg)
        #expect(plain(text) == "40 kg × 12, 12, 11 · RIR 2")
        #expect(text.hasPrefix(LTR.start) && text.hasSuffix(LTR.end))
        #expect(plain(LastResultPresenter.text(for: uniform, unit: .kg, includesUnit: false)) == "40 × 12, 12, 11 · RIR 2")
        #expect(plain(LastResultPresenter.text(for: uniform, unit: .lb)) == "88 lb × 12, 12, 11 · RIR 2")
    }

    @Test("Mixed weights stay readable; a blank RIR is left out; blank values stay blank")
    func lastResultBlanks() {
        let mixed = result([(40, 12, nil), (40, 12, nil), (37.5, 10, nil)])
        #expect(plain(LastResultPresenter.text(for: mixed, unit: .kg)) == "40 kg × 12, 12 · 37.5 kg × 10")
        let halfRecorded = result([(nil, 12, 2.5), (40, nil, 4)])
        #expect(plain(LastResultPresenter.text(for: halfRecorded, unit: .kg)) == "– × 12 · 40 kg × – · RIR 2–3")
        #expect(LastResultPresenter.lowestRIR(of: mixed) == nil)
        #expect(LastResultPresenter.lowestRIR(of: halfRecorded) == 2.5)
        #expect(LastResultPresenter.text(for: nil, unit: .kg) == "–")
        #expect(LastResultPresenter.blank == Formatting.blank)
        #expect(!plain(LastResultPresenter.text(for: mixed, unit: .kg)).contains("RIR"))
    }

    @Test("The caption says when and where the result comes from")
    func lastResultCaption() {
        var utc = Calendar(identifier: .gregorian)
        utc.timeZone = TimeZone(identifier: "UTC") ?? .gmt
        let now = Date(timeIntervalSince1970: 1_700_000_000 + 86_400)
        let yesterday = result([(40, 12, 2)], samePlanDay: false, deload: true)
        #expect(
            LastResultPresenter.caption(for: yesterday, now: now, calendar: utc, language: .english)
                == "Yesterday · another workout · lighter week"
        )
        expectBothLanguages({ LastResultPresenter.caption(for: yesterday, now: now, calendar: utc, language: $0) }, "caption")
        let plainResult = result([(40, 12, 2)], date: now)
        #expect(LastResultPresenter.caption(for: plainResult, now: now, calendar: utc, language: .english) == "Today")
    }

    @Test("VoiceOver reads the last result in words")
    func lastResultSpoken() {
        let uniform = result([(40, 12, 3), (40, 12, 2), (40, 11, 2)])
        #expect(
            LastResultPresenter.spoken(for: uniform, unit: .kg, language: .english)
                == "Last time: 40 kilograms, 12, 12, 11 reps, RIR 2"
        )
        expectBothLanguages({ LastResultPresenter.spoken(for: uniform, unit: .kg, language: $0) }, "spoken last result")
        let blank = result([(nil, nil, nil)])
        #expect(
            LastResultPresenter.spoken(for: blank, unit: .kg, language: .english)
                == "Last time: Weight not recorded, Reps not recorded"
        )
    }

    // MARK: Sets

    @Test("A set summary shows blanks as blanks and leaves a blank RIR out")
    func setSummary() {
        #expect(plain(SetPresenter.summary(weightKg: 45, reps: 12, rir: 2.5, unit: .kg)) == "45 kg × 12 · RIR 2–3")
        #expect(plain(SetPresenter.summary(weightKg: 45, reps: 12, unit: .kg)) == "45 kg × 12")
        #expect(plain(SetPresenter.summary(weightKg: 45, reps: nil, unit: .kg)) == "45 kg × –")
        #expect(plain(SetPresenter.summary(weightKg: nil, reps: 12, rir: 4, unit: .kg)) == "– × 12 · RIR 4+")
        #expect(SetPresenter.summary(weightKg: nil, reps: nil, unit: .kg) == "–")
        #expect(plain(SetPresenter.summary(weightKg: 45, reps: 12, unit: .lb)) == "99 lb × 12")
        let stored = SetRecord(order: 0, weightKg: 0, reps: 0, rir: 0, updatedAt: Date(timeIntervalSince1970: 0))
        #expect(plain(SetPresenter.summary(of: stored, unit: .kg)) == "0 kg × 0 · RIR 0", "A recorded zero is a value, not a blank")
    }

    @Test("VoiceOver reads a set in full")
    func setSpoken() {
        #expect(
            SetPresenter.spoken(number: 2, weightKg: 45, reps: 12, rir: 2.5, isDone: false, unit: .kg, language: .english)
                == "Set 2, 45 kilograms, 12 reps, RIR 2 to 3, not done"
        )
        #expect(
            SetPresenter.spoken(type: .warmup, number: nil, weightKg: nil, reps: nil, rir: nil, isDone: true, unit: .lb, language: .english)
                == "Warm-up set, Weight not recorded, Reps not recorded, done"
        )
        #expect(
            SetPresenter.spoken(type: .failure, number: nil, weightKg: 100, reps: 1, rir: 4, isDone: nil, unit: .lb, language: .english)
                == "Set to failure, 220.5 pounds, 1 rep, RIR 4 or more"
        )
        expectBothLanguages(
            { SetPresenter.spoken(number: 2, weightKg: 45, reps: 12, rir: 2.5, isDone: false, unit: .kg, language: $0) },
            "spoken set"
        )
        expectBothLanguages(
            { SetPresenter.spoken(type: .drop, number: nil, weightKg: nil, reps: nil, rir: nil, isDone: true, unit: .kg, language: $0) },
            "spoken blank set"
        )
    }

    // MARK: RIR, reps, weights

    @Test("RIR uses LiftCore's tokens; a blank RIR stays blank")
    func rirText() {
        #expect(RIRText.value(nil) == "–")
        #expect(RIRText.label(nil).isEmpty)
        for language in DisplayLanguage.allCases {
            #expect(RIRText.spoken(nil, language: language).isEmpty)
        }
        for (value, token) in zip(RIR.allowedValues, RIR.displayTokens) {
            #expect(RIRText.value(value) == token)
            #expect(plain(RIRText.label(value)) == "RIR \(token)")
            for language in Self.languages {
                let spoken = RIRText.spoken(value, language: language)
                #expect(isRendered(spoken) && spoken.hasPrefix("RIR "), "Spoken RIR \(value) in \(language): \(spoken)")
            }
        }
        #expect(RIRText.spoken(0, language: .english) == "RIR 0")
        #expect(RIRText.spoken(2.5, language: .english) == "RIR 2 to 3")
        #expect(RIRText.spoken(4, language: .english) == "RIR 4 or more")
        #expect(hasHebrewLetters(RIRText.spoken(2.5, language: .hebrew)))
    }

    @Test("Reps with their word")
    func repsText() {
        #expect(RepsText.value(nil) == "–")
        #expect(RepsText.value(12) == "12")
        #expect(RepsText.count(1, language: .english) == "1 rep")
        #expect(RepsText.count(12, language: .english) == "12 reps")
        #expect(plain(RepsText.target(low: 8, high: 12, language: .english)) == "8–12 reps")
        #expect(RepsText.target(low: 10, high: 10, language: .english) == "10 reps")
        #expect(RepsText.target(low: nil, high: nil, language: .hebrew) == "–")
        #expect(RepsText.spokenTarget(low: 12, high: 8, language: .english) == "8 to 12 reps")
        #expect(RepsText.spokenTarget(low: nil, high: nil, language: .english).isEmpty)
        expectBothLanguages({ RepsText.count(1, language: $0) }, "1 rep")
        expectBothLanguages({ RepsText.count(5, language: $0) }, "5 reps")
        expectBothLanguages({ RepsText.target(low: 8, high: 12, language: $0) }, "rep target")
        expectBothLanguages({ RepsText.spoken(nil, language: $0) }, "blank reps")
        expectBothLanguages({ RepsText.spokenTarget(low: 8, high: 12, language: $0) }, "spoken rep target")
    }

    @Test("Weights follow the unit and stay blank when unknown")
    func weightDisplay() {
        #expect(plain(WeightDisplay.text(42.5, unit: .kg)) == "42.5 kg")
        #expect(plain(WeightDisplay.text(42.5, unit: .lb)) == "93.5 lb")
        #expect(WeightDisplay.text(nil, unit: .kg) == "–")
        #expect(WeightDisplay.spoken(42.5, unit: .kg, language: .english) == "42.5 kilograms")
        #expect(WeightDisplay.spoken(42.5, unit: .lb, language: .english) == "93.5 pounds")
        #expect(WeightDisplay.spoken(42.5, unit: .kg, language: .app) == WeightFormat.spoken(kilograms: 42.5, in: .kg))
        expectBothLanguages({ WeightDisplay.spoken(42.5, unit: .kg, language: $0) }, "spoken kg")
        expectBothLanguages({ WeightDisplay.spoken(42.5, unit: .lb, language: $0) }, "spoken lb")
        expectBothLanguages({ WeightDisplay.spoken(nil, unit: .kg, language: $0) }, "spoken blank weight")
        #expect(plain(WeightDisplay.signedChange(-0.4, unit: .kg)) == "\u{2212}0.4 kg")
        #expect(plain(WeightDisplay.signedChange(2.5, unit: .kg)) == "+2.5 kg")
        #expect(plain(WeightDisplay.signedChange(0.01, unit: .kg)) == "0 kg")
        #expect(WeightDisplay.signedChange(nil, unit: .kg) == "–")
    }

    // MARK: Names

    @Test("Every enum case has a name in both languages")
    func names() {
        for value in MuscleGroup.allCases {
            expectBothLanguages({ value.displayName(in: $0) }, "muscle group \(value)")
        }
        for value in Equipment.allCases {
            expectBothLanguages({ value.displayName(in: $0) }, "equipment \(value)")
        }
        for value in LoadType.allCases {
            expectBothLanguages({ value.displayName(in: $0) }, "load type \(value)")
        }
        for value in SetType.allCases {
            expectBothLanguages({ value.displayName(in: $0) }, "set type \(value)")
            expectBothLanguages({ value.spokenName(in: $0) }, "spoken set type \(value)")
            expectBothLanguages({ value.spokenName(number: 2, in: $0) }, "spoken numbered set type \(value)")
        }
        for value in CardioType.allCases {
            expectBothLanguages({ value.displayName(in: $0) }, "cardio \(value)")
        }
        for value in MeasurementKind.allCases {
            expectBothLanguages({ value.displayName(in: $0) }, "measurement \(value)")
        }
        for value in PersonalRecordKind.allCases {
            expectBothLanguages({ value.displayName(in: $0) }, "record \(value)")
            expectBothLanguages({ value.displayName(loadType: .assistance, in: $0) }, "assistance record \(value)")
        }
        #expect(MuscleGroup.back.displayName(in: .hebrew) == "גב")
        // The key differs from the navigation button "Back"; the catalog gives the English text (D-279).
        #expect(MuscleGroup.back.displayName(in: .english) == "Back")
        #expect(MuscleGroup.sideDelts.displayName(in: .english) == "Side delts")
        #expect(PersonalRecordKind.heaviestWeight.displayName(loadType: .assistance, in: .english) == "Least assistance")
    }

    @Test("Load types have a short caption, except a total weight")
    func loadTypeCaptions() {
        #expect(LoadType.total.shortCaption(in: .english) == nil)
        #expect(LoadType.total.shortCaption(in: .hebrew) == nil)
        #expect(LoadType.perHand.shortCaption(in: .english) == "per hand")
        #expect(LoadType.perLeg.shortCaption(in: .english) == "per leg")
        #expect(LoadType.platesOnly.shortCaption(in: .english) == "plates only")
        #expect(LoadType.assistance.shortCaption(in: .english) == "assistance")
        for value in LoadType.allCases where value != .total {
            expectBothLanguages({ value.shortCaption(in: $0) ?? "" }, "caption of \(value)")
        }
    }

    @Test("Set types have the badge letters of the design system")
    func setTypeBadges() {
        #expect(SetType.working.badgeLetter(in: .english) == nil)
        #expect(SetType.warmup.badgeLetter(in: .english) == "W")
        #expect(SetType.drop.badgeLetter(in: .english) == "D")
        #expect(SetType.failure.badgeLetter(in: .english) == "F")
        for type in SetType.allCases where type != .working {
            let letter = type.badgeLetter(in: .hebrew) ?? ""
            #expect(letter.count == 1 && hasHebrewLetters(letter))
            #expect(type.displayName(in: .english) == String(localized: SetTypeBadge.name(of: type)))
        }
        #expect(SetType.working.spokenName(number: 2, in: .english) == "Set 2")
    }

    @Test("A cardio type the user typed is shown as typed")
    func storedCardioType() {
        #expect(CardioType.displayName(ofStoredType: "walk", in: .english) == "Walk")
        #expect(CardioType.displayName(ofStoredType: "walk", in: .hebrew) == CardioType.walk.displayName(in: .hebrew))
        #expect(CardioType.displayName(ofStoredType: " Zumba ", in: .hebrew) == "Zumba")
        #expect(CardioType.displayName(ofStoredType: "", in: .english) == "Other")
    }

    // MARK: Records and trend

    @Test("A record shows the set or the estimate")
    func records() {
        let now = Date(timeIntervalSince1970: 1_700_000_000)
        let heaviest = PersonalRecord(
            exerciseID: UUID(), kind: .heaviestWeight, value: 100, weightKg: 100, reps: 5,
            date: now, workoutID: UUID(), setID: UUID()
        )
        #expect(plain(RecordPresenter.valueText(for: heaviest, unit: .kg)) == "100 kg × 5")
        let estimate = PersonalRecord(
            exerciseID: UUID(), kind: .bestE1RM, value: 112.5, weightKg: 100, reps: 5,
            date: now, workoutID: UUID(), setID: UUID()
        )
        #expect(plain(RecordPresenter.valueText(for: estimate, unit: .kg)) == "112.5 kg")
        let event = PersonalRecordEvent(
            exerciseID: UUID(), kind: .bestRepsAtWeight, oldValue: 10, newValue: 12, weightKg: 80, reps: 12,
            workoutID: UUID(), setID: UUID()
        )
        #expect(plain(RecordPresenter.valueText(for: event, unit: .kg)) == "80 kg × 12")
        #expect(RecordPresenter.newRecordLine(for: event, language: .english) == "New record · Most reps at a weight")
        expectBothLanguages({ RecordPresenter.newRecordLine(for: event, language: $0) }, "new record line")
    }

    @Test("Every trend judgement has a line in both languages")
    func trendLines() {
        for judgement in TrendJudgement.allCases {
            expectBothLanguages({ TrendPresenter.line(for: judgement, language: $0) }, "trend \(judgement)")
        }
        for insufficiency in TrendInsufficiency.allCases {
            expectBothLanguages(
                { TrendPresenter.line(for: .insufficientData, insufficiency: insufficiency, language: $0) },
                "trend \(insufficiency)"
            )
        }
        #expect(TrendPresenter.line(for: .onTrack, language: .english) == "On track")
        #expect(
            TrendPresenter.line(for: .insufficientData, insufficiency: .noRecentWeighIns, language: .english)
                == "No weigh-in in the last 7 days"
        )
        #expect(plain(TrendPresenter.weeklyRate(-0.42, unit: .kg, language: .english)) == "\u{2212}0.4 kg per week")
        #expect(TrendPresenter.weeklyRate(nil, unit: .kg, language: .hebrew) == "–")
        expectBothLanguages({ TrendPresenter.weeklyRate(0.2, unit: .lb, language: $0) }, "weekly rate")
    }

    // MARK: Dates and durations

    @Test("Weekday names come from the system calendar")
    func weekdays() {
        #expect(DateText.weekdayName(1, language: .english) == "Sunday")
        #expect(DateText.weekdayName(7, language: .english) == "Saturday")
        #expect(DateText.weekdayName(2, style: .short, language: .english) == "Mon")
        #expect(DateText.weekdayName(1, language: .hebrew) == "יום ראשון")
        #expect(DateText.weekdayName(0, language: .english).isEmpty)
        #expect(DateText.weekdayName(8, language: .hebrew).isEmpty)
        for weekday in 1...7 {
            for style in [DateText.WeekdayStyle.full, .short, .veryShort] {
                expectBothLanguages({ DateText.weekdayName(weekday, style: style, language: $0) }, "weekday \(weekday)")
            }
        }
        #expect(DateText.orderedWeekdays(firstWeekday: 1) == [1, 2, 3, 4, 5, 6, 7])
        #expect(DateText.orderedWeekdays(firstWeekday: 2) == [2, 3, 4, 5, 6, 7, 1])
        #expect(DateText.orderedWeekdays(firstWeekday: 9) == [1, 2, 3, 4, 5, 6, 7])
    }

    @Test("Relative days: today, yesterday, tomorrow, then the date")
    func relativeDays() {
        var utc = Calendar(identifier: .gregorian)
        utc.timeZone = TimeZone(identifier: "UTC") ?? .gmt
        let now = Date(timeIntervalSince1970: 1_700_086_400) // 15 November 2023, 22:13 UTC
        func text(_ days: Double, _ language: DisplayLanguage) -> String {
            DateText.relativeDay(now.addingTimeInterval(days * 86_400), now: now, calendar: utc, language: language)
        }
        #expect(text(0, .english) == "Today")
        #expect(text(-1, .english) == "Yesterday")
        #expect(text(1, .english) == "Tomorrow")
        for days in [0.0, -1, 1] {
            expectBothLanguages({ text(days, $0) }, "relative day \(days)")
        }
        let earlier = text(-3, .english)
        #expect(earlier.contains("12") && earlier.contains("Nov") && !earlier.contains("2023"))
        let lastYear = text(-400, .english)
        #expect(lastYear.contains("2022"))
        #expect(hasHebrewLetters(text(-3, .hebrew)))
        // Late in the evening the day before is still "yesterday", not "today".
        let lateYesterday = now.addingTimeInterval(-23 * 3600)
        #expect(DateText.relativeDay(lateYesterday, now: now, calendar: utc, language: .english) == "Yesterday")
        #expect(DateText.fullDay(now, calendar: utc, language: .english).contains("Wednesday"))
        #expect(!DateText.time(now, calendar: utc, language: .english).isEmpty)
    }

    @Test("Durations: a clock, short words, full words")
    func durations() {
        #expect(plain(DurationText.clock(90)) == "1:30")
        #expect(DurationText.short(nil, language: .english) == "–")
        #expect(DurationText.short(-5, language: .english) == "–")
        #expect(DurationText.spoken(nil, language: .hebrew).isEmpty)
        #expect(DurationText.minutes(nil, language: .hebrew) == "–")
        let hourAndMinutes = DurationText.short(3950, language: .english)
        #expect(hourAndMinutes.contains("1") && hourAndMinutes.contains("5") && !hourAndMinutes.contains("50"))
        #expect(DurationText.short(2700, language: .english).contains("45"))
        #expect(DurationText.short(40, language: .english).contains("40"))
        #expect(DurationText.minutes(45, language: .english).contains("45"))
        expectBothLanguages({ DurationText.short(3950, language: $0) }, "short duration")
        expectBothLanguages({ DurationText.spoken(3950, language: $0) }, "spoken duration")
        expectBothLanguages({ DurationText.minutes(45, language: $0) }, "minutes")
    }

    // MARK: Languages

    @Test("The test languages read their own String Catalog")
    func languages() {
        #expect(DisplayLanguage.hebrew.isRightToLeft)
        #expect(!DisplayLanguage.english.isRightToLeft)
        #expect(DisplayLanguage.app.bundle == Bundle.main)
        #expect(DisplayLanguage.hebrew.bundle != Bundle.main, "The app bundle has a he.lproj folder")
        #expect(MuscleGroup.chest.displayName(in: .english) == "Chest")
        #expect(MuscleGroup.chest.displayName(in: .hebrew) == "חזה")
    }
}
