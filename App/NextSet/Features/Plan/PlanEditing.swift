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

    /// The line under a workout's name in the plan: "Sunday · 6 exercises".
    static func daySubtitle(_ day: PlanDayRecord, language: DisplayLanguage = .app) -> String {
        "\(weekday(day.weekday, language: language)) · \(exerciseCount(day.items.count, language: language))"
    }

    /// The line under an exercise's name in a workout: "3 sets · 8–12 reps · Rest 1:30", with the
    /// values that apply (the item's override, else the exercise's own). Without the exercise only the
    /// sets are known.
    static func itemSummary(
        _ item: PlanItemRecord,
        exercise: ExerciseRecord?,
        language: DisplayLanguage = .app
    ) -> String {
        let sets = setCount(item.plannedSets, language: language)
        guard let exercise else { return sets }
        let reps = RepsText.target(low: item.repMin(for: exercise), high: item.repMax(for: exercise), language: language)
        return "\(sets) · \(reps) · \(rest(item.restSeconds(for: exercise), language: language))"
    }

    /// What VoiceOver says for an exercise of a workout: "3 sets, 8 to 12 reps, Rest 1 minute, 30 seconds".
    static func spokenItemSummary(
        _ item: PlanItemRecord,
        exercise: ExerciseRecord?,
        language: DisplayLanguage = .app
    ) -> String {
        let sets = setCount(item.plannedSets, language: language)
        guard let exercise else { return sets }
        let reps = RepsText.spokenTarget(low: item.repMin(for: exercise), high: item.repMax(for: exercise), language: language)
        let pause = DurationText.spokenCountdown(TimeInterval(item.restSeconds(for: exercise)), language: language)
        let rest = String(localized: "Rest \(pause)", bundle: language.bundle, locale: language.locale)
        return "\(sets), \(reps), \(rest)"
    }

    /// "Rest 1:30".
    static func rest(_ seconds: Int, language: DisplayLanguage = .app) -> String {
        let clock = DurationText.clock(TimeInterval(seconds))
        return String(localized: "Rest \(clock)", bundle: language.bundle, locale: language.locale)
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
        case 8: return String(localized: "Grey", bundle: bundle)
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
