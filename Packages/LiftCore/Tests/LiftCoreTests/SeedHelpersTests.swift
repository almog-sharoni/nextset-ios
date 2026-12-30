import Foundation
import Testing
@testable import LiftCore

@Suite("Seed: lookups, factories and plate colours")
struct SeedHelpersTests {

    // MARK: Lookup by identifier

    @Test("exercise(id:) returns the seeded record for every seeded identifier")
    func exerciseByID() throws {
        let library = SeedData.exerciseLibrary(updatedAt: Fixed.now)
        for expected in library {
            let found = try #require(SeedData.exercise(id: expected.id, updatedAt: Fixed.now))
            #expect(found == expected)
        }
    }

    @Test("exercise(id:) uses the given updatedAt")
    func exerciseByIDUpdatedAt() {
        let found = SeedData.exercise(id: SeedData.ExerciseID.hammerCurl, updatedAt: Fixed.time(42))
        #expect(found?.updatedAt == Fixed.time(42))
        #expect(found?.name == "Hammer Curl")
    }

    @Test("an unknown identifier is not a seeded exercise")
    func unknownIdentifier() {
        #expect(SeedData.exercise(id: Fixed.uuid(1), updatedAt: Fixed.now) == nil)
        #expect(SeedData.exerciseName(id: Fixed.uuid(1)) == nil)
        #expect(!SeedData.isSeededExercise(id: Fixed.uuid(1)))
        #expect(!SeedData.isSeededExercise(id: SeedData.PlanID.examplePlan))
        #expect(!SeedData.isSeededExercise(id: SeedData.PlanID.upperA))
    }

    @Test("isSeededExercise is true for all 36 and exerciseName gives the spec name")
    func seededIdentifiers() {
        for row in SeedSpec.all {
            let id = UUID(uuidString: row.uuidString)!
            #expect(SeedData.isSeededExercise(id: id))
            #expect(SeedData.exerciseName(id: id) == row.name)
        }
    }

    // MARK: Lookup by name

    @Test("exerciseID(named:) finds every seeded name", arguments: SeedSpec.all)
    func exerciseIDByName(_ row: SeedSpec.Row) {
        #expect(SeedData.exerciseID(named: row.name) == UUID(uuidString: row.uuidString))
    }

    @Test("name lookup ignores letter case and extra white space")
    func nameLookupIsForgiving() {
        let id = SeedData.ExerciseID.chestPressMachine
        #expect(SeedData.exerciseID(named: "chest press machine") == id)
        #expect(SeedData.exerciseID(named: "CHEST PRESS MACHINE") == id)
        #expect(SeedData.exerciseID(named: "  Chest   Press\tMachine \n") == id)
        #expect(SeedData.exerciseID(named: "triceps pushdown (BAR)") == SeedData.ExerciseID.tricepsPushdownBar)
        #expect(SeedData.exerciseID(named: "calf raises on the Leg Press") == SeedData.ExerciseID.calfRaisesOnLegPress)
        #expect(SeedData.exerciseID(named: "45\u{00B0} incline leg press") == SeedData.ExerciseID.inclineLegPress45)
    }

    @Test("the plan table's short names resolve to the machines")
    func aliases() {
        #expect(SeedData.exerciseNameAliases == [
            "Chest Press": "Chest Press Machine",
            "Incline Chest Press": "Incline Chest Press Machine",
        ])
        #expect(SeedData.exerciseID(named: "Chest Press") == SeedData.ExerciseID.chestPressMachine)
        #expect(SeedData.exerciseID(named: "incline chest press") == SeedData.ExerciseID.inclineChestPressMachine)
        #expect(SeedData.exercise(named: "Chest Press", updatedAt: Fixed.now)?.name == "Chest Press Machine")
    }

    @Test("an alias never hides a real exercise name")
    func aliasesDoNotShadow() {
        let names = Set(SeedData.exerciseNames.map(SeedData.normalizedName))
        for (alias, target) in SeedData.exerciseNameAliases {
            #expect(!names.contains(SeedData.normalizedName(alias)))
            #expect(names.contains(SeedData.normalizedName(target)))
        }
    }

    @Test("unknown, partial and empty names find nothing")
    func unknownNames() {
        #expect(SeedData.exerciseID(named: "") == nil)
        #expect(SeedData.exerciseID(named: "   ") == nil)
        #expect(SeedData.exerciseID(named: "Deadlift") == nil)
        #expect(SeedData.exerciseID(named: "Hip Abduction") == nil)
        #expect(SeedData.exerciseID(named: "Leg") == nil)
        #expect(SeedData.exerciseID(named: "Incline Leg Press") == nil)
        #expect(SeedData.exerciseID(named: "Reverse Crunch (lying on the floor)") == nil)
        #expect(SeedData.exercise(named: "Bench Press", updatedAt: Fixed.now) == nil)
    }

    @Test("\"Leg Press\" finds the regular machine, not the 45\u{00B0} one")
    func legPressLookup() {
        #expect(SeedData.exerciseID(named: "Leg Press") == SeedData.ExerciseID.legPress)
        #expect(SeedData.exerciseID(named: "leg press") != SeedData.ExerciseID.inclineLegPress45)
    }

    @Test("exercise(named:) returns the full record with the given date")
    func exerciseByName() throws {
        let found = try #require(SeedData.exercise(named: "assisted pull-up", updatedAt: Fixed.time(9)))
        #expect(found.id == SeedData.ExerciseID.assistedPullUp)
        #expect(found.name == "Assisted Pull-up")
        #expect(found.loadType == .assistance)
        #expect(found.updatedAt == Fixed.time(9))
    }

    @Test("normalizedName lower-cases, trims and collapses white space")
    func normalizedName() {
        #expect(SeedData.normalizedName("  One-Arm   DB Row ") == "one-arm db row")
        #expect(SeedData.normalizedName("") == "")
        #expect(SeedData.normalizedName("\t\n") == "")
        #expect(SeedData.normalizedName("Leg\u{00A0}Press") == "leg press")
    }

    // MARK: Never suggested

    @Test("deadlifts and hip abduction or adduction machines are recognised by name", arguments: [
        "Deadlift", "deadlift", "Romanian Deadlift", "Dead Lift", "Stiff-Leg Dead-lift", "DEADLIFTS",
        "Hip Abduction", "Hip Adduction", "hip abduction machine", "Hip Adduction Machine",
        "Abductor", "Adductor Machine", "Seated Hip Abductor",
        // Other ways to write the same names.
        "Dead_lift", "Dead\u{2013}lift", "Dead\u{2011}Lift", "Dead.Lift", "DEAD  LIFT", "Déadlift", "Ｄｅａｄｌｉｆｔ",
        "RDL", "Barbell RDL", "DB rdl (pause)", "SLDL", "Single-leg RDL",
        "Inner Thigh Machine", "Outer-thigh machine", "inner_thigh",
        "דדליפט", "דדליפט רומני", "מכונת אבדוקציה", "אדוקציה", "מרחיקים", "מקרבים במכונה", "הרחקת ירך", "קירוב ירך",
    ])
    func neverSuggested(_ name: String) {
        #expect(SeedData.isNeverSuggested(name: name))
    }

    @Test("ordinary exercise names are not flagged", arguments: [
        "Squat", "Leg Press", "Hip Thrust", "Glute Bridge", "Lat Pulldown", "Dead Hang", "Face Pull", "",
        // "rdl" and "sldl" count as whole words only; "abdominal" is not "abduct".
        "Hurdle Step", "Abdominal Crunch", "Thigh Curl", "Dead Bug", "Lift Off", "Girdle", "לחיצת חזה", "סקוואט",
    ])
    func notNeverSuggested(_ name: String) {
        #expect(!SeedData.isNeverSuggested(name: name))
    }

    @Test("the never-suggested fragments start with the three the spec names")
    func neverSuggestedFragments() {
        #expect(SeedData.neverSuggestedNameFragments.prefix(3) == ["deadlift", "abduct", "adduct"])
        #expect(SeedData.neverSuggestedNameFragments == [
            "deadlift", "abduct", "adduct", "innerthigh", "outerthigh",
            "דדליפט", "אבדוקציה", "אדוקציה", "מרחיקים", "מקרבים", "הרחקתיר", "קירוביר",
        ])
        #expect(SeedData.neverSuggestedWords == ["rdl", "sldl"])
        // Every fragment is already in the form names are compared in: folded letters, nothing else.
        for fragment in SeedData.neverSuggestedNameFragments + SeedData.neverSuggestedWords {
            #expect(fragment == fragment.lowercased())
            #expect(fragment.unicodeScalars.allSatisfy { CharacterSet.letters.contains($0) })
        }
    }

    @Test("every seeded exercise's switch agrees with the name rule")
    func theSeedSwitchAgreesWithTheNameRule() {
        for exercise in SeedData.exerciseLibrary() {
            #expect(exercise.neverSuggest == SeedData.isNeverSuggested(name: exercise.name), "\(exercise.name)")
            #expect(exercise.isNeverSuggested == exercise.neverSuggest, "\(exercise.name)")
        }
    }

    @Test("an exercise is never suggested by its switch or by its name, whichever says so")
    func neverSuggestedBySwitchOrName() {
        func exercise(_ name: String, neverSuggest: Bool) -> ExerciseRecord {
            ExerciseRecord(
                id: Fixed.uuid(1), name: name, muscleGroup: .back, equipment: .barbell, loadType: .total, repMin: 5,
                repMax: 8, stepKg: 5, restSeconds: 180, neverSuggest: neverSuggest, updatedAt: Fixed.now
            )
        }
        #expect(exercise("Deadlift", neverSuggest: false).isNeverSuggested)
        #expect(exercise("Deadlift", neverSuggest: true).isNeverSuggested)
        #expect(exercise("Barbell Row", neverSuggest: true).isNeverSuggested)
        #expect(!exercise("Barbell Row", neverSuggest: false).isNeverSuggested)
    }

    // MARK: Empty plan

    @Test("emptyPlan has the given name and identifier and no days")
    func emptyPlan() {
        let plan = SeedData.emptyPlan(id: Fixed.uuid(50), name: "התוכנית שלי", updatedAt: Fixed.now)
        #expect(plan.id == Fixed.uuid(50))
        #expect(plan.name == "התוכנית שלי")
        #expect(plan.days.isEmpty)
        #expect(plan.isActive == true)
        #expect(plan.sortOrder == 0)
        #expect(plan.blockStartDate == nil)
        #expect(plan.blockLengthWeeks == nil)
        #expect(plan.deloadEveryWeeks == nil)
        #expect(plan.updatedAt == Fixed.now)
    }

    @Test("emptyPlan can be inactive and placed after other plans")
    func emptyPlanOptions() {
        let plan = SeedData.emptyPlan(name: "Block 2", isActive: false, sortOrder: 4, updatedAt: Fixed.time(1))
        #expect(plan.isActive == false)
        #expect(plan.sortOrder == 4)
        #expect(plan.updatedAt == Fixed.time(1))
    }

    @Test("emptyPlan gets a fresh identifier each time, never the example plan's")
    func emptyPlanIdentifier() {
        let first = SeedData.emptyPlan(name: "A", updatedAt: Fixed.now)
        let second = SeedData.emptyPlan(name: "A", updatedAt: Fixed.now)
        #expect(first.id != second.id)
        #expect(!SeedData.isExamplePlan(id: first.id))
    }

    // MARK: New plan day

    @Test("the first day of an empty plan is red and sorted first")
    func newPlanDayFirst() {
        let day = SeedData.newPlanDay(id: Fixed.uuid(60), name: "Push", after: [], updatedAt: Fixed.now)
        #expect(day.id == Fixed.uuid(60))
        #expect(day.name == "Push")
        #expect(day.weekday == nil)
        #expect(day.colorHex == "#C8202F")
        #expect(day.sortOrder == 0)
        #expect(day.items.isEmpty)
        #expect(day.updatedAt == Fixed.now)
    }

    @Test("a fifth day after the example plan's four gets the first extra colour and sortOrder 4")
    func newPlanDayAfterExample() {
        let plan = SeedData.examplePlan(updatedAt: Fixed.now)
        let day = SeedData.newPlanDay(name: "Arms", weekday: 6, after: plan.days, updatedAt: Fixed.time(2))
        #expect(day.colorHex == SeedData.defaultPlateColors[4])
        #expect(!SeedData.examplePlanColors.contains(day.colorHex))
        #expect(day.sortOrder == 4)
        #expect(day.weekday == 6)
        #expect(day.updatedAt == Fixed.time(2))
    }

    @Test("newPlanDay sorts after the highest existing sortOrder, even with gaps")
    func newPlanDaySortOrderWithGaps() {
        let existing = [
            PlanDayRecord(name: "A", colorHex: "#1550C0", sortOrder: 7, updatedAt: Fixed.now),
            PlanDayRecord(name: "B", colorHex: "#C8202F", sortOrder: 2, updatedAt: Fixed.now),
        ]
        let day = SeedData.newPlanDay(name: "C", after: existing, updatedAt: Fixed.now)
        #expect(day.sortOrder == 8)
        #expect(day.colorHex == "#F4B400")
    }

    // MARK: Plate colours

    @Test("the palette starts with the spec's four colours and offers six more")
    func palette() {
        #expect(SeedData.defaultPlateColors.count == 10)
        #expect(Array(SeedData.defaultPlateColors.prefix(4)) == ["#C8202F", "#1550C0", "#F4B400", "#0B7A3E"])
        #expect(Array(SeedData.defaultPlateColors.suffix(6)) == [
            "#6F42C1", "#E8590C", "#0E8C8C", "#D6336C", "#495057", "#8B5E34",
        ])
    }

    @Test("palette colours are distinct")
    func paletteDistinct() {
        #expect(Set(SeedData.defaultPlateColors).count == SeedData.defaultPlateColors.count)
    }

    @Test("palette colours are written as #RRGGBB in upper case")
    func paletteFormat() {
        let hexDigits = Set("0123456789ABCDEF")
        for hex in SeedData.defaultPlateColors {
            #expect(hex.count == 7, "\(hex)")
            #expect(hex.first == "#", "\(hex)")
            #expect(hex.dropFirst().allSatisfy(hexDigits.contains), "\(hex)")
        }
    }

    @Test("plateColor(at:) walks the palette and wraps around")
    func plateColorAtIndex() {
        #expect(SeedData.plateColor(at: 0) == "#C8202F")
        #expect(SeedData.plateColor(at: 3) == "#0B7A3E")
        #expect(SeedData.plateColor(at: 4) == "#6F42C1")
        #expect(SeedData.plateColor(at: 9) == "#8B5E34")
        #expect(SeedData.plateColor(at: 10) == "#C8202F")
        #expect(SeedData.plateColor(at: 23) == "#0B7A3E")
        #expect(SeedData.plateColor(at: -5) == "#C8202F")
    }

    @Test("nextPlateColor picks the first colour not in use")
    func nextPlateColor() {
        #expect(SeedData.nextPlateColor(avoiding: []) == "#C8202F")
        #expect(SeedData.nextPlateColor(avoiding: ["#C8202F"]) == "#1550C0")
        #expect(SeedData.nextPlateColor(avoiding: ["#1550C0", "#F4B400"]) == "#C8202F")
        #expect(SeedData.nextPlateColor(avoiding: SeedData.examplePlanColors) == "#6F42C1")
    }

    @Test("nextPlateColor ignores letter case, white space and unknown colours")
    func nextPlateColorIsForgiving() {
        #expect(SeedData.nextPlateColor(avoiding: ["#c8202f", " #1550c0 "]) == "#F4B400")
        #expect(SeedData.nextPlateColor(avoiding: ["#123456", ""]) == "#C8202F")
    }

    @Test("nextPlateColor starts the palette over when every colour is taken")
    func nextPlateColorWraps() {
        #expect(SeedData.nextPlateColor(avoiding: SeedData.defaultPlateColors) == "#C8202F")
        #expect(SeedData.nextPlateColor(avoiding: SeedData.defaultPlateColors + ["#C8202F"]) == "#1550C0")
    }

    // MARK: Sendable

    @Test("seed output is Sendable")
    func sendable() {
        requireSendable([ExerciseRecord].self)
        requireSendable(PlanRecord.self)
        requireSendable(SeedExerciseDefinition.self)
        requireSendable(SeedPlanDayDefinition.self)
    }
}
