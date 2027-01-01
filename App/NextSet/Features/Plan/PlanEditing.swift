import Foundation
import LiftCore
import LiftData

/// The rules of the plan editor that are more than one store call: the order of a week, copies of a
/// workout or a plan, the example workouts for an empty plan, and the values the steppers offer.
///
/// Everything is written through ``PlanStore``, so every step is saved at once and a past or open
/// workout is never touched (a workout copies what it needs when it starts).
enum PlanEditing {
    // MARK: Limits of the steppers

    /// Planned working sets of one exercise.
    static let plannedSetsRange = 1...20
    /// Either end of a rep range.
    static let repsRange = 1...100
    /// Rest between sets, in seconds: none up to 15 minutes.
    static let restSecondsRange = 0...900
    /// One tap on a rest stepper, in seconds.
    static let restSecondsStep = 15

    // MARK: Week order

    /// The workouts of a plan sorted by weekday, starting at the first day of the week; workouts for
    /// "any day" come last. Workouts on the same weekday keep the order they have.
    /// - Parameters:
    ///   - days: The workouts in plan order (`PlanRecord.orderedDays`).
    ///   - firstWeekday: 1 (Sunday) … 7 (Saturday): `SharedSettings.firstWeekday`.
    /// - Returns: The ids in week order, for `PlanStore.reorderDays(inPlan:order:)`.
    static func weekOrder(of days: [PlanDayRecord], firstWeekday: Int) -> [UUID] {
        let ordered = DateText.orderedWeekdays(firstWeekday: firstWeekday)
        func position(_ day: PlanDayRecord) -> Int {
            guard let weekday = day.weekday, let index = ordered.firstIndex(of: weekday) else { return ordered.count }
            return index
        }
        return days.enumerated()
            .sorted { lhs, rhs in
                let left = position(lhs.element)
                let right = position(rhs.element)
                return left != right ? left < right : lhs.offset < rhs.offset
            }
            .map { $0.element.id }
    }

    /// `true` when the workouts already are in week order (see ``weekOrder(of:firstWeekday:)``).
    static func isInWeekOrder(_ days: [PlanDayRecord], firstWeekday: Int) -> Bool {
        weekOrder(of: days, firstWeekday: firstWeekday) == days.map(\.id)
    }

    // MARK: Automatic names

    /// New names and colours for the workouts that are still empty and still carry an automatic name
    /// ("Workout 2"), numbered and coloured in the order they stand in. Names the person gave, and workouts with
    /// exercises, are never touched.
    /// - Parameters:
    ///   - days: The workouts in week order.
    ///   - reserved: Workouts that are not in the plan but may come back (Undo): their names and colours stay free.
    static func renumbered(
        _ days: [PlanDayRecord], reserved: [PlanDayRecord] = [], language: DisplayLanguage = .app
    ) -> [(id: UUID, name: String, colorHex: String)] {
        let automatic = days.filter { $0.items.isEmpty && PlanText.isAutomaticWorkoutName($0.name) }
        let ids = Set(automatic.map(\.id))
        let others = days.filter { !ids.contains($0.id) } + reserved
        var names = others.map(\.name)
        var colors = others.map(\.colorHex)
        return automatic.map { day in
            let name = PlanText.newWorkoutName(taken: names, language: language)
            let colorHex = SeedData.nextPlateColor(avoiding: colors)
            names.append(name)
            colors.append(colorHex)
            return (day.id, name, colorHex)
        }
    }

    // MARK: Moving one row

    /// The order of `ids` after the entry `id` moved one place up (`offset` -1) or down (+1).
    /// - Returns: `nil` when the entry is not in the list or is already at that end.
    static func order(of ids: [UUID], moving id: UUID, by offset: Int) -> [UUID]? {
        guard let index = ids.firstIndex(of: id) else { return nil }
        let target = index + offset
        guard ids.indices.contains(target), target != index else { return nil }
        var result = ids
        result.swapAt(index, target)
        return result
    }

    // MARK: Copies

    /// Copies a workout of a plan: the same exercises with their planned sets, overrides and superset
    /// groups, under a new name, placed right after the original. The copy is for "any day" and takes
    /// the next unused plate colour, so the week does not change until the user gives it a weekday.
    /// - Parameters:
    ///   - dayID: The workout to copy.
    ///   - name: The name of the copy.
    ///   - plans: The plan store.
    ///   - knownExercises: The ids of the exercises in the library; an item whose exercise is gone is
    ///     not copied.
    ///   - now: The time of the change.
    ///   - newID: Makes the ids of the new records; tests pass fixed ones.
    /// - Returns: The copy as stored.
    @MainActor
    @discardableResult
    static func duplicateDay(
        _ dayID: UUID,
        named name: String,
        in plans: PlanStore,
        knownExercises: Set<UUID>,
        now: Date,
        newID: () -> UUID = { UUID() }
    ) throws(StoreError) -> PlanDayRecord {
        let allPlans = try plans.plans()
        var found: (plan: PlanRecord, day: PlanDayRecord)?
        for plan in allPlans {
            if let day = plan.days.first(where: { $0.id == dayID }) {
                found = (plan, day)
                break
            }
        }
        guard let found else { throw StoreError.notFound(.planDay, dayID) }

        let copy = try plans.addDay(toPlan: found.plan.id, name: name, weekday: nil, colorHex: nil, now: now, id: newID())
        try copyItems(of: found.day, toDay: copy.id, in: plans, knownExercises: knownExercises, now: now, newID: newID)

        var order = found.plan.orderedDays.map(\.id)
        if let index = order.firstIndex(of: dayID) {
            order.insert(copy.id, at: index + 1)
            try plans.reorderDays(inPlan: found.plan.id, order: order, now: now)
        }
        guard let stored = try plans.planDay(id: copy.id) else { throw StoreError.notFound(.planDay, copy.id) }
        return stored
    }

    /// Copies a plan with all its workouts (names, weekdays, colours, exercises, overrides) and its
    /// training block under a new name. The copy is not active.
    /// - Returns: The copy as stored.
    @MainActor
    @discardableResult
    static func duplicatePlan(
        _ planID: UUID,
        named name: String,
        in plans: PlanStore,
        knownExercises: Set<UUID>,
        now: Date,
        newID: () -> UUID = { UUID() }
    ) throws(StoreError) -> PlanRecord {
        guard let source = try plans.plan(id: planID) else { throw StoreError.notFound(.plan, planID) }
        let copy = try plans.createPlan(name: name, activate: false, now: now, id: newID())
        for day in source.orderedDays {
            let newDay = try plans.addDay(
                toPlan: copy.id,
                name: day.name,
                weekday: validWeekday(day.weekday),
                colorHex: day.colorHex,
                now: now,
                id: newID()
            )
            try copyItems(of: day, toDay: newDay.id, in: plans, knownExercises: knownExercises, now: now, newID: newID)
        }
        if source.blockStartDate != nil || source.blockLengthWeeks != nil || source.deloadEveryWeeks != nil {
            try plans.setBlock(
                ofPlan: copy.id,
                startDate: source.blockStartDate,
                lengthWeeks: source.blockLengthWeeks,
                deloadEveryWeeks: source.deloadEveryWeeks,
                now: now
            )
        }
        guard let stored = try plans.plan(id: copy.id) else { throw StoreError.notFound(.plan, copy.id) }
        return stored
    }

    /// Adds the four workouts of the example Upper/Lower plan (LiftCore `SeedData.examplePlan`) to a
    /// plan, as new records of their own: names, weekdays, colours, exercises and planned sets.
    /// - Returns: The plan as stored afterwards.
    @MainActor
    @discardableResult
    static func addExampleWorkouts(
        toPlan planID: UUID,
        in plans: PlanStore,
        knownExercises: Set<UUID>,
        now: Date,
        newID: () -> UUID = { UUID() }
    ) throws(StoreError) -> PlanRecord {
        for day in SeedData.examplePlan().orderedDays {
            let newDay = try plans.addDay(
                toPlan: planID,
                name: day.name,
                weekday: validWeekday(day.weekday),
                colorHex: day.colorHex,
                now: now,
                id: newID()
            )
            try copyItems(of: day, toDay: newDay.id, in: plans, knownExercises: knownExercises, now: now, newID: newID)
        }
        guard let stored = try plans.plan(id: planID) else { throw StoreError.notFound(.plan, planID) }
        return stored
    }

    /// Adds copies of the items of `source` to the workout `dayID`, in order.
    @MainActor
    private static func copyItems(
        of source: PlanDayRecord,
        toDay dayID: UUID,
        in plans: PlanStore,
        knownExercises: Set<UUID>,
        now: Date,
        newID: () -> UUID
    ) throws(StoreError) {
        for item in source.orderedItems where knownExercises.contains(item.exerciseID) {
            let added = try plans.addItem(
                toDay: dayID,
                exerciseID: item.exerciseID,
                plannedSets: item.plannedSets,
                now: now,
                id: newID()
            )
            let hasExtras = item.repMinOverride != nil || item.repMaxOverride != nil
                || item.restSecondsOverride != nil || item.stepKgOverride != nil || item.supersetGroup != nil
            if hasExtras {
                try plans.updateItem(added.id, now: now) { copy in
                    copy.repMinOverride = item.repMinOverride
                    copy.repMaxOverride = item.repMaxOverride
                    copy.restSecondsOverride = item.restSecondsOverride
                    copy.stepKgOverride = item.stepKgOverride
                    copy.supersetGroup = item.supersetGroup
                }
            }
        }
    }

    /// A stored weekday when it is one of 1…7, else "any day" (`nil`): the store refuses other numbers.
    static func validWeekday(_ weekday: Int?) -> Int? {
        guard let weekday, (1...7).contains(weekday) else { return nil }
        return weekday
    }

    // MARK: Rest and colours

    /// The rest after `steps` taps on the stepper: the next multiple of 15 s up or down, inside the limits.
    static func restSeconds(_ seconds: Int, steps: Int) -> Int {
        let step = restSecondsStep
        let next = steps > 0 ? (seconds / step + 1) * step : ((seconds - 1) / step) * step
        return min(max(next, restSecondsRange.lowerBound), restSecondsRange.upperBound)
    }

    /// The names of the workouts of a plan by the colour they use (hex in capitals).
    /// - Parameter excluded: A workout that is left out: the one whose colour is being chosen.
    static func colorUsage(in plan: PlanRecord, except excluded: UUID?) -> [String: [String]] {
        var usage: [String: [String]] = [:]
        for day in plan.orderedDays where day.id != excluded {
            usage[day.colorHex.uppercased(), default: []].append(day.name)
        }
        return usage
    }

    // MARK: Weight steps

    /// The weight steps the stepper offers, in the display unit, ascending.
    static func stepOptions(in unit: WeightUnit) -> [Double] {
        switch unit {
        case .kg: [0.25, 0.5, 1, 1.25, 2, 2.5, 5, 10, 20]
        case .lb: [0.5, 1, 2.5, 5, 10, 20]
        }
    }

    /// The next larger weight step the stepper offers.
    /// - Parameters:
    ///   - kilograms: The step in use, in kg as stored.
    ///   - unit: The display unit.
    /// - Returns: The step to store, in kg; `nil` when there is no larger one.
    static func stepKg(above kilograms: Double, in unit: WeightUnit) -> Double? {
        let shown = WeightSteps.displayStep(stepKg: kilograms, unit: unit)
        guard let option = stepOptions(in: unit).first(where: { $0 > shown + 0.0001 }) else { return nil }
        return Units.kilograms(fromDisplayValue: option, in: unit)
    }

    /// The next smaller weight step the stepper offers.
    /// - Returns: The step to store, in kg; `nil` when there is no smaller one.
    static func stepKg(below kilograms: Double, in unit: WeightUnit) -> Double? {
        let shown = WeightSteps.displayStep(stepKg: kilograms, unit: unit)
        guard let option = stepOptions(in: unit).last(where: { $0 < shown - 0.0001 }) else { return nil }
        return Units.kilograms(fromDisplayValue: option, in: unit)
    }
}

/// The texts of the plan editor that are composed from values. Pass a ``DisplayLanguage`` in tests.
enum PlanText {
    /// "Sunday", or "Any day" for a workout without a weekday (or with a number outside 1…7).
    static func weekday(_ weekday: Int?, language: DisplayLanguage = .app) -> String {
        guard let weekday = PlanEditing.validWeekday(weekday) else {
            return String(localized: "Any day", bundle: language.bundle)
        }
        return DateText.weekdayName(weekday, style: .full, language: language)
    }

    /// "6 exercises", "1 exercise", "No exercises".
    static func exerciseCount(_ count: Int, language: DisplayLanguage = .app) -> String {
        switch count {
        case ...0: String(localized: "No exercises", bundle: language.bundle)
        case 1: String(localized: "1 exercise", bundle: language.bundle)
        default: String(localized: "\(count) exercises", bundle: language.bundle, locale: language.locale)
        }
    }

    /// "4 workouts", "1 workout", "No workouts".
    static func workoutCount(_ count: Int, language: DisplayLanguage = .app) -> String {
        switch count {
        case ...0: String(localized: "No workouts", bundle: language.bundle)
        case 1: String(localized: "1 workout", bundle: language.bundle)
        default: String(localized: "\(count) workouts", bundle: language.bundle, locale: language.locale)
        }
    }

    /// "3 sets", "1 set".
    static func setCount(_ count: Int, language: DisplayLanguage = .app) -> String {
        if count == 1 {
            return String(localized: "1 set", bundle: language.bundle)
        }
        return String(localized: "\(count) sets", bundle: language.bundle, locale: language.locale)
    }

    /// "Every Wednesday", or "Any day".
    static func everyWeekday(_ weekday: Int?, language: DisplayLanguage = .app) -> String {
        guard PlanEditing.validWeekday(weekday) != nil else { return self.weekday(nil, language: language) }
        let name = self.weekday(weekday, language: language)
        return withoutDirectionMarks(String(localized: "Every \(name)", bundle: language.bundle, locale: language.locale))
    }

    /// One letter for a weekday, as the calendar of the language writes it: "S", "M" …; 1 is Sunday.
    static func weekdayLetter(_ weekday: Int, language: DisplayLanguage = .app) -> String {
        var calendar = Calendar(identifier: .gregorian)
        calendar.locale = language.locale
        let symbols = calendar.veryShortStandaloneWeekdaySymbols
        return symbols.indices.contains(weekday - 1) ? symbols[weekday - 1] : ""
    }

    /// "Upper/Lower. Four workouts, three days off." The days off are left out when a workout has no weekday: then
    /// they are not known.
    static func weekSentence(of plan: PlanRecord, language: DisplayLanguage = .app) -> String {
        let workouts = workoutsInWords(plan.days.count, language: language)
        let weekdays = plan.days.compactMap { PlanEditing.validWeekday($0.weekday) }
        let name = plan.name
        let text: String
        if weekdays.count == plan.days.count {
            let off = daysOffInWords(7 - Set(weekdays).count, language: language)
            text = String(localized: "\(name). \(workouts), \(off).", bundle: language.bundle, locale: language.locale)
        } else {
            text = String(localized: "\(name). \(workouts).", bundle: language.bundle, locale: language.locale)
        }
        // A Hebrew sentence that starts with an English name still reads from the right (drawing 85).
        let mark = language.isRightToLeft ? "\u{200F}" : ""
        return mark + withoutDirectionMarks(text)
    }

    static func workoutsInWords(_ count: Int, language: DisplayLanguage = .app) -> String {
        let bundle = language.bundle
        switch count {
        case 1: return String(localized: "One workout", bundle: bundle)
        case 2: return String(localized: "Two workouts", bundle: bundle)
        case 3: return String(localized: "Three workouts", bundle: bundle)
        case 4: return String(localized: "Four workouts", bundle: bundle)
        case 5: return String(localized: "Five workouts", bundle: bundle)
        case 6: return String(localized: "Six workouts", bundle: bundle)
        case 7: return String(localized: "Seven workouts", bundle: bundle)
        default: return workoutCount(count, language: language)
        }
    }

    static func daysOffInWords(_ count: Int, language: DisplayLanguage = .app) -> String {
        let bundle = language.bundle
        switch count {
        case ...0: return String(localized: "no days off", bundle: bundle)
        case 1: return String(localized: "one day off", bundle: bundle)
        case 2: return String(localized: "two days off", bundle: bundle)
        case 3: return String(localized: "three days off", bundle: bundle)
        case 4: return String(localized: "four days off", bundle: bundle)
        case 5: return String(localized: "five days off", bundle: bundle)
        default: return String(localized: "six days off", bundle: bundle)
        }
    }

    /// "16 sets, about 45 minutes"; "No exercises" for an empty workout.
    static func daySummary(_ day: PlanDayRecord, minutes: Int, language: DisplayLanguage = .app) -> String {
        let count = day.items.reduce(0) { $0 + $1.plannedSets }
        guard count > 0 else { return exerciseCount(0, language: language) }
        let sets = setCount(count, language: language)
        return withoutDirectionMarks(
            String(localized: "\(sets), about \(minutes) minutes", bundle: language.bundle, locale: language.locale)
        )
    }

    /// The line of a workout while a plan is built: "Sunday, no exercises yet".
    static func builderLine(_ day: PlanDayRecord, language: DisplayLanguage = .app) -> String {
        let when = weekday(day.weekday, language: language)
        guard day.items.isEmpty else {
            return "\(when), \(exerciseCount(day.items.count, language: language))"
        }
        return withoutDirectionMarks(String(localized: "\(when), no exercises yet", bundle: language.bundle, locale: language.locale))
    }

    /// The name of an exercise of a workout; a text when it no longer exists.
    static func name(of exercise: ExerciseRecord?, language: DisplayLanguage = .app) -> String {
        exercise?.name ?? String(localized: "Exercise not found", bundle: language.bundle)
    }

    /// When the weight goes up, in one sentence: "When you do 12 in every set with 2 to spare, the app adds 2.5 kg
    /// and starts again from 10." With help from the machine the help goes down instead; with one rep number there is
    /// nothing to start again from.
    ///
    /// It says what `ProgressionEngine` does: every planned set at the top of the range, and never less than
    /// ``ProgressionEngine/minimumRIRForIncrease`` reps to spare.
    /// - Returns: `nil` without a known step above zero.
    static func weightRule(
        fewest: Int, most: Int, stepKg: Double, loadType: LoadType, unit: WeightUnit, language: DisplayLanguage = .app
    ) -> String? {
        guard stepKg.isFinite, stepKg > 0 else { return nil }
        let bundle = language.bundle
        let locale = language.locale
        let top = LTR.isolate(String(most))
        let bottom = LTR.isolate(String(fewest))
        let spare = LTR.isolate(String(Int(ProgressionEngine.minimumRIRForIncrease)))
        let step = unit.measure(
            WeightFormat.number(kilograms: WeightSteps.stepKg(stepKg, unit: unit), in: unit), in: language
        )
        switch (loadType == .assistance, fewest < most) {
        case (false, true):
            return String(
                localized: "When you do \(top) in every set with \(spare) to spare, the app adds \(step) and starts again from \(bottom).",
                bundle: bundle, locale: locale
            )
        case (false, false):
            return String(
                localized: "When you do \(top) in every set with \(spare) to spare, the app adds \(step).",
                bundle: bundle, locale: locale
            )
        case (true, true):
            return String(
                localized: "When you do \(top) in every set with \(spare) to spare, the app takes away \(step) of help and starts again from \(bottom).",
                bundle: bundle, locale: locale
            )
        case (true, false):
            return String(
                localized: "When you do \(top) in every set with \(spare) to spare, the app takes away \(step) of help.",
                bundle: bundle, locale: locale
            )
        }
    }

    /// "3 sets of 12–15", with the values that apply (the item's own, else the exercise's). Without the exercise only
    /// the sets are known.
    static func setsOfReps(_ item: PlanItemRecord, exercise: ExerciseRecord?, language: DisplayLanguage = .app) -> String {
        let sets = setCount(item.plannedSets, language: language)
        guard let exercise else { return sets }
        let reps = LTR.isolate(Formatting.repRange(item.repMin(for: exercise), item.repMax(for: exercise)))
        return String(localized: "\(sets) of \(reps)", bundle: language.bundle, locale: language.locale)
    }

    /// The name of a new workout: "Workout 1", with the first number no other workout has.
    static func newWorkoutName(taken: [String], language: DisplayLanguage = .app) -> String {
        let used = Set(taken.map { withoutDirectionMarks($0) })
        var number = 1
        while true {
            let name = withoutDirectionMarks(String(localized: "Workout \(number)", bundle: language.bundle, locale: language.locale))
            if !used.contains(name) || number > 999 { return name }
            number += 1
        }
    }

    /// Whether `name` is one ``newWorkoutName(taken:language:)`` gives, in either language: "Workout 3", "אימון 3".
    static func isAutomaticWorkoutName(_ name: String) -> Bool {
        let plain = withoutDirectionMarks(name)
        guard let number = plain.split(separator: " ").last.flatMap({ Int($0) }), number > 0 else { return false }
        return [DisplayLanguage.english, .hebrew].contains { language in
            let automatic = String(localized: "Workout \(number)", bundle: language.bundle, locale: language.locale)
            return withoutDirectionMarks(automatic) == plain
        }
    }

    /// `name` with its last number tied to the word before it, for a button: "Workout\u{00A0}1" never leaves the
    /// number alone on a line.
    static func unbroken(_ name: String) -> String {
        name.replacing(#/ (?=\d+\p{Cf}*$)/#, with: "\u{00A0}")
    }

    /// The name for a copy: "Upper A copy"; "Upper A copy 2" when that name is taken, and so on.
    ///
    /// The result is stored as a name, so it holds no invisible direction marks: Foundation wraps an
    /// interpolated name in Unicode isolates when its direction differs from the language's (an
    /// English name in a Hebrew sentence), and those are taken out again.
    /// - Parameters:
    ///   - name: The name of the original.
    ///   - taken: The names in use next to it (letter case ignored).
    static func copyName(of name: String, taken: [String], language: DisplayLanguage = .app) -> String {
        let used = Set(taken.map { withoutDirectionMarks($0).lowercased() })
        let first = withoutDirectionMarks(
            String(localized: "\(name) copy", bundle: language.bundle, locale: language.locale)
        )
        guard used.contains(first.lowercased()) else { return first }
        for number in 2...999 {
            let candidate = withoutDirectionMarks(
                String(localized: "\(name) copy \(number)", bundle: language.bundle, locale: language.locale)
            )
            if !used.contains(candidate.lowercased()) {
                return candidate
            }
        }
        return first
    }

    /// `text` without the Unicode direction isolates (U+2066 … U+2069) a formatter may have added.
    static func withoutDirectionMarks(_ text: String) -> String {
        String(String.UnicodeScalarView(text.unicodeScalars.filter { !(0x2066...0x2069).contains($0.value) }))
    }

    /// The name of a plate colour of the palette: "Red", "Teal". "Other colour" for a colour that is
    /// not in the palette (a restored backup may hold one).
    static func colorName(hex: String, language: DisplayLanguage = .app) -> String {
        let bundle = language.bundle
        let normalized = hex.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
        guard let index = SeedData.defaultPlateColors.firstIndex(of: normalized) else {
            return String(localized: "Other colour", bundle: bundle)
        }
        switch index {
        case 0: return String(localized: "Red", bundle: bundle)
        case 1: return String(localized: "Blue", bundle: bundle)
        case 2: return String(localized: "Yellow", bundle: bundle)
        case 3: return String(localized: "Green", bundle: bundle)
        case 4: return String(localized: "Purple", bundle: bundle)
        case 5: return String(localized: "Orange", bundle: bundle)
        case 6: return String(localized: "Teal", bundle: bundle)
        case 7: return String(localized: "Pink", bundle: bundle)
        case 8: return String(localized: "Slate", bundle: bundle)
        case 9: return String(localized: "Brown", bundle: bundle)
        default: return String(localized: "Other colour", bundle: bundle)
        }
    }

    /// A short, language-independent word for a palette colour, for accessibility identifiers:
    /// `red`, `blue` …; `other` for a colour outside the palette.
    static func colorSlug(hex: String) -> String {
        let slugs = ["red", "blue", "yellow", "green", "purple", "orange", "teal", "pink", "grey", "brown"]
        let normalized = hex.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
        guard let index = SeedData.defaultPlateColors.firstIndex(of: normalized), slugs.indices.contains(index) else {
            return "other"
        }
        return slugs[index]
    }

    /// A weight step with its unit, left to right: "2.5 kg", "5 lb".
    static func step(_ kilograms: Double, unit: WeightUnit) -> String {
        WeightDisplay.text(WeightSteps.stepKg(kilograms, unit: unit), unit: unit)
    }
}
