import Foundation
import LiftCore
import LiftData
import Testing
@testable import NextSet

/// The logic of the exercise library: search, filters, sections, the picker's lists, and the draft of
/// the exercise editor with its checks.
@MainActor
@Suite("Library")
struct LibraryTests {
    private typealias ID = SeedData.ExerciseID

    private func hasHebrewLetters(_ text: String) -> Bool {
        text.unicodeScalars.contains { (0x05D0...0x05EA).contains($0.value) }
    }

    private func names(_ exercises: [ExerciseRecord]) -> [String] {
        exercises.map(\.name)
    }

    // MARK: Search

    @Test("Search text is folded: case, accents, Hebrew points and punctuation do not matter")
    func folding() {
        #expect(LibrarySearch.folded("45° Incline  Leg-Press") == "45 incline leg press")
        #expect(LibrarySearch.folded("Café ÉCLAIR") == "cafe eclair")
        #expect(LibrarySearch.folded("בְּרֵאשִׁית") == "בראשית")
        #expect(LibrarySearch.folded("  ") == "")
        #expect(LibrarySearch.words(of: "Triceps Pushdown (bar)") == ["triceps", "pushdown", "bar"])
    }

    @Test("A search finds exercises by name first, then by muscle group or equipment, in Hebrew or English")
    func search() throws {
        let world = try StoreWorld()
        let all = try world.exercises.exercises()

        #expect(LibrarySearch.results(in: all, search: "").map(\.id) == all.map(\.id), "No text: everything, in the order given")
        #expect(names(LibrarySearch.results(in: all, search: "LEG pr")) == ["45° Incline Leg Press", "Calf Raises on the leg press", "Leg Press"])
        #expect(names(LibrarySearch.results(in: all, search: "incline chest")) == ["Incline Chest Press Machine", "Incline DB Press"])
        #expect(LibrarySearch.results(in: all, search: "zzqq").isEmpty)

        let chest = Set(all.filter { $0.muscleGroup == .chest }.map(\.id))
        #expect(chest.count == 4)
        let byEnglish = LibrarySearch.results(in: all, search: MuscleGroup.chest.displayName(in: .english))
        #expect(
            names(byEnglish) == [
                "Chest Press Machine", "Chest-Supported DB Row", "Incline Chest Press Machine",
                "DB Bench Press", "Incline DB Press",
            ],
            "Found by name first, then by muscle group"
        )
        let byHebrew = LibrarySearch.results(in: all, search: MuscleGroup.chest.displayName(in: .hebrew))
        #expect(Set(byHebrew.map(\.id)) == chest, "The Hebrew name of the muscle group finds its exercises")

        let cable = LibrarySearch.results(in: all, search: Equipment.cable.displayName(in: .hebrew))
        #expect(!cable.isEmpty)
        #expect(cable.allSatisfy { $0.equipment == .cable })
    }

    @Test("A word matches a muscle group or equipment only from the start of a word")
    func vocabularyPrefix() {
        let exercise = ExerciseRecord(
            name: "Fly", muscleGroup: .chest, equipment: .cable, loadType: .total,
            repMin: 10, repMax: 12, stepKg: 2.5, restSeconds: 90, updatedAt: Sample.base
        )
        let vocabulary = LibrarySearch.Vocabulary(languages: [.english])
        #expect(LibrarySearch.rank(of: exercise, words: ["fly"], vocabulary: vocabulary) == 0)
        #expect(LibrarySearch.rank(of: exercise, words: ["fly", "cab"], vocabulary: vocabulary) == 1)
        #expect(LibrarySearch.rank(of: exercise, words: ["able"], vocabulary: vocabulary) == nil)
        #expect(LibrarySearch.rank(of: exercise, words: [], vocabulary: vocabulary) == 0)
    }

    // MARK: Lists

    @Test("Filters by muscle group, equipment and archive state combine with the search")
    func filters() throws {
        let world = try StoreWorld()
        try world.exercises.setArchived(true, exercise: ID.hackSquat, now: Sample.base)
        let all = try world.exercises.exercises(archived: .all)

        var filter = LibraryFilter()
        #expect(!filter.hasFilters)
        #expect(!filter.isSearching)
        #expect(LibraryList.exercises(all, matching: filter).count == all.count - 1, "Archived exercises are left out")

        filter.part = .thighs
        filter.equipment = .machine
        #expect(filter.hasFilters)
        #expect(names(LibraryList.exercises(all, matching: filter)) == ["45° Incline Leg Press", "Leg Extension", "Leg Press", "Single-Leg Extension"])

        filter.showsArchived = true
        let withArchived = LibraryList.exercises(all, matching: filter)
        #expect(names(withArchived).contains("Hack Squat"))
        #expect(withArchived.first { $0.id == ID.hackSquat }?.isArchived == true)

        filter.search = "  press "
        #expect(filter.isSearching)
        #expect(names(LibraryList.exercises(all, matching: filter)) == ["45° Incline Leg Press", "Leg Press"])
    }

    @Test("The filters are the eight everyday parts of the body, in both languages")
    func everydayParts() throws {
        let world = try StoreWorld()
        let all = try world.exercises.exercises(archived: .all)
        #expect(LibraryList.parts(in: all) == BodyPart.filterOrder)
        #expect(LibraryList.parts(in: all).map { $0.displayName(in: .english) } == [
            "Chest", "Back", "Shoulders", "Arms", "Thighs", "Back thighs", "Calves", "Abs",
        ])
        #expect(LibraryList.parts(in: all).allSatisfy { hasHebrewLetters($0.displayName(in: .hebrew)) })
        #expect(MuscleGroup.allCases.filter { BodyPart.of($0) == nil } == [.other], "Every muscle is found under one of them")
        #expect(BodyPart.of(.glutes) == .backThighs)

        var filter = LibraryFilter()
        filter.part = .arms
        #expect(Set(LibraryList.exercises(all, matching: filter).map(\.muscleGroup)).isSuperset(of: [.biceps, .triceps]))

        // The everyday word finds what the technical one finds, and "back" does not find the back of the thighs.
        let quads = LibrarySearch.results(in: all, search: "quads").map(\.id)
        #expect(!quads.isEmpty)
        #expect(Set(LibrarySearch.results(in: all, search: "thighs").map(\.id)).isSuperset(of: quads))
        #expect(!LibrarySearch.results(in: all, search: "back").contains { $0.muscleGroup == .hamstrings })
    }

    @Test("The muscles of an exercise are named in everyday words, each once")
    func muscleSentence() {
        typealias View = LibraryExerciseView
        #expect(View.muscles(main: .chest, helping: [.chest, .shoulders, .triceps], language: .english) == "Chest. Also shoulders and arms.")
        #expect(View.muscles(main: .quads, helping: [.quads, .glutes, .hamstrings], language: .english) == "Thighs. Also glutes and back thighs.")
        #expect(View.muscles(main: .biceps, helping: [.biceps, .forearms], language: .english) == "Arms.")
        #expect(hasHebrewLetters(View.muscles(main: .back, helping: [.biceps], language: .hebrew)))
    }

    @Test("The most recently trained exercises come from the newest workout first")
    func recentExercises() throws {
        let world = try StoreWorld()
        let ids = IDSource()
        #expect(LibraryList.recentExerciseIDs(in: try world.workouts.history()).isEmpty)

        let older = try world.logSession(planDay: SeedData.PlanID.upperA, at: Sample.base, ids: ids)
        let newer = try world.logSession(planDay: SeedData.PlanID.lowerA, at: Sample.base.addingTimeInterval(86_400), ids: ids)
        let history = try world.workouts.history()
        let newerIDs = newer.orderedExercises.map(\.exerciseID)
        let olderIDs = older.orderedExercises.map(\.exerciseID)

        let recent = LibraryList.recentExerciseIDs(in: history, limit: newerIDs.count + 2)
        #expect(Array(recent.prefix(newerIDs.count)) == newerIDs)
        #expect(Array(recent.suffix(2)) == Array(olderIDs.prefix(2)))
        #expect(Set(recent).count == recent.count, "Each exercise once")

        let offered = try ExercisePickerSheet.candidates(search: "", excluding: [newerIDs[0]], in: world.exercises)
        let shown = ExercisePickerSheet.recent(recent, among: offered)
        #expect(shown.map(\.id) == recent.filter { $0 != newerIDs[0] }, "An excluded exercise is not among the recent ones")
    }

    @Test("The plan uses of an exercise name the workout day, its weekday and the planned sets")
    func planUses() throws {
        let world = try StoreWorld()
        let plans = try world.plans.plans()

        let legPress = LibraryList.planUses(of: ID.legPress, in: plans)
        #expect(legPress.count == 1)
        let use = try #require(legPress.first)
        #expect(use.dayName == "Lower B")
        #expect(use.plannedSets == 3)
        let day = try world.day(SeedData.PlanID.lowerB)
        #expect(use.weekday == day.weekday)
        #expect(use.dayColorHex == day.colorHex)
        let caption = LibraryText.caption(of: use, language: .english)
        #expect(caption.hasSuffix("3 sets"))
        if let weekday = use.weekday, use.isActivePlan {
            #expect(caption == "\(DateText.weekdayName(weekday, language: .english)) · 3 sets")
        }

        let raises = LibraryList.planUses(of: ID.standingLateralRaises, in: plans)
        #expect(raises.map(\.dayName) == ["Upper A", "Upper B"])
        #expect(LibraryList.planUses(of: ID.hackSquat, in: plans).isEmpty)

        #expect(LibraryText.sets(1, language: .english) == "1 set")
        #expect(LibraryText.sets(4, language: .english) == "4 sets")
        #expect(hasHebrewLetters(LibraryText.sets(1, language: .hebrew)))
        #expect(hasHebrewLetters(LibraryText.sets(4, language: .hebrew)))
    }

    // MARK: Texts

    @Test("Row captions name the equipment and how the weight is counted")
    func captions() throws {
        let world = try StoreWorld()
        let byID = try world.exercises.exercisesByID()
        let press = try #require(byID[ID.chestPressMachine])
        let row = try #require(byID[ID.oneArmDBRow])

        #expect(LibraryText.caption(of: press, showsMuscleGroup: false, language: .english) == "Machine")
        #expect(LibraryText.caption(of: press, showsMuscleGroup: true, language: .english) == ExercisePickerSheet.caption(of: press, language: .english))
        #expect(LibraryText.caption(of: row, showsMuscleGroup: false, language: .english) == "Dumbbell · per hand")
        #expect(hasHebrewLetters(LibraryText.caption(of: row, showsMuscleGroup: true, language: .hebrew)))

        for loadType in LoadType.allCases {
            let english = LibraryText.explanation(of: loadType, language: .english)
            let hebrew = LibraryText.explanation(of: loadType, language: .hebrew)
            #expect(!english.isEmpty)
            #expect(!hasHebrewLetters(english))
            #expect(hasHebrewLetters(hebrew))
        }
        #expect(LibraryText.explanation(of: .assistance, language: .english).contains("Less weight is progress"))

        #expect(LibraryText.rest(seconds: 0, language: .english) == "No rest timer")
        #expect(LibraryText.rest(seconds: 135, language: .english).contains("2:15"))
        #expect(LibraryText.spokenRest(seconds: 0, language: .english) == "No rest timer")
        #expect(!LibraryText.spokenRest(seconds: 90, language: .english).isEmpty)

        let problems: [ExerciseDraft.Problem] = [
            .nameMissing, .duplicate(isArchived: false), .duplicate(isArchived: true), .repRange, .step, .videoLink,
        ]
        let messages = problems.map { LibraryText.message(for: $0, language: .english) }
        #expect(Set(messages).count == problems.count, "Each problem has its own message")
        #expect(problems.allSatisfy { hasHebrewLetters(LibraryText.message(for: $0, language: .hebrew)) })
    }

    @Test("A new exercise takes the searched text as its name only when the search found nothing")
    func newExerciseName() {
        #expect(LibraryList.newExerciseName(search: "  Sled Push ", hasMatches: false) == "Sled Push")
        #expect(LibraryList.newExerciseName(search: "leg", hasMatches: true) == "")
        #expect(LibraryList.newExerciseName(search: "", hasMatches: false) == "")
    }

    // MARK: Draft

    @Test("A draft shows the weight step in the user's unit and keeps an untouched step exact")
    func draftStep() throws {
        let world = try StoreWorld()
        let press = try #require(try world.exercises.exercise(id: ID.chestPressMachine))

        var kilograms = ExerciseDraft(press, unit: .kg)
        #expect(kilograms.stepText == "2.5")
        #expect(kilograms.stepKg(unit: .kg) == 2.5)
        kilograms.stepText = "1,25"
        #expect(kilograms.stepKg(unit: .kg) == 1.25)

        var pounds = ExerciseDraft(press, unit: .lb)
        #expect(pounds.stepText == "5.51")
        #expect(pounds.stepKg(unit: .lb) == 2.5, "Not typed: the stored step, not 5.51 lb converted back")
        pounds.stepText = "5"
        let typed = try #require(pounds.stepKg(unit: .lb))
        #expect(abs(typed - Units.kilograms(fromDisplayValue: 5, in: .lb)) < 0.000_001)

        for text in ["", "0", "-1", "abc"] {
            pounds.stepText = text
            #expect(pounds.stepKg(unit: .kg) == nil, "\"\(text)\" is no weight step")
        }

        #expect(ExerciseDraft(unit: .kg).stepText == "2.5")
        #expect(ExerciseDraft(unit: .lb).stepText == "5")
        let fresh = ExerciseDraft(unit: .kg, name: "Sled Push", muscleGroup: .quads)
        #expect(fresh.name == "Sled Push")
        #expect(fresh.muscleGroup == .quads)
        #expect(fresh.repMin <= fresh.repMax)
    }

    @Test("The draft says what is wrong: blank name, taken name, rep range, weight step, video link")
    func draftProblems() throws {
        let world = try StoreWorld()
        var draft = ExerciseDraft(unit: .kg)
        #expect(try draft.problems(in: world.exercises, excluding: nil, unit: .kg) == [.nameMissing])

        draft.name = "  leg   PRESS "
        #expect(try draft.problems(in: world.exercises, excluding: nil, unit: .kg) == [.duplicate(isArchived: false)])
        #expect(try draft.problems(in: world.exercises, excluding: ID.legPress, unit: .kg).isEmpty, "The exercise being edited may keep its name")

        draft.machineSetting = "Seat 4"
        #expect(try draft.problems(in: world.exercises, excluding: nil, unit: .kg).isEmpty, "A machine setting keeps two machines apart")
        draft.machineSetting = ""
        draft.equipment = .smithMachine
        #expect(try draft.problems(in: world.exercises, excluding: nil, unit: .kg).isEmpty, "Other equipment is another exercise")
        draft.equipment = .machine
        draft.name = "45° Incline Leg Press 2"
        #expect(try draft.problems(in: world.exercises, excluding: nil, unit: .kg).isEmpty)

        try world.exercises.setArchived(true, exercise: ID.legPress, now: Sample.base)
        draft.name = "Leg Press"
        #expect(try draft.problems(in: world.exercises, excluding: nil, unit: .kg) == [.duplicate(isArchived: true)])

        draft.name = "Sled Push"
        draft.repMin = 15
        draft.repMax = 12
        draft.stepText = "0"
        draft.videoLink = "not a link"
        #expect(try draft.problems(in: world.exercises, excluding: nil, unit: .kg) == [.repRange, .step, .videoLink])
        draft.repMin = 12
        draft.stepText = "2,5"
        draft.videoLink = " "
        #expect(try draft.problems(in: world.exercises, excluding: nil, unit: .kg).isEmpty)
    }

    @Test("A video link is a web link; the scheme may be left out")
    func videoLinks() {
        #expect(ExerciseDraft.webLink(from: "https://youtu.be/abc")?.absoluteString == "https://youtu.be/abc")
        #expect(ExerciseDraft.webLink(from: " youtube.com/watch?v=1 ")?.absoluteString == "https://youtube.com/watch?v=1")
        #expect(ExerciseDraft.webLink(from: "http://example.com")?.scheme == "http")
        for text in ["", "hello", "ftp://example.com", "two words.com", "https://", "http://localhost"] {
            #expect(ExerciseDraft.webLink(from: text) == nil, "\"\(text)\" is no web link")
        }
    }

    @Test("Saving stores every field that is right and leaves a field with a problem as it was")
    func draftSave() throws {
        let world = try StoreWorld()
        let before = try #require(try world.exercises.exercise(id: ID.legPress))
        var draft = ExerciseDraft(before, unit: .kg)
        draft.restSeconds = 195
        draft.stepText = "7.5"
        draft.repMin = 20
        draft.isFloorExercise = true
        draft.formNotes = "Feet high"
        draft.videoLink = "example.com/leg-press"
        draft.machineSetting = "Seat 3"
        let later = Sample.base.addingTimeInterval(600)

        let result = try draft.save(to: ID.legPress, in: world.exercises, unit: .kg, now: later)
        #expect(result.problems == [.repRange])
        let stored = try #require(try world.exercises.exercise(id: ID.legPress))
        #expect(stored == result.exercise)
        #expect(stored.restSeconds == 195)
        #expect(stored.stepKg == 7.5)
        #expect(stored.repMin == before.repMin, "The store would have swapped the two; the draft keeps them back")
        #expect(stored.repMax == before.repMax)
        #expect(stored.isFloorExercise)
        #expect(stored.formNotes == "Feet high")
        #expect(stored.videoURL == "https://example.com/leg-press")
        #expect(stored.machineSetting == "Seat 3")
        #expect(stored.updatedAt == later)
        #expect(!stored.isCustom)

        // A blank name and a taken name keep name, equipment and machine setting back, nothing else.
        draft.repMin = 12
        draft.name = "   "
        draft.equipment = .barbell
        draft.muscleGroup = .glutes
        let blank = try draft.save(to: ID.legPress, in: world.exercises, unit: .kg, now: later)
        #expect(blank.problems == [.nameMissing])
        #expect(blank.exercise.name == "Leg Press")
        #expect(blank.exercise.equipment == .machine)
        #expect(blank.exercise.muscleGroup == .glutes)
        #expect(blank.exercise.repMin == 12)

        draft.name = "hack squat"
        draft.equipment = .machine
        draft.machineSetting = ""
        let taken = try draft.save(to: ID.legPress, in: world.exercises, unit: .kg, now: later)
        #expect(taken.problems == [.duplicate(isArchived: false)])
        #expect(taken.exercise.name == "Leg Press")
        #expect(taken.exercise.machineSetting == "Seat 3")

        draft.name = "Leg Press Deluxe"
        draft.videoLink = "nonsense"
        let renamed = try draft.save(to: ID.legPress, in: world.exercises, unit: .kg, now: later)
        #expect(renamed.problems == [.videoLink])
        #expect(renamed.exercise.name == "Leg Press Deluxe")
        #expect(renamed.exercise.machineSetting == nil)
        #expect(renamed.exercise.videoURL == "https://example.com/leg-press", "A link that is no link is not stored")
    }

    @Test("An untouched draft changes nothing when it is saved, also when the unit is lb")
    func draftSaveUntouched() throws {
        let world = try StoreWorld()
        let before = try world.exercises.exercises(archived: .all)
        for exercise in before {
            let draft = ExerciseDraft(exercise, unit: .lb)
            let result = try draft.save(to: exercise.id, in: world.exercises, unit: .lb, now: Sample.base.addingTimeInterval(900))
            #expect(result.problems.isEmpty, "\(exercise.name) has no problems")
            #expect(result.exercise == exercise, "\(exercise.name) is unchanged")
        }
        #expect(try world.exercises.exercises(archived: .all) == before)
    }

    @Test("Creating adds a custom exercise that the picker offers; an archived one leaves the picker")
    func draftCreate() throws {
        let world = try StoreWorld()
        let count = try world.exercises.exercises(archived: .all).count

        var draft = ExerciseDraft(unit: .lb, name: "Leg Press")
        #expect(try draft.create(in: world.exercises, unit: .lb, now: Sample.base) == nil, "A taken name creates nothing")
        #expect(try world.exercises.exercises(archived: .all).count == count)

        draft.name = "Sled Push"
        draft.muscleGroup = .quads
        draft.equipment = .other
        draft.loadType = .platesOnly
        draft.repMin = 8
        draft.repMax = 10
        draft.restSeconds = 150
        draft.formNotes = "  "
        let created = try #require(try draft.create(in: world.exercises, unit: .lb, now: Sample.base))
        #expect(created.isCustom)
        #expect(!created.isArchived)
        #expect(created.name == "Sled Push")
        #expect(created.loadType == .platesOnly)
        #expect(created.repMin == 8)
        #expect(created.repMax == 10)
        #expect(created.restSeconds == 150)
        #expect(abs(created.stepKg - Units.kilograms(fromDisplayValue: 5, in: .lb)) < 0.000_001)
        #expect(created.formNotes == nil)
        #expect(created.videoURL == nil)
        #expect(created.updatedAt == Sample.base)

        let offered = try ExercisePickerSheet.candidates(search: "sled", excluding: [], in: world.exercises)
        #expect(offered.map(\.id) == [created.id])
        #expect(try ExercisePickerSheet.candidates(search: "", excluding: [], in: world.exercises).count == count + 1)

        try world.exercises.setArchived(true, exercise: created.id, now: Sample.base)
        #expect(try ExercisePickerSheet.candidates(search: "sled", excluding: [], in: world.exercises).isEmpty)
        var filter = LibraryFilter(search: "sled")
        let all = try world.exercises.exercises(archived: .all)
        #expect(LibraryList.exercises(all, matching: filter).isEmpty)
        filter.showsArchived = true
        #expect(LibraryList.exercises(all, matching: filter).map(\.id) == [created.id], "It stays in the library, marked as archived")
    }

    @Test("A deadlift the user creates is simply their custom exercise")
    func ownDeadlift() throws {
        let world = try StoreWorld()
        #expect(try world.exercises.exercises(archived: .all).allSatisfy { !SeedData.isNeverSuggested(name: $0.name) }, "The seed has none")

        var draft = ExerciseDraft(unit: .kg, name: "Romanian Deadlift", muscleGroup: .hamstrings)
        draft.equipment = .barbell
        let created = try #require(try draft.create(in: world.exercises, unit: .kg, now: Sample.base))
        #expect(created.isCustom)
        #expect(try ExercisePickerSheet.candidates(search: "deadlift", excluding: [], in: world.exercises).map(\.id) == [created.id])
    }

    @Test("The picker offers the exercises by name, by Hebrew muscle group, and never an excluded one")
    func pickerCandidates() throws {
        let world = try StoreWorld()
        let chest = try ExercisePickerSheet.candidates(
            search: MuscleGroup.chest.displayName(in: .hebrew),
            excluding: [ID.chestPressMachine],
            in: world.exercises
        )
        #expect(names(chest) == ["DB Bench Press", "Incline Chest Press Machine", "Incline DB Press"])
        #expect(!chest.contains { $0.id == ID.chestPressMachine })

        let ranked = try ExercisePickerSheet.candidates(search: "incline chest", excluding: [], in: world.exercises)
        #expect(ranked.first?.name == "Incline Chest Press Machine")
    }
    // MARK: A new own exercise, swapping

    @Test("A new own exercise asks for the muscle; equipment that is not said is stored as other")
    func ownDraft() throws {
        let world = try StoreWorld()
        var draft = ExerciseDraft.own(unit: .kg, name: "Sled Push")
        #expect(!draft.isMuscleChosen && !draft.isEquipmentChosen)
        #expect(try draft.problems(in: world.exercises, excluding: nil, unit: .kg) == [.muscleMissing])
        #expect(try draft.create(in: world.exercises, unit: .kg, now: Sample.base) == nil)

        // With nothing said about the equipment, a name that is taken with any equipment is taken.
        draft.name = "Leg Press"
        draft.muscleGroup = .quads
        #expect(try draft.problems(in: world.exercises, excluding: nil, unit: .kg) == [.duplicate(isArchived: false)])

        draft.name = "Sled Push"
        let created = try #require(try draft.create(in: world.exercises, unit: .kg, now: Sample.base))
        #expect(created.muscleGroup == .quads)
        #expect(created.equipment == .other)
        #expect(ExerciseDraft.own(unit: .kg, muscleGroup: .chest).isMuscleChosen)
        #expect(LibraryList.onlyGroup(of: .chest) == .chest)
        #expect(LibraryList.onlyGroup(of: .arms) == nil)
        #expect(LibraryList.onlyGroup(of: nil) == nil)
    }

    @Test("Swapping puts the exercises of the same muscle first; a tile without history says what it is")
    func swapOrderAndAbout() throws {
        let world = try StoreWorld()
        let all = try world.exercises.exercises(archived: .all)
        let ordered = LibraryList.preferring(.triceps, in: all)
        let count = all.filter { $0.muscleGroup == .triceps }.count
        #expect(count > 0)
        #expect(ordered.prefix(count).allSatisfy { $0.muscleGroup == .triceps })
        #expect(ordered.dropFirst(count).map(\.id) == all.filter { $0.muscleGroup != .triceps }.map(\.id))
        #expect(LibraryList.preferring(nil, in: all).map(\.id) == all.map(\.id))

        var exercise = try #require(all.first { $0.muscleGroup == .chest })
        exercise.equipment = .dumbbell
        #expect(LibraryText.about(exercise, language: .english) == "Chest · " + Equipment.dumbbell.displayName(in: .english))
        exercise.equipment = .other
        #expect(LibraryText.about(exercise, language: .english) == "Chest")
        exercise.muscleGroup = .other
        #expect(LibraryText.about(exercise, language: .english) == "")
    }

}
