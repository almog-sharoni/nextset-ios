import Foundation
import Testing
@testable import LiftCore

@Suite("Suggestion")
struct SuggestionTests {
    // MARK: SuggestionReason JSON format (part of the backup format)

    @Test func reasonJSONFormatIsPinned() throws {
        let expected: [(SuggestionReason, String)] = [
            (.allSetsAtTop(sets: 3, topReps: 12, lowestRIR: 2.5),
             #"{"code":"allSetsAtTop","lowestRIR":2.5,"sets":3,"topReps":12}"#),
            (.repsBelowTop(setsAtTop: 1, sets: 3, topReps: 12),
             #"{"code":"repsBelowTop","sets":3,"setsAtTop":1,"topReps":12}"#),
            (.lowRIR(lowestRIR: 1.5), #"{"code":"lowRIR","lowestRIR":1.5}"#),
            (.missingRIR(missing: 2, sets: 3), #"{"code":"missingRIR","missing":2,"sets":3}"#),
            (.missingSets(done: 2, planned: 3), #"{"code":"missingSets","done":2,"planned":3}"#),
            (.missingWeight(missing: 1, sets: 3), #"{"code":"missingWeight","missing":1,"sets":3}"#),
            (.missingReps(missing: 2, sets: 3), #"{"code":"missingReps","missing":2,"sets":3}"#),
            (.increaseTooHard(lowestRIR: 0.5), #"{"code":"increaseTooHard","lowestRIR":0.5}"#),
            (.noHistory, #"{"code":"noHistory"}"#),
            (.notFeelingWell, #"{"code":"notFeelingWell"}"#),
            (.deloadWeek, #"{"code":"deloadWeek"}"#),
            (.unspecified, #"{"code":"unspecified"}"#),
        ]
        // The table covers every case of the fixture list, which the round-trip test uses too.
        #expect(expected.map(\.0) == Fixtures.allReasons)
        for (reason, json) in expected {
            #expect(try TestJSON.string(reason) == json)
            #expect(try TestJSON.decode(SuggestionReason.self, from: json) == reason)
        }
    }

    @Test func reasonCodesAreStableAndUnique() {
        #expect(Fixtures.allReasons.map(\.code) == [
            "allSetsAtTop", "repsBelowTop", "lowRIR", "missingRIR", "missingSets", "missingWeight",
            "missingReps", "increaseTooHard", "noHistory", "notFeelingWell", "deloadWeek", "unspecified",
        ])
        #expect(Set(Fixtures.allReasons.map(\.code)).count == Fixtures.allReasons.count)
    }

    @Test func reasonRoundTripsWithWholeNumberRIR() throws {
        // A whole RIR is written without a fraction ("2") and must still decode as a Double.
        let reason = SuggestionReason.allSetsAtTop(sets: 2, topReps: 15, lowestRIR: 2)
        #expect(try TestJSON.roundTrip(reason) == reason)
        #expect(try TestJSON.roundTripDefaultCoders(reason) == reason)
    }

    @Test(arguments: [
        #"{"code":"somethingFromTheFuture","weeks":3}"#,   // unknown code
        #"{"code":"allSetsAtTop","sets":3}"#,              // known code, values missing
        #"{"code":"missingSets","done":"two","planned":3}"#, // known code, wrong value type
        #"{"code":"lowRIR","lowestRIR":null}"#,            // known code, null value
        #"{"code":7}"#,                                    // code is not a string
        #"{}"#,                                            // no code
        #""lowRIR""#,                                      // not an object
        #"12"#,
        #"[1,2]"#,
    ])
    func unreadableReasonDecodesToUnspecified(json: String) throws {
        // Wrapped in an array so that scalar JSON values are valid top-level input everywhere.
        let decoded = try TestJSON.decode([SuggestionReason].self, from: "[\(json)]")
        #expect(decoded == [.unspecified])
    }

    @Test func reasonIgnoresExtraKeys() throws {
        let json = #"{"code":"missingRIR","missing":1,"sets":3,"note":"added later"}"#
        #expect(try TestJSON.decode(SuggestionReason.self, from: json) == .missingRIR(missing: 1, sets: 3))
    }

    // MARK: Suggestion

    @Test func initDefaults() {
        let suggestion = Suggestion(kind: .firstTime, reason: .noHistory)
        #expect(suggestion.kind == .firstTime)
        #expect(suggestion.weightKg == nil)
        #expect(suggestion.repsLow == nil)
        #expect(suggestion.repsHigh == nil)
        #expect(suggestion.reason == .noHistory)
        #expect(suggestion.alternativeWeightKg == nil)
        #expect(suggestion.exceedsRecommendedIncreases == false)
        #expect(suggestion.basedOnWorkoutID == nil)
        #expect(suggestion.comparedSameDay == false)
    }

    @Test func isIncrease() {
        #expect(Suggestion(kind: .increase, reason: .unspecified).isIncrease)
        #expect(!Suggestion(kind: .hold, reason: .unspecified).isIncrease)
        #expect(!Suggestion(kind: .firstTime, reason: .unspecified).isIncrease)
    }

    @Test func fullyPopulatedRoundTripForEveryReason() throws {
        for reason in Fixtures.allReasons {
            let suggestion = Fixtures.fullSuggestion(reason: reason)
            #expect(try TestJSON.roundTrip(suggestion) == suggestion)
            #expect(try TestJSON.roundTripDefaultCoders(suggestion) == suggestion)
        }
    }

    @Test func jsonKeysArePinned() throws {
        #expect(try TestJSON.keys(Fixtures.fullSuggestion()) == [
            "alternativeWeightKg", "basedOnWorkoutID", "comparedSameDay", "exceedsRecommendedIncreases",
            "kind", "reason", "repsHigh", "repsLow", "weightKg",
        ])
    }

    @Test func nilOptionalsAreLeftOutOfTheJSON() throws {
        let suggestion = Suggestion(kind: .firstTime, reason: .noHistory)
        #expect(try TestJSON.string(suggestion)
            == #"{"comparedSameDay":false,"exceedsRecommendedIncreases":false,"kind":"firstTime","reason":{"code":"noHistory"}}"#)
        #expect(try TestJSON.roundTrip(suggestion) == suggestion)
    }

    @Test func emptyObjectDecodesToTheMostCautiousSuggestion() throws {
        let decoded = try TestJSON.decode(Suggestion.self, from: "{}")
        #expect(decoded == Suggestion(kind: .hold, reason: .unspecified))
    }

    @Test func explicitNullsDecodeLikeMissingKeys() throws {
        let json = """
        {"kind": null, "weightKg": null, "repsLow": null, "repsHigh": null, "reason": null,
         "alternativeWeightKg": null, "exceedsRecommendedIncreases": null, "basedOnWorkoutID": null,
         "comparedSameDay": null}
        """
        #expect(try TestJSON.decode(Suggestion.self, from: json) == Suggestion(kind: .hold, reason: .unspecified))
    }

    @Test func unknownKindAndReasonFallBackButKeepTheNumbers() throws {
        let json = """
        {"kind": "decrease", "weightKg": 37.5, "repsLow": 10, "repsHigh": 12,
         "reason": {"code": "tooHeavyLately", "sessions": 3}, "comparedSameDay": true,
         "somethingNew": [1, 2, 3]}
        """
        let decoded = try TestJSON.decode(Suggestion.self, from: json)
        #expect(decoded == Suggestion(
            kind: .hold, weightKg: 37.5, repsLow: 10, repsHigh: 12, reason: .unspecified,
            comparedSameDay: true
        ))
    }

    @Test func wrongValueTypeThrows() {
        #expect(throws: DecodingError.self) {
            _ = try TestJSON.decode(Suggestion.self, from: #"{"weightKg": "heavy"}"#)
        }
    }

    @Test func hashableAndSendable() {
        requireSendable(Suggestion.self)
        requireSendable(SuggestionReason.self)
        let first = Fixtures.fullSuggestion()
        var second = first
        #expect(first == second)
        #expect(first.hashValue == second.hashValue)
        second.alternativeWeightKg = 37.5
        #expect(first != second)
        #expect(Set([first, second, first]).count == 2)
        #expect(SuggestionReason.lowRIR(lowestRIR: 1) != .increaseTooHard(lowestRIR: 1))
        #expect(SuggestionReason.missingSets(done: 2, planned: 3) != .missingSets(done: 3, planned: 2))
    }
}
