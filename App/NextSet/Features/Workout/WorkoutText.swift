import Foundation
import LiftCore

/// Every word of the workout page that is new with the print block: table "Workout" (`Resources/Workout.xcstrings`).
///
/// The page, the list and the hints take their words from here, so that nobody has to touch the catalog for them. Words that
/// were there before stay where they are (`WorkoutWords`, `Localizable.xcstrings`). Pass a language in tests; the app uses its
/// own. The names of exercises are isolated here: hand them over as they are.
enum WorkoutText {
    // MARK: The block

    /// The big word while lifting: "Done". (The app's other "Done" closes sheets and has another word in Hebrew.)
    static func done(language: DisplayLanguage = .app) -> String {
        String(localized: "Done", table: "Workout", bundle: language.bundle, comment: "The button of a set, on the block of colour: I have done this set")
    }

    /// Under the number: "rep", "reps", "reps each side".
    static func repsUnit(_ reps: Int, eachSide: Bool = false, language: DisplayLanguage = .app) -> String {
        let bundle = language.bundle
        switch (reps == 1, eachSide) {
        case (true, false): return String(localized: "rep", table: "Workout", bundle: bundle, comment: "Under the large number 1: repetitions of a set")
        case (false, false): return String(localized: "reps", table: "Workout", bundle: bundle, comment: "Under the large number: repetitions of a set")
        case (true, true): return String(localized: "rep each side", table: "Workout", bundle: bundle, comment: "Under the large number 1: repetitions on each side of the body")
        case (false, true): return String(localized: "reps each side", table: "Workout", bundle: bundle, comment: "Under the large number: repetitions on each side of the body")
        }
    }

    static func newBest(language: DisplayLanguage = .app) -> String {
        String(localized: "New best", table: "Workout", bundle: language.bundle, comment: "Under the printed number and behind an exercise: more than ever before")
    }

    /// Instead of "reps" after a set that was saved without a weight.
    static func whichWeight(language: DisplayLanguage = .app) -> String {
        String(localized: "Which weight?", table: "Workout", bundle: language.bundle, comment: "Under the printed number: the set was saved without a weight; a tap opens the keypad")
    }

    // MARK: The rest

    static func undo(language: DisplayLanguage = .app) -> String {
        String(localized: "Undo", table: "Workout", bundle: language.bundle, comment: "Button: takes back the last thing that was saved")
    }

    /// VoiceOver: what Undo does after "Start now".
    static func spokenBackToRest(language: DisplayLanguage = .app) -> String {
        String(localized: "Undo, back to the rest", table: "Workout", bundle: language.bundle, comment: "VoiceOver: Undo after the rest was ended by hand: the rest goes on")
    }

    static func startNow(language: DisplayLanguage = .app) -> String {
        String(localized: "Start now", table: "Workout", bundle: language.bundle, comment: "Button in the rest: the next set comes at once")
    }

    static func question(language: DisplayLanguage = .app) -> String {
        String(localized: "How many more could you do?", table: "Workout", bundle: language.bundle, comment: "Question after a set: how many more repetitions were possible")
    }

    /// The answer as a line: "Could do 2 more"; `nil` without one. 4 means 4 or more.
    static func answer(_ rir: Double?, language: DisplayLanguage = .app) -> String? {
        guard let rir = RIR.normalized(rir) else { return nil }
        let bundle = language.bundle, low = Int(rir.rounded(.down))
        if rir != rir.rounded(.down) {
            return String(localized: "Could do \(low) or \(low + 1) more", table: "Workout", bundle: bundle, locale: language.locale, comment: "Answer to the question after a set, for half a step: 2 or 3 more")
        }
        switch low {
        case 0: return String(localized: "Could do no more", table: "Workout", bundle: bundle, comment: "Answer to the question after a set")
        case 1: return String(localized: "Could do 1 more", table: "Workout", bundle: bundle, comment: "Answer to the question after a set")
        case 2, 3: return String(localized: "Could do \(low) more", table: "Workout", bundle: bundle, locale: language.locale, comment: "Answer to the question after a set")
        default: return String(localized: "Could do 4+ more", table: "Workout", bundle: bundle, comment: "Answer to the question after a set: 4 or more")
        }
    }

    /// The digit on a key: "0" … "3", "4+".
    static func key(_ answer: Int) -> String { answer >= 4 ? LTR.isolate("4+") : String(answer) }

    /// VoiceOver on a key: "How many more could you do? 2".
    static func spokenKey(_ answer: Int, language: DisplayLanguage = .app) -> String {
        let value = answer >= 4
            ? String(localized: "4 or more", table: "Workout", bundle: language.bundle, comment: "VoiceOver: the key 4+ of the question after a set")
            : String(answer)
        return "\(question(language: language)) \(value)"
    }

    /// The switch for half steps under the keys: "Between 2 and 3".
    static func between(_ low: Int, language: DisplayLanguage = .app) -> String {
        String(localized: "Between \(low) and \(low + 1)", table: "Workout", bundle: language.bundle, locale: language.locale, comment: "Switch in Change a set: between 2 and 3 more repetitions were possible")
    }

    /// Above the weight in the rest, for VoiceOver: "Next exercise: Lat Pulldown".
    static func nextExercise(_ name: String, language: DisplayLanguage = .app) -> String {
        String(localized: "Next exercise: \(LTR.isolate(name))", table: "Workout", bundle: language.bundle, comment: "VoiceOver: the exercise that comes after the rest")
    }

    // MARK: The window of the rest

    static func onlyNow(language: DisplayLanguage = .app) -> String {
        String(localized: "Only now", table: "Workout", bundle: language.bundle, comment: "Window of the rest: the new length is for this rest only")
    }

    static func always(for name: String, language: DisplayLanguage = .app) -> String {
        String(localized: "Always for \(LTR.isolate(name))", table: "Workout", bundle: language.bundle, comment: "Window of the rest: the new length is kept for this exercise")
    }

    /// When the name is too long.
    static func alwaysForThisExercise(language: DisplayLanguage = .app) -> String {
        String(localized: "Always for this exercise", table: "Workout", bundle: language.bundle, comment: "Window of the rest: the new length is kept for this exercise, when its name is too long")
    }

    /// In a superset or while two exercises take turns.
    static func alwaysForBoth(language: DisplayLanguage = .app) -> String {
        String(localized: "Always for both", table: "Workout", bundle: language.bundle, comment: "Window of the rest: the new length is kept for both exercises that take turns")
    }

    static func changeRest(language: DisplayLanguage = .app) -> String {
        String(localized: "Change the rest", table: "Workout", bundle: language.bundle, comment: "VoiceOver: an action of the clock")
    }

    static func shorterRest(language: DisplayLanguage = .app) -> String {
        String(localized: "Shorter rest", table: "Workout", bundle: language.bundle, comment: "VoiceOver: the minus in the window of the rest")
    }

    static func longerRest(language: DisplayLanguage = .app) -> String {
        String(localized: "Longer rest", table: "Workout", bundle: language.bundle, comment: "VoiceOver: the plus in the window of the rest")
    }

    // MARK: The line on the block

    static func didItEarlier(language: DisplayLanguage = .app) -> String {
        String(localized: "Did it earlier?", table: "Workout", bundle: language.bundle, comment: "Line on the clock: the set was probably done before it was saved; two choices follow")
    }

    /// "Keep 0:40", "2 min ago".
    static func lateLog(_ option: LateLog.Option, now: Date, language: DisplayLanguage = .app) -> String {
        switch option.choice {
        case .keepRest:
            return String(localized: "Keep \(DurationText.clock(option.remaining(at: now)))", table: "Workout", bundle: language.bundle, comment: "After \"Did it earlier?\": the rest that was running goes on, with the time that is left")
        case .minutesAgo(let minutes):
            return minutesAgo(minutes, language: language)
        }
    }

    static func minutesAgo(_ minutes: Int, language: DisplayLanguage = .app) -> String {
        minutes == 1
            ? String(localized: "1 min ago", table: "Workout", bundle: language.bundle, comment: "After \"Did it earlier?\": when the set ended")
            : String(localized: "\(minutes) min ago", table: "Workout", bundle: language.bundle, locale: language.locale, comment: "After \"Did it earlier?\": when the set ended")
    }

    /// "Taking turns with Lat Pulldown."
    static func takingTurns(with name: String, language: DisplayLanguage = .app) -> String {
        String(localized: "Taking turns with \(LTR.isolate(name)).", table: "Workout", bundle: language.bundle, comment: "Line on the clock: two exercises are done set by set in turns; Stop follows")
    }

    /// In the list, on both exercises.
    static func takingTurns(language: DisplayLanguage = .app) -> String {
        String(localized: "Taking turns", table: "Workout", bundle: language.bundle, comment: "List of exercises: this one is done in turns with another one")
    }

    static func stopTurns(language: DisplayLanguage = .app) -> String {
        String(localized: "Stop", table: "Workout", bundle: language.bundle, comment: "Button after \"Taking turns with …\": no longer take turns")
    }

    // MARK: The small line and the mini bar

    static func kind(_ type: SetType, language: DisplayLanguage = .app) -> String? {
        switch type {
        case .warmup: String(localized: "Warm-up", table: "Workout", bundle: language.bundle, comment: "Small line under the exercise: kind of the set")
        case .drop: String(localized: "Drop set", table: "Workout", bundle: language.bundle, comment: "Small line under the exercise: kind of the set")
        case .failure: String(localized: "To failure", table: "Workout", bundle: language.bundle, comment: "Small line under the exercise: kind of the set")
        case .working: nil
        }
    }

    /// "Waiting 4:10", from ten minutes on "Waiting 12 min".
    static func waiting(_ seconds: TimeInterval, language: DisplayLanguage = .app) -> String {
        guard seconds >= 600 else {
            return String(localized: "Waiting \(DurationText.clock(max(seconds, 0)))", table: "Workout", bundle: language.bundle, comment: "Small line: how long the next set has been waiting since the end of the rest")
        }
        let minutes = Int(seconds / 60)
        return String(localized: "Waiting \(minutes) min", table: "Workout", bundle: language.bundle, locale: language.locale, comment: "Small line: how long the next set has been waiting, from ten minutes on")
    }

    /// "Lat Pulldown, rest 1:12": the rest of another exercise than the one on the screen.
    static func rest(of name: String, left: TimeInterval, language: DisplayLanguage = .app) -> String {
        String(localized: "\(LTR.isolate(name)), rest \(DurationText.clock(left))", table: "Workout", bundle: language.bundle, comment: "Small line: an exercise and the rest that is left for it")
    }

    static func isWaiting(_ name: String, language: DisplayLanguage = .app) -> String {
        String(localized: "\(LTR.isolate(name)) is waiting", table: "Workout", bundle: language.bundle, comment: "Small line: the set of another exercise is next")
    }

    static func isReady(_ name: String, language: DisplayLanguage = .app) -> String {
        String(localized: "\(LTR.isolate(name)) is ready", table: "Workout", bundle: language.bundle, comment: "Small line: the rest of another exercise is over")
    }

    /// The mini bar in the rest: "Rest 1:12".
    static func rest(left: TimeInterval, language: DisplayLanguage = .app) -> String {
        String(localized: "Rest \(DurationText.clock(left))", table: "Workout", bundle: language.bundle, comment: "Bar of the workout that was put aside: the rest that is left")
    }

    /// The mini bar after the rest: "Set 2 is waiting".
    static func setIsWaiting(_ number: Int?, language: DisplayLanguage = .app) -> String {
        guard let number else { return String(localized: "The warm-up is waiting", table: "Workout", bundle: language.bundle, comment: "Bar of the workout that was put aside: the rest is over") }
        return String(localized: "Set \(number) is waiting", table: "Workout", bundle: language.bundle, locale: language.locale, comment: "Bar of the workout that was put aside: the rest is over")
    }

    static func restIsOver(language: DisplayLanguage = .app) -> String {
        String(localized: "Rest is over", table: "Workout", bundle: language.bundle, comment: "The rest time has passed")
    }

    // MARK: The end

    /// "10 sets".
    static func sets(_ count: Int, language: DisplayLanguage = .app) -> String {
        count == 1
            ? String(localized: "1 set", table: "Workout", bundle: language.bundle, comment: "End of the workout, large: what was done")
            : String(localized: "\(count) sets", table: "Workout", bundle: language.bundle, locale: language.locale, comment: "End of the workout, large: what was done")
    }

    /// "20 min, 3,123 kg"; without a weight only the time.
    static func summary(minutes: Int, volumeKg: Double, unit: WeightUnit, language: DisplayLanguage = .app) -> String {
        let total = Units.displayValue(kilograms: volumeKg, in: unit).rounded()
        guard total > 0 else {
            return String(localized: "\(minutes) min", table: "Workout", bundle: language.bundle, locale: language.locale, comment: "End of the workout: how long it took")
        }
        let number = Int(total).formatted(.number.grouping(.automatic).locale(Locale(identifier: "en_US")))
        let weight = LTR.measure(number, unit: unit.shortName(in: language), in: language)
        return String(localized: "\(minutes) min, \(weight)", table: "Workout", bundle: language.bundle, locale: language.locale, comment: "End of the workout: how long it took and all weight that was lifted")
    }

    /// Which set the last question is about: "Reverse Crunch, set 2".
    static func set(_ number: Int?, of name: String, language: DisplayLanguage = .app) -> String {
        guard let number else { return LTR.isolate(name) }
        return String(localized: "\(LTR.isolate(name)), set \(number)", table: "Workout", bundle: language.bundle, locale: language.locale, comment: "An exercise and the number of its set")
    }

    static func finish(language: DisplayLanguage = .app) -> String {
        String(localized: "Finish", table: "Workout", bundle: language.bundle, comment: "The button after the last set: the workout is over")
    }

    // MARK: The list

    /// "7 of 20 sets done, 32 min".
    static func progress(done: Int, of all: Int, minutes: Int, language: DisplayLanguage = .app) -> String {
        String(localized: "\(done) of \(all) sets done, \(minutes) min", table: "Workout", bundle: language.bundle, locale: language.locale, comment: "Under the name of the workout in the list: sets done of all sets, and the time so far")
    }

    static func stillOpen(language: DisplayLanguage = .app) -> String {
        String(localized: "Still open", table: "Workout", bundle: language.bundle, comment: "List of exercises: an exercise that was passed over")
    }

    /// Under the name of the current exercise: "2.5 kg more than last time".
    static func moreThanLastTime(_ weight: String, language: DisplayLanguage = .app) -> String {
        String(localized: "\(weight) more than last time", table: "Workout", bundle: language.bundle, comment: "List of exercises: the weight went up by this much")
    }

    /// For a machine that helps: "2.5 kg less help than last time".
    static func lessHelpThanLastTime(_ weight: String, language: DisplayLanguage = .app) -> String {
        String(localized: "\(weight) less help than last time", table: "Workout", bundle: language.bundle, comment: "List of exercises: a machine that helps now helps less by this much")
    }

    static func hideWorkout(language: DisplayLanguage = .app) -> String {
        String(localized: "Hide workout", table: "Workout", bundle: language.bundle, comment: "Button at the top of the list: puts the workout aside, it goes on")
    }

    static func anotherSet(language: DisplayLanguage = .app) -> String {
        String(localized: "Another set", table: "Workout", bundle: language.bundle, comment: "Menu of an exercise: adds a set")
    }

    static func addWarmup(language: DisplayLanguage = .app) -> String {
        String(localized: "Add a warm-up", table: "Workout", bundle: language.bundle, comment: "Menu of an exercise: adds a warm-up before its sets")
    }

    static func swapExercise(language: DisplayLanguage = .app) -> String {
        String(localized: "Swap exercise", table: "Workout", bundle: language.bundle, comment: "Menu of an exercise: another one instead, for today")
    }

    static func noteAndSeat(language: DisplayLanguage = .app) -> String {
        String(localized: "Note and seat", table: "Workout", bundle: language.bundle, comment: "Menu of an exercise, and the title of its page")
    }

    static func howToDoIt(language: DisplayLanguage = .app) -> String {
        String(localized: "How to do it", table: "Workout", bundle: language.bundle, comment: "Menu of an exercise: shows the exercise step by step")
    }

    static func moveUp(language: DisplayLanguage = .app) -> String {
        String(localized: "Move up", table: "Workout", bundle: language.bundle, comment: "Menu of an exercise: one place earlier in the workout")
    }

    static func moveDown(language: DisplayLanguage = .app) -> String {
        String(localized: "Move down", table: "Workout", bundle: language.bundle, comment: "Menu of an exercise: one place later in the workout")
    }

    static func leaveOut(language: DisplayLanguage = .app) -> String {
        String(localized: "Leave out", table: "Workout", bundle: language.bundle, comment: "Menu of an exercise: takes it out of today's workout")
    }

    static func addExercise(language: DisplayLanguage = .app) -> String {
        String(localized: "Add exercise", table: "Workout", bundle: language.bundle, comment: "Button under the list of exercises")
    }

    static func addCardio(language: DisplayLanguage = .app) -> String {
        String(localized: "Add a walk or run", table: "Workout", bundle: language.bundle, comment: "Button under the list of exercises")
    }

    static func workoutNote(language: DisplayLanguage = .app) -> String {
        String(localized: "Note for the workout", table: "Workout", bundle: language.bundle, comment: "Button under the list of exercises")
    }

    static func easyDay(language: DisplayLanguage = .app) -> String {
        String(localized: "Easy day", table: "Workout", bundle: language.bundle, comment: "Switch under the list of exercises: no heavier weights today")
    }

    static func endWorkout(language: DisplayLanguage = .app) -> String {
        String(localized: "End workout", table: "Workout", bundle: language.bundle, comment: "Button under the list of exercises, and the title of its page")
    }

    static func discardWorkout(language: DisplayLanguage = .app) -> String {
        String(localized: "Discard workout", table: "Workout", bundle: language.bundle, comment: "Button under the list of exercises: deletes the workout")
    }

    // MARK: Change a set

    static func kindOfSet(language: DisplayLanguage = .app) -> String {
        String(localized: "Kind of set", table: "Workout", bundle: language.bundle, comment: "Change a set: warm-up, normal, drop set or to failure")
    }

    static func alsoForOpenSets(language: DisplayLanguage = .app) -> String {
        String(localized: "Also for the open sets", table: "Workout", bundle: language.bundle, comment: "Change a set: the sets that are still to do take the new weight too")
    }

    // MARK: Hints

    static func hintFirstSet(language: DisplayLanguage = .app) -> String {
        String(localized: "Do your set first, then tap.", table: "Workout", bundle: language.bundle, comment: "First hint, on the block; one line")
    }

    static func hintSlide(language: DisplayLanguage = .app) -> String {
        String(localized: "Fewer or more? Slide the number.", table: "Workout", bundle: language.bundle, comment: "Second hint, on the block; one line")
    }

    static func hintList(language: DisplayLanguage = .app) -> String {
        String(localized: "Machine taken? Tap the name at the top.", table: "Workout", bundle: language.bundle, comment: "Third hint, on the block; one line")
    }

    /// With the first question.
    static func hintQuestion(language: DisplayLanguage = .app) -> String {
        String(localized: "It decides when the weight goes up.", table: "Workout", bundle: language.bundle, comment: "Why the question after a set is asked; one line on the clock")
    }

    static func hintClock(language: DisplayLanguage = .app) -> String {
        String(localized: "Tap the clock to change the rest.", table: "Workout", bundle: language.bundle, comment: "Page How it works, fourth drawing")
    }

    static func closeHints(language: DisplayLanguage = .app) -> String {
        String(localized: "No more hints", table: "Workout", bundle: language.bundle, comment: "VoiceOver: the cross of a hint; no other hint comes after it")
    }

    static func howItWorks(language: DisplayLanguage = .app) -> String {
        String(localized: "How it works", table: "Workout", bundle: language.bundle, comment: "Row in Settings and title of the page with four drawings")
    }

    static func showHintsAgain(language: DisplayLanguage = .app) -> String {
        String(localized: "Show the hints again", table: "Workout", bundle: language.bundle, comment: "Button on the page How it works")
    }
}

// MARK: - VoiceOver

extension WorkoutText {
    /// The dial: "Done, set 2, 42.5 kilograms". `weight`: as it is spoken, `nil` without one.
    static func spokenDone(set number: Int?, weight: String?, language: DisplayLanguage = .app) -> String {
        let bundle = language.bundle
        let done = number.map { String(localized: "Done, set \($0)", table: "Workout", bundle: bundle, locale: language.locale, comment: "VoiceOver: the dial; a double tap saves this set") }
            ?? String(localized: "Done, warm-up", table: "Workout", bundle: bundle, comment: "VoiceOver: the dial; a double tap saves the warm-up")
        return joined([done, weight].compactMap(\.self))
    }

    /// The value of a dial that was moved: "12 reps, planned 10".
    static func spokenReps(_ reps: Int, planned: Int?, language: DisplayLanguage = .app) -> String {
        let count = RepsText.spoken(reps, language: language)
        guard let planned, planned != reps else { return count }
        return String(localized: "\(count), planned \(planned)", table: "Workout", bundle: language.bundle, locale: language.locale, comment: "VoiceOver: the number in the dial and the one of the plan: 12 reps, planned 10")
    }

    /// The printed number: "Reps you did, set 2".
    static func spokenPrinted(set number: Int?, language: DisplayLanguage = .app) -> String {
        guard let number else { return String(localized: "Reps you did, warm-up", table: "Workout", bundle: language.bundle, comment: "VoiceOver: the printed number in the rest") }
        return String(localized: "Reps you did, set \(number)", table: "Workout", bundle: language.bundle, locale: language.locale, comment: "VoiceOver: the printed number in the rest")
    }

    /// "10 reps, new best".
    static func spokenPrintedValue(_ reps: Int, isBest: Bool, language: DisplayLanguage = .app) -> String {
        let count = RepsText.spoken(reps, language: language)
        return isBest ? String(localized: "\(count), new best", table: "Workout", bundle: language.bundle, comment: "VoiceOver: the value of the printed number") : count
    }

    static func rest(language: DisplayLanguage = .app) -> String {
        String(localized: "Rest", table: "Workout", bundle: language.bundle, comment: "VoiceOver: the clock")
    }

    static func weight(language: DisplayLanguage = .app) -> String {
        String(localized: "Weight", table: "Workout", bundle: language.bundle, comment: "VoiceOver: the weight that is lifted")
    }

    static func lessWeight(language: DisplayLanguage = .app) -> String {
        String(localized: "Less weight", table: "Workout", bundle: language.bundle, comment: "VoiceOver: the minus beside the weight")
    }

    static func moreWeight(language: DisplayLanguage = .app) -> String {
        String(localized: "More weight", table: "Workout", bundle: language.bundle, comment: "VoiceOver: the plus beside the weight")
    }

    /// The marks: "2 of 3 sets done".
    static func marks(done: Int, of all: Int, language: DisplayLanguage = .app) -> String {
        String(localized: "\(done) of \(all) sets done", table: "Workout", bundle: language.bundle, locale: language.locale, comment: "VoiceOver: the marks of the sets of an exercise")
    }

    /// The name at the top: "Chest Press Machine, exercise 2 of 7".
    static func exercise(_ name: String, number: Int, of all: Int, language: DisplayLanguage = .app) -> String {
        String(localized: "\(LTR.isolate(name)), exercise \(number) of \(all)", table: "Workout", bundle: language.bundle, locale: language.locale, comment: "VoiceOver: the name at the top of the workout")
    }

    static func nextExerciseAction(language: DisplayLanguage = .app) -> String {
        String(localized: "Next exercise", table: "Workout", bundle: language.bundle, comment: "VoiceOver: an action of the name at the top")
    }

    static func previousExerciseAction(language: DisplayLanguage = .app) -> String {
        String(localized: "Previous exercise", table: "Workout", bundle: language.bundle, comment: "VoiceOver: an action of the name at the top")
    }

    /// "Set 2 saved, 10 reps. Rest 2 minutes 30 seconds."
    static func saved(set number: Int?, reps: Int, rest: TimeInterval?, language: DisplayLanguage = .app) -> String {
        let bundle = language.bundle, count = RepsText.spoken(reps, language: language)
        let saved = number.map { String(localized: "Set \($0) saved, \(count).", table: "Workout", bundle: bundle, locale: language.locale, comment: "VoiceOver: announced after a set was saved; the repetitions follow") }
            ?? String(localized: "Warm-up saved, \(count).", table: "Workout", bundle: bundle, comment: "VoiceOver: announced after a warm-up was saved; the repetitions follow")
        guard let rest, rest > 0 else { return saved }
        let time = DurationText.spokenCountdown(rest, language: language)
        let pause = String(localized: "Rest \(time).", table: "Workout", bundle: bundle, comment: "VoiceOver: announced after a set was saved; the length of the rest in words")
        return "\(saved) \(pause)"
    }

    /// "Rest is over. Set 3, 42.5 kilograms, 10 reps."
    static func restIsOver(next number: Int?, weight: String?, reps: Int?, language: DisplayLanguage = .app) -> String {
        let set = WorkoutWords.setName(number: number, language: language)
        return "\(restIsOver(language: language)). \(joined([set, weight, reps.map { RepsText.spoken($0, language: language) }].compactMap(\.self)))."
    }

    /// "Lat Pulldown moved up to second place"; `place` counts from 1.
    static func movedUp(_ name: String, to place: Int, language: DisplayLanguage = .app) -> String {
        let name = LTR.isolate(name), bundle = language.bundle
        switch place {
        case 1: return String(localized: "\(name) moved up to first place", table: "Workout", bundle: bundle, comment: "VoiceOver: the exercise was begun early and now stands first in the list")
        case 2: return String(localized: "\(name) moved up to second place", table: "Workout", bundle: bundle, comment: "VoiceOver: the exercise was begun early and now stands second in the list")
        case 3: return String(localized: "\(name) moved up to third place", table: "Workout", bundle: bundle, comment: "VoiceOver: the exercise was begun early and now stands third in the list")
        default: return String(localized: "\(name) moved up to place \(place)", table: "Workout", bundle: bundle, locale: language.locale, comment: "VoiceOver: the exercise was begun early and now stands at this place in the list")
        }
    }

    private static func joined(_ parts: [String]) -> String { parts.joined(separator: ", ") }
}
