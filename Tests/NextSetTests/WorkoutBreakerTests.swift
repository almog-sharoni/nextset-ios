import Foundation
import LiftCore
import LiftData
import SQLite3
import SwiftData
import Testing
@testable import NextSet

/// Attempts to lose, double or falsify a logged set. A test that fails here shows a fault of the app. Branch for diagnosis only.
@MainActor
@Suite("Workout breaker", .serialized)
struct WorkoutBreakerTests {
    typealias World = WorkoutModelTests.World

    /// An open "Upper A" in a store file. A second connection to the file can make every save of a set fail, as a full disk does.
    @MainActor
    final class DiskWorld {
        let scratch: ScratchDefaults
        let folder: URL
        let file: URL
        let time = TestClock()
        let services: AppServices
        let workoutID: UUID
        private var base: OpaquePointer?

        init(filled: Bool = true) throws {
            scratch = try ScratchDefaults()
            folder = FileManager.default.temporaryDirectory.appendingPathComponent("breaker-\(UUID().uuidString)")
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            file = folder.appendingPathComponent("NextSet.store")
            let settings = SharedSettings(defaults: scratch.defaults)
            settings.weightUnit = .kg
            services = AppServices(
                container: try ModelContainerFactory.make(storeURL: file), settings: settings, clock: time.clock, restTimerEnvironment: nil
            )
            try services.seed.install(examplePlan: true)
            workoutID = try services.workouts.start(planDay: SeedData.PlanID.upperA, now: time.date).id
            if filled {
                for set in try stored().exercises.flatMap(\.sets) {
                    try services.workouts.updateSet(set.id, in: workoutID, now: time.date) {
                        $0.weightKg = 40
                        $0.reps = 10
                    }
                }
            }
            try #require(sqlite3_open(file.path, &base) == SQLITE_OK)
            sqlite3_busy_timeout(base, 5_000)
        }

        func close() {
            sqlite3_close(base)
            scratch.remove()
            try? FileManager.default.removeItem(at: folder)
        }

        func stored() throws -> WorkoutRecord { try #require(try services.workouts.workout(id: workoutID)) }

        func set(_ exercise: Int, _ set: Int) throws -> SetRecord { try stored().orderedExercises[exercise].orderedSets[set] }

        func model() -> WorkoutModel {
            let model = WorkoutModel(workoutID: workoutID, services: services)
            model.load()
            return model
        }

        func run(_ sql: String) {
            var message: UnsafeMutablePointer<CChar>?
            let code = sqlite3_exec(base, sql, nil, nil, &message)
            #expect(code == SQLITE_OK, "\(sql): \(message.map { String(cString: $0) } ?? "")")
        }

        func breakSaves() {
            // A plain SQL error, no constraint: Core Data takes those for another writer and tries again without end.
            run("CREATE TRIGGER breaker BEFORE UPDATE ON ZWORKOUTSET BEGIN SELECT abs(-9223372036854775807 - 1); END;")
        }

        func heal() { run("DROP TRIGGER breaker;") }

        /// "reps/weight" of every done set in the file, as the app would find it after it was killed.
        func doneOnDisk() -> [String] {
            var statement: OpaquePointer?
            defer { sqlite3_finalize(statement) }
            let sql = "SELECT ZREPS || '/' || IFNULL(ZWEIGHTKG, '-') FROM ZWORKOUTSET WHERE ZCOMPLETEDAT IS NOT NULL ORDER BY ZCOMPLETEDAT"
            guard sqlite3_prepare_v2(base, sql, -1, &statement, nil) == SQLITE_OK else { return ["?"] }
            var rows: [String] = []
            while sqlite3_step(statement) == SQLITE_ROW { rows.append(sqlite3_column_text(statement, 0).map { String(cString: $0) } ?? "nil") }
            return rows
        }
    }

    // MARK: The store fails

    @Test("Control: without a fault the set is in the file after the tap")
    func controlDisk() throws {
        let world = try DiskWorld()
        defer { world.close() }
        world.model().log(reps: 10)
        #expect(world.doneOnDisk() == ["10/40.0"])
    }

    @Test("S1a. Save failed, the disk has room again, Try again: the set is in the file")
    func tryAgain() async throws {
        let world = try DiskWorld()
        defer { world.close() }
        let model = world.model()
        world.breakSaves()
        model.log(reps: 10)
        let failure = try #require(model.failure, "the save failed")
        #expect(world.doneOnDisk() == [])
        #expect(try world.stored().doneSetCount == 0, "what was not saved does not stand in the store")
        world.heal()
        model.failure = nil
        failure.retry()
        #expect(model.failure == nil)
        #expect(model.workout?.doneSetCount == 1)
        #expect(world.doneOnDisk() == ["10/40.0"], "right after Try again")
        try await Task.sleep(for: .seconds(4))
        #expect(world.doneOnDisk() == ["10/40.0"], "4 s after Try again")
        print("BREAKER S1a rest after try again:", world.services.restTimer.state as Any)
        #expect(world.services.restTimer.state != nil, "the rest runs after Try again")
    }

    @Test("S1b. Save of 10 failed, Not now, then 8 is saved: 8 stands there")
    func otherNumberAfterFailure() throws {
        let world = try DiskWorld()
        defer { world.close() }
        let model = world.model()
        world.breakSaves()
        model.log(reps: 10)
        #expect(model.failure != nil)
        model.failure = nil
        world.heal()
        model.dialReps = 8
        model.log(reps: model.dialReps)
        #expect(model.failure == nil)
        #expect(try world.set(0, 0).reps == 8)
        #expect(model.workout?.orderedExercises[0].orderedSets[0].reps == 8)
        print("BREAKER S1b file:", world.doneOnDisk(), "question:", model.question?.set.reps as Any)
    }

    @Test("S1c. Save failed, Not now: the next save of something else does not save the set behind the person's back")
    func savedBehindTheBack() throws {
        let world = try DiskWorld()
        defer { world.close() }
        let model = world.model()
        world.breakSaves()
        model.log(reps: 10)
        model.failure = nil
        world.heal()
        model.setWorkoutNotes("something else")
        #expect(world.doneOnDisk() == [])
    }

    @Test("S1d. Undo failed, Try again: one step back, and the file says so")
    func undoFails() throws {
        let world = try DiskWorld()
        defer { world.close() }
        let model = world.model()
        model.log(reps: 10)
        world.time.advance(by: 20)
        model.log(reps: 11)
        world.breakSaves()
        world.time.advance(by: 5)
        model.undo()
        let failure = try #require(model.failure)
        world.heal()
        model.failure = nil
        failure.retry()
        #expect(model.failure == nil)
        #expect(try world.stored().doneSetCount == 1, "one Undo takes one set back")
        #expect(world.doneOnDisk() == ["10/40.0"])
    }

    @Test("S2. Which weight? of a done set could not be saved, Not now: the keypad of the page belongs to the next set again")
    func whichWeightFails() throws {
        let world = try DiskWorld(filled: false)
        defer { world.close() }
        let model = world.model()
        model.log(reps: 10)
        let first = try world.set(0, 0)
        world.time.advance(by: 2)
        model.typeWeight(ofDone: first.id)
        model.typed("60")
        world.breakSaves()
        model.keepTypedWeight()
        #expect(model.failure != nil)
        model.failure = nil
        world.heal()
        #expect(model.changing == nil, "nothing on the page shows that the first set is still being changed")
        model.startNow()
        let next = try #require(model.currentSet)
        #expect(next.id != first.id)
        // The weight under the next set is tapped, 70 is typed, Done.
        model.openKeypad()
        #expect(model.typing?.setID == next.id, "the keypad belongs to the set on the screen")
        model.typed("70")
        model.keepTypedWeight()
        #expect(try world.set(0, 0).weightKg != 70, "the weight of the next set was written into the saved one")
        print("BREAKER S2 sets:", try world.stored().orderedExercises[0].orderedSets.map { "\($0.weightKg ?? -1) done=\($0.isDone)" })
    }

    @Test("S1e. Another writer holds the file (the widget, a backup): the save fails, Try again saves the set")
    func fileIsLocked() throws {
        let world = try DiskWorld()
        defer { world.close() }
        let model = world.model()
        world.run("BEGIN IMMEDIATE;")
        let start = Date()
        model.log(reps: 10)
        print("BREAKER S1e failure after", Date().timeIntervalSince(start), "s:", model.failure?.title as Any)
        world.run("ROLLBACK;")
        let failure = try #require(model.failure)
        model.failure = nil
        failure.retry()
        #expect(model.failure == nil)
        #expect(model.workout?.doneSetCount == 1)
        #expect(world.doneOnDisk() == ["10/40.0"])
    }

    // MARK: Old answers

    @Test("S3. Answer 2, Not done, the set is done again: nobody has answered for the new one", arguments: [6, 0])
    func oldAnswer(reps: Int) throws {
        let world = try World()
        defer { world.scratch.remove() }
        try world.fill()
        let model = world.model()
        model.log(reps: 10)
        let id = try world.set(0, 0).id
        model.setAnswer(2, of: id)
        world.pass(5)
        model.reopen(id)
        model.choose(id)
        world.pass(5)
        model.log(reps: reps)
        let set = try world.set(0, 0)
        #expect(set.isDone && set.reps == reps)
        #expect(set.rir == nil, "an answer that nobody gave for this set")
        #expect((model.question?.set.id == id) == (reps > 0))
    }

    // MARK: The number of the dial

    @Test("S4. A new model, as after Hide workout, still has the number of the dial")
    func dialAfterHiding() throws {
        let world = try World()
        defer { world.scratch.remove() }
        try world.fill()
        let model = world.model()
        model.dialReps = 7
        #expect(world.model().dialReps == 7)
    }

    @Test("S7. 10 was saved, corrected to 12, Not done: the dial stands at 12 as the set says")
    func dialAfterNotDone() throws {
        let world = try World()
        defer { world.scratch.remove() }
        try world.fill()
        let model = world.model()
        model.log(reps: 9)
        let id = try world.set(0, 0).id
        model.correct(12, of: id)
        model.reopen(id)
        model.choose(id)
        #expect(model.currentSet?.id == id && model.currentSet?.reps == 12)
        #expect(model.dialReps == 12)
    }

    // MARK: The clock of the phone

    @Test("S5a. The clock is set back by an hour: Done still takes a tap")
    func guardAndClock() {
        let start = Date()
        var gate = TapGuard()
        gate.close(at: start, for: TapGuard.change)
        let later = start.addingTimeInterval(-3_600)
        let soon = gate.admits(at: later.addingTimeInterval(5)), late = gate.admits(at: later.addingTimeInterval(600))
        #expect(soon, "5 s after the clock was set back")
        #expect(late, "10 minutes after it was set back")
    }

    @Test("S5b. The clock is set back during the next set: the page of the next set stays")
    func phaseAndClock() throws {
        let world = try World()
        defer { world.scratch.remove() }
        try world.fill()
        let model = world.model()
        model.log(reps: 10)
        world.pass(200)
        guard case .lifting = model.printPhase else { Issue.record("not lifting: \(model.printPhase)"); return }
        world.pass(-3_600)
        guard case .lifting = model.printPhase else { Issue.record("after the clock went back: \(model.printPhase)"); return }
    }

    // MARK: Killed while typing

    @Test("S6. Which weight? of a done set: 60 is typed, the app goes to the background and is killed")
    func typedAndKilled() throws {
        let world = try World()
        defer { world.scratch.remove() }
        let model = world.model()
        model.log(reps: 10)
        let id = try world.set(0, 0).id
        world.pass(2)
        model.typeWeight(ofDone: id)
        model.typed("60")
        model.keepTypedInBackground()
        #expect(world.model().workout?.orderedExercises[0].orderedSets[0].weightKg == 60)
    }

    @Test("Control of S6: the same for the open set is kept")
    func typedAndKilledOpen() throws {
        let world = try World()
        defer { world.scratch.remove() }
        let model = world.model()
        model.openKeypad()
        model.typed("60")
        model.keepTypedInBackground()
        #expect(world.model().workout?.orderedExercises[0].orderedSets[0].weightKg == 60)
    }

    // MARK: Anything in any order

    /// What of a set must never change by itself.
    struct Saved: Equatable, CustomStringConvertible {
        var reps: Int?, weight: Double?, rir: Double?
        var description: String { "\(reps ?? -1)x\(weight ?? -1) rir \(rir ?? -1)" }
    }

    @Test("Random steps in random order: what was saved is exactly what was done", arguments: 0..<40)
    func anyOrder(seed: Int) throws {
        var random = UInt64(seed) &* 6_364_136_223_846_793_005 &+ 1_442_695_040_888_963_407
        func next(_ bound: Int) -> Int {
            random ^= random << 13
            random ^= random >> 7
            random ^= random << 17
            return Int(random % UInt64(bound))
        }
        let world = try World(unit: seed.isMultiple(of: 2) ? .kg : .lb)
        defer { world.scratch.remove() }
        if seed.isMultiple(of: 3) { try world.fill() }
        var model = world.model()
        var expected: [UUID: Saved] = [:]
        var past: [[UUID: Saved]] = []
        var story: [String] = []
        func found() throws -> [UUID: Saved] {
            Dictionary(uniqueKeysWithValues: try world.stored().exercises.flatMap(\.sets).filter(\.isDone).map {
                ($0.id, Saved(reps: $0.reps, weight: $0.weightKg, rir: $0.rir))
            })
        }
        for step in 0..<120 {
            let before = model.log.steps.last?.id
            let old = expected
            switch next(13) {
            case 0, 1, 2, 3:
                guard let set = model.currentSet, let entry = model.currentEntry else { continue }
                let reps = next(14)
                model.dialReps = reps
                model.log(reps: model.dialReps)
                let bodyweight = model.isBodyweight(model.exercise(entry))
                expected[set.id] = Saved(reps: reps, weight: set.weightKg ?? (bodyweight ? 0 : nil), rir: set.rir)
                story.append("log \(reps)")
            case 4, 5:
                guard let id = model.question?.set.id else { continue }
                let rir = Double(next(5))
                model.setAnswer(rir, of: id)
                expected[id]?.rir = rir
                story.append("answer \(rir)")
            case 6:
                guard let id = expected.keys.sorted(by: { $0.uuidString < $1.uuidString }).randomElement(using: &Self.fixed) else { continue }
                let reps = next(14)
                model.correct(reps, of: id)
                if expected[id]?.reps != reps {
                    expected[id]?.reps = reps
                    if reps == 0 { expected[id]?.rir = nil }
                }
                story.append("correct to \(reps)")
            case 7:
                model.startNow()
                story.append("start now")
            case 8:
                world.pass(TimeInterval(next(300)))
                story.append("time")
            case 9:
                model = world.model()
                story.append("killed")
            case 10:
                model.swipe(next(2) == 0 ? 1 : -1)
                story.append("swipe")
            case 11:
                model.step(.weight, by: 1)
                story.append("weight +")
            default:
                // Undo.
                let had = model.lastStep != nil
                let kind = model.lastStep?.kind
                model.undo()
                let now = try found()
                if !had {
                    #expect(now == expected, "seed \(seed) step \(step): Undo without a step; \(story.suffix(12))")
                } else if let index = past.lastIndex(where: { $0 == now }) {
                    // Steps that changed no set (Start now, a skipped question) may lie in between, but no change of a set.
                    // The ones in between are as the workout was: "Start now" whose rest is over is passed by.
                    #expect(past[(index + 1)...].allSatisfy { $0 == now || $0 == old },
                            "seed \(seed) step \(step): Undo of \(String(describing: kind)) went back too far; \(story.suffix(12))")
                    past.removeSubrange(index...)
                } else {
                    Issue.record("seed \(seed) step \(step): Undo of \(String(describing: kind)) gave \(now), expected one of the last of \(past.suffix(2)); \(story.suffix(12))")
                }
                expected = now
                story.append("undo")
                continue
            }
            #expect(model.failure == nil)
            if model.log.steps.last?.id != before, model.log.steps.last != nil { past.append(old) }
            let now = try found()
            #expect(now == expected, "seed \(seed) step \(step): \(story.suffix(12))")
            if now != expected { return }
        }
        #expect(world.model().workout?.doneSetCount == expected.count)
    }

    /// The choice among the done sets, the same in every run.
    private struct Fixed: RandomNumberGenerator {
        var state: UInt64 = 88_172_645_463_325_252
        mutating func next() -> UInt64 {
            state ^= state << 13
            state ^= state >> 7
            state ^= state << 17
            return state
        }
    }

    private static var fixed = Fixed()
}
