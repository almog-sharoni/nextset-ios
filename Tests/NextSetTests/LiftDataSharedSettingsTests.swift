import Foundation
import LiftCore
import LiftData
import Observation
import Testing

/// Counts calls from an observation callback, which may come from any thread.
private final class CallCounter: @unchecked Sendable {
    private let lock = NSLock()
    private var calls = 0

    func add() {
        lock.lock()
        calls += 1
        lock.unlock()
    }

    var count: Int {
        lock.lock()
        defer { lock.unlock() }
        return calls
    }
}

@MainActor
@Suite("LiftData SharedSettings")
struct LiftDataSharedSettingsTests {
    /// Runs `body` with settings on a `UserDefaults` suite of its own, removed afterwards.
    private func withSettings(_ body: (SharedSettings, UserDefaults) throws -> Void) throws {
        let scratch = try ScratchDefaults()
        defer { scratch.remove() }
        try body(SharedSettings(defaults: scratch.defaults), scratch.defaults)
    }

    private let timer = RestTimerState(
        startDate: Sample.time(10.25),
        endDate: Sample.time(130.75),
        exerciseName: "Lat Pulldown",
        exerciseID: Sample.id(1),
        workoutID: Sample.id(200),
        workoutExerciseID: Sample.id(210),
        setID: Sample.id(211),
        wasSkipped: true
    )

    // MARK: Defaults

    @Test("A fresh install has the documented defaults")
    func defaults() throws {
        try withSettings { settings, defaults in
            #expect(settings.weightUnit == .kg)
            #expect(settings.firstWeekday == 1)
            #expect(settings.timerSoundOn)
            #expect(!settings.onboardingCompleted)
            #expect(settings.easyDay == nil)
            #expect(settings.restTimerState == nil)
            #expect(settings.barWeightKg == 20)
            #expect(settings.barWeightLb == 45)
            #expect(settings.barWeight == 20)
            #expect(settings.platesKg == PlateCalculator.standardPlates(for: .kg))
            #expect(settings.platesLb == PlateCalculator.standardPlates(for: .lb))
            #expect(settings.plates == PlateCalculator.standardPlates(for: .kg))
            #expect(settings.barWeight(for: .lb) == 45)
            #expect(settings.plates(for: .lb) == PlateCalculator.standardPlates(for: .lb))
            #expect(settings.revision == 0)
            // Reading writes nothing.
            for key in SharedSettings.Key.allCases {
                #expect(defaults.object(forKey: key.rawValue) == nil)
            }
            #expect(settings.defaults === defaults)
        }
    }

    @Test("The keys are fixed English identifiers")
    func keys() {
        #expect(SharedSettings.Key.allCases.map(\.rawValue) == [
            "weightUnit", "firstWeekday", "timerSoundOn", "restSound", "hapticsOn", "onboardingCompleted", "easyDay",
            "restTimerState", "barWeightKg", "barWeightLb", "platesKg", "platesLb", "appLanguage",
            "workoutHintsSeen", "workoutHintsOff",
        ])
        #expect(SharedSettings.Key.backedUp == [
            .weightUnit, .firstWeekday, .timerSoundOn, .restSound, .hapticsOn,
            .barWeightKg, .barWeightLb, .platesKg, .platesLb,
        ])
    }

    @Test("An easy day is over at midnight by itself")
    func easyDay() throws {
        try withSettings { settings, _ in
            var calendar = Calendar(identifier: .gregorian)
            calendar.timeZone = .gmt
            let evening = try #require(calendar.date(from: DateComponents(year: 2026, month: 3, day: 15, hour: 23, minute: 59)))
            #expect(!settings.isEasyDay(at: evening, calendar: calendar))
            settings.easyDay = DayKey(evening, calendar: calendar)
            #expect(settings.isEasyDay(at: evening, calendar: calendar))
            #expect(!settings.isEasyDay(at: evening.addingTimeInterval(120), calendar: calendar))
            #expect(!settings.isEasyDay(at: evening.addingTimeInterval(-86_400), calendar: calendar))
            settings.easyDay = nil
            #expect(!settings.isEasyDay(at: evening, calendar: calendar))
        }
    }

    @Test("The shared instance is one object")
    func sharedInstance() {
        #expect(SharedSettings.shared === SharedSettings.shared)
    }

    // MARK: Reading and writing

    @Test("Values are stored in the defaults and read by another instance, as a widget would")
    func persistence() throws {
        try withSettings { settings, defaults in
            settings.weightUnit = .lb
            settings.firstWeekday = 2
            settings.timerSoundOn = false
            settings.onboardingCompleted = true
            settings.easyDay = DayKey(year: 2026, month: 3, day: 15)
            settings.restTimerState = timer
            settings.barWeightKg = 15
            settings.barWeightLb = 35
            settings.platesKg = [PlateStock(weight: 20, pairs: 2), PlateStock(weight: 2.5)]
            settings.platesLb = [PlateStock(weight: 45, pairs: 1)]

            #expect(defaults.string(forKey: "weightUnit") == "lb")
            #expect(defaults.integer(forKey: "firstWeekday") == 2)
            #expect(defaults.object(forKey: "timerSoundOn") as? Bool == false)
            #expect(defaults.bool(forKey: "onboardingCompleted"))
            #expect(defaults.string(forKey: "easyDay") == "2026-03-15")
            #expect(defaults.double(forKey: "barWeightKg") == 15)
            #expect(defaults.data(forKey: "restTimerState") != nil)

            let other = SharedSettings(defaults: defaults)
            #expect(other.weightUnit == .lb)
            #expect(other.firstWeekday == 2)
            #expect(!other.timerSoundOn)
            #expect(other.onboardingCompleted)
            #expect(other.easyDay == settings.easyDay)
            #expect(other.restTimerState == timer)
            #expect(other.barWeightKg == 15)
            #expect(other.barWeightLb == 35)
            #expect(other.platesKg == [PlateStock(weight: 20, pairs: 2), PlateStock(weight: 2.5)])
            #expect(other.platesLb == [PlateStock(weight: 45, pairs: 1)])
            #expect(other.barWeight == 35)
            #expect(other.plates == [PlateStock(weight: 45, pairs: 1)])
        }
    }

    @Test("The first weekday stays within 1...7", arguments: [
        (1, 1), (2, 2), (7, 7), (0, 1), (-3, 1), (8, 7), (100, 7),
    ])
    func firstWeekdayRange(input: Int, stored: Int) throws {
        try withSettings { settings, defaults in
            settings.firstWeekday = input
            #expect(settings.firstWeekday == stored)
            #expect(defaults.integer(forKey: "firstWeekday") == stored)
        }
    }

    @Test("Stored values that cannot be read give the default")
    func unreadableValues() throws {
        try withSettings { settings, defaults in
            defaults.set("stone", forKey: "weightUnit")
            defaults.set(12, forKey: "firstWeekday")
            defaults.set("loud", forKey: "timerSoundOn")
            defaults.set("perhaps", forKey: "onboardingCompleted")
            defaults.set(Data("not json".utf8), forKey: "restTimerState")
            defaults.set("heavy", forKey: "barWeightKg")
            defaults.set(Data("[1, 2".utf8), forKey: "platesKg")
            defaults.set("45, 25", forKey: "platesLb")

            #expect(settings.weightUnit == .kg)
            #expect(settings.firstWeekday == 1)
            #expect(settings.timerSoundOn)
            #expect(!settings.onboardingCompleted)
            #expect(settings.restTimerState == nil)
            #expect(settings.barWeightKg == 20)
            #expect(settings.platesKg == PlateCalculator.standardPlates(for: .kg))
            #expect(settings.platesLb == PlateCalculator.standardPlates(for: .lb))

            defaults.set("text", forKey: "firstWeekday")
            #expect(settings.firstWeekday == 1)
            defaults.set(0, forKey: "firstWeekday")
            #expect(settings.firstWeekday == 1)
        }
    }

    @Test("The rest timer state is stored as JSON and removed when set to nil")
    func restTimer() throws {
        try withSettings { settings, defaults in
            settings.restTimerState = timer
            #expect(settings.restTimerState == timer)
            let data = try #require(defaults.data(forKey: "restTimerState"))
            #expect(try JSONDecoder().decode(RestTimerState.self, from: data) == timer)

            let plain = RestTimerState(startDate: Sample.time(0), endDate: Sample.time(90))
            settings.restTimerState = plain
            #expect(settings.restTimerState == plain)

            settings.restTimerState = nil
            #expect(settings.restTimerState == nil)
            #expect(defaults.object(forKey: "restTimerState") == nil)
        }
    }

    @Test("Bar and plates are kept per unit; the unit-less properties follow the weight unit")
    func plateSetupPerUnit() throws {
        try withSettings { settings, _ in
            settings.setBarWeight(15, for: .kg)
            settings.setPlates([PlateStock(weight: 10, pairs: 3)], for: .kg)
            #expect(settings.barWeightKg == 15 && settings.barWeightLb == 45)
            #expect(settings.platesLb == PlateCalculator.standardPlates(for: .lb))
            #expect(settings.barWeight == 15)
            #expect(settings.plates == [PlateStock(weight: 10, pairs: 3)])

            settings.weightUnit = .lb
            #expect(settings.barWeight == 45)
            #expect(settings.plates == PlateCalculator.standardPlates(for: .lb))
            settings.barWeight = 33
            settings.plates = [PlateStock(weight: 25, pairs: nil), PlateStock(weight: 5, pairs: 0)]
            #expect(settings.barWeightLb == 33 && settings.barWeightKg == 15)
            #expect(settings.platesLb == [PlateStock(weight: 25), PlateStock(weight: 5, pairs: 0)])
            #expect(settings.platesKg == [PlateStock(weight: 10, pairs: 3)])

            settings.resetPlateSetup(for: .lb)
            #expect(settings.barWeightLb == 45)
            #expect(settings.platesLb == PlateCalculator.standardPlates(for: .lb))
            #expect(settings.barWeightKg == 15)
            #expect(settings.platesKg == [PlateStock(weight: 10, pairs: 3)])

            settings.resetPlateSetup(for: .kg)
            #expect(settings.barWeightKg == 20)
            #expect(settings.platesKg == PlateCalculator.standardPlates(for: .kg))
        }
    }

    // MARK: Backup snapshot

    @Test("The snapshot of a fresh install holds the four preferences and nothing else")
    func snapshotDefaults() throws {
        try withSettings { settings, _ in
            #expect(settings.snapshot() == ["weightUnit": "kg", "firstWeekday": "1", "timerSoundOn": "true", "hapticsOn": "true"])
        }
    }

    @Test("The snapshot holds changed preferences, and never the state of the device")
    func snapshotChanged() throws {
        try withSettings { settings, _ in
            settings.weightUnit = .lb
            settings.firstWeekday = 2
            settings.restSound = .bell
            settings.timerSoundOn = false
            settings.hapticsOn = false
            settings.barWeightKg = 15
            settings.barWeightLb = 35.5
            settings.platesKg = [PlateStock(weight: 20, pairs: 2), PlateStock(weight: 2.5)]
            settings.platesLb = []
            settings.onboardingCompleted = true
            settings.easyDay = DayKey(year: 2026, month: 3, day: 15)
            settings.restTimerState = timer

            let snapshot = settings.snapshot()
            #expect(Set(snapshot.keys) == Set(SharedSettings.Key.backedUp.map(\.rawValue)))
            #expect(snapshot["weightUnit"] == "lb")
            #expect(snapshot["firstWeekday"] == "2")
            #expect(snapshot["timerSoundOn"] == "false")
            #expect(snapshot["restSound"] == "bell")
            #expect(snapshot["hapticsOn"] == "false")
            #expect(snapshot["barWeightKg"] == "15.0")
            #expect(snapshot["barWeightLb"] == "35.5")
            #expect(snapshot["platesKg"] == #"[{"pairs":2,"weight":20},{"weight":2.5}]"#)
            #expect(snapshot["platesLb"] == "[]")
        }
    }

    @Test("A snapshot applied to other settings gives the same snapshot")
    func snapshotRoundTrip() throws {
        try withSettings { source, _ in
            source.weightUnit = .lb
            source.firstWeekday = 7
            source.timerSoundOn = false
            source.barWeightLb = 35
            source.platesKg = [PlateStock(weight: 20, pairs: 2), PlateStock(weight: 1.25, pairs: 1)]
            let snapshot = source.snapshot()
            try withSettings { target, _ in
                target.apply(snapshot: snapshot)
                #expect(target.snapshot() == snapshot)
                #expect(target.weightUnit == .lb && target.firstWeekday == 7 && !target.timerSoundOn)
                #expect(target.barWeightLb == 35 && target.barWeightKg == 20)
                #expect(target.platesKg == source.platesKg)
                #expect(target.platesLb == PlateCalculator.standardPlates(for: .lb))
            }
        }
    }

    @Test("apply(snapshot:) ignores values it cannot read, keys it does not know and device state")
    func applyIgnoresBadValues() throws {
        try withSettings { settings, defaults in
            settings.weightUnit = .lb
            settings.firstWeekday = 3
            settings.timerSoundOn = false
            settings.barWeightKg = 15
            settings.platesKg = [PlateStock(weight: 10)]
            let before = settings.snapshot()

            settings.apply(snapshot: [
                "weightUnit": "stone",
                "firstWeekday": "8",
                "timerSoundOn": "maybe",
                "hapticsOn": "perhaps",
                "barWeightKg": "nan",
                "barWeightLb": "heavy",
                "platesKg": "[{",
                "platesLb": "45",
                "onboardingCompleted": "true",
                "easyDay": "true",
                "restTimerState": "{}",
                "futureSetting": "1",
            ])
            #expect(settings.snapshot() == before)
            #expect(!settings.onboardingCompleted && settings.easyDay == nil && settings.restTimerState == nil)
            #expect(defaults.object(forKey: "futureSetting") == nil)

            settings.apply(snapshot: ["firstWeekday": "0", "barWeightLb": "inf"])
            #expect(settings.snapshot() == before)

            settings.apply(snapshot: [:])
            #expect(settings.snapshot() == before)

            settings.apply(snapshot: ["firstWeekday": "5"])
            #expect(settings.firstWeekday == 5)
            #expect(settings.weightUnit == .lb)
        }
    }

    // MARK: Observation

    @Test("A change made through the object is seen by an observer of any property")
    func observation() throws {
        try withSettings { settings, _ in
            let changes = CallCounter()
            withObservationTracking {
                _ = settings.weightUnit
            } onChange: {
                changes.add()
            }
            #expect(changes.count == 0)
            settings.weightUnit = .lb
            #expect(changes.count == 1)

            // Observation is coarse: any write through the object invalidates every reader.
            let other = CallCounter()
            withObservationTracking {
                _ = settings.timerSoundOn
            } onChange: {
                other.add()
            }
            settings.easyDay = DayKey(year: 2026, month: 3, day: 15)
            #expect(other.count == 1)
        }
    }

    @Test("Every kind of property is observable", arguments: 0..<8)
    func everyPropertyIsObservable(index: Int) throws {
        try withSettings { settings, _ in
            let reads: [(SharedSettings) -> Void] = [
                { _ = $0.firstWeekday },
                { _ = $0.onboardingCompleted },
                { _ = $0.restTimerState },
                { _ = $0.barWeightKg },
                { _ = $0.platesLb },
                { _ = $0.barWeight },
                { _ = $0.plates },
                { _ = $0.snapshot() },
            ]
            let changes = CallCounter()
            withObservationTracking {
                reads[index](settings)
            } onChange: {
                changes.add()
            }
            settings.reload()
            #expect(changes.count == 1)
        }
    }

    @Test("A change made elsewhere is read at once and announced by reload()")
    func outsideChange() throws {
        try withSettings { settings, defaults in
            let changes = CallCounter()
            withObservationTracking {
                _ = settings.easyDay
            } onChange: {
                changes.add()
            }
            // Another process (a widget button, an intent) writes to the shared defaults.
            SharedSettings(defaults: defaults).easyDay = DayKey(year: 2026, month: 3, day: 15)
            #expect(changes.count == 0)
            #expect(settings.easyDay != nil)

            let revision = settings.revision
            settings.reload()
            #expect(changes.count == 1)
            #expect(settings.revision == revision + 1)
        }
    }

    @Test("Every write raises the revision by one")
    func revision() throws {
        try withSettings { settings, _ in
            settings.weightUnit = .lb
            #expect(settings.revision == 1)
            settings.restTimerState = timer
            #expect(settings.revision == 2)
            settings.restTimerState = nil
            #expect(settings.revision == 3)
            settings.resetPlateSetup(for: .kg)
            #expect(settings.revision == 5)
            _ = settings.snapshot()
            _ = settings.plates
            #expect(settings.revision == 5)
        }
    }

    @Test("removeAll goes back to the defaults and leaves other keys of the suite alone")
    func removeAll() throws {
        try withSettings { settings, defaults in
            defaults.set("keep me", forKey: "somethingElse")
            settings.weightUnit = .lb
            settings.firstWeekday = 4
            settings.timerSoundOn = false
            settings.onboardingCompleted = true
            settings.easyDay = DayKey(year: 2026, month: 3, day: 15)
            settings.restTimerState = timer
            settings.barWeightKg = 10
            settings.barWeightLb = 30
            settings.platesKg = []
            settings.platesLb = []

            let changes = CallCounter()
            withObservationTracking {
                _ = settings.onboardingCompleted
            } onChange: {
                changes.add()
            }
            settings.removeAll()
            #expect(changes.count == 1)
            for key in SharedSettings.Key.allCases {
                #expect(defaults.object(forKey: key.rawValue) == nil)
            }
            #expect(defaults.string(forKey: "somethingElse") == "keep me")
            #expect(settings.weightUnit == .kg && settings.firstWeekday == 1 && settings.timerSoundOn)
            #expect(!settings.onboardingCompleted && settings.easyDay == nil && settings.restTimerState == nil)
            #expect(settings.barWeightKg == 20 && settings.barWeightLb == 45)
            #expect(settings.snapshot() == ["weightUnit": "kg", "firstWeekday": "1", "timerSoundOn": "true", "hapticsOn": "true"])
        }
    }
}
