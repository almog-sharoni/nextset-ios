import Foundation
import LiftCore
import Testing
@testable import NextSet

/// The sets of a past workout in words (`Features/History/PastSetWords.swift`) and the closed row of "Change a set".
@MainActor
@Suite("History past sets")
struct HistoryPastSetTests {
    private static func set(
        _ number: Int, _ weight: Double?, _ reps: Int?, rir: Double? = 2, type: SetType = .working
    ) -> SetRecord {
        SetRecord(
            id: ProgressSamples.id(600 + number), order: number, type: type, weightKg: weight, reps: reps, rir: rir,
            completedAt: Date(timeIntervalSince1970: 1_000), updatedAt: Date(timeIntervalSince1970: 1_000)
        )
    }

    private func plain(_ text: String) -> String {
        text.replacing("\u{00A0}", with: " ").unicodeScalars
            .filter { !(0x2066...0x2069).contains($0.value) }.map(String.init).joined()
    }

    private let press = ProgressSamples.exercise(
        21, name: "Leg Press", muscleGroup: .quads, equipment: .machine, loadType: .total, step: 5
    )

    @Test("Sets with the same weight, kind and answer share one line")
    func grouping() {
        let sets = [
            Self.set(0, 35, 15), Self.set(1, 35, 15), Self.set(2, 35, 14),
            Self.set(3, 35, 12, rir: 1), Self.set(4, 30, 12, rir: 1), Self.set(5, 30, 12, rir: 1, type: .drop),
        ]
        let groups = PastSetWords.groups(sets)
        #expect(groups.map(\.count) == [3, 1, 1, 1])
        let lines = groups.map { plain(PastSetWords.line($0, exercise: press, unit: .kg, language: .english)) }
        #expect(lines == ["35 kg × 15, 15, 14", "35 kg × 12", "30 kg × 12", "30 kg × 12, Drop set"])
        // Only neighbours: the order of the workout is kept.
        #expect(PastSetWords.groups([Self.set(0, 35, 8), Self.set(1, 40, 8), Self.set(2, 35, 8)]).count == 3)
        #expect(PastSetWords.groups([Self.set(0, nil, 8), Self.set(1, 0, 8)]).count == 2, "Unknown is not zero")
        #expect(PastSetWords.groups([]).isEmpty)
    }

    @Test("Own body and help read as they should")
    func forms() {
        let pullUp = ProgressSamples.exercise(
            22, name: "Push-up", muscleGroup: .chest, equipment: .bodyweight, loadType: .total, step: 2.5
        )
        let own = [Self.set(0, 0, 12), Self.set(1, 0, 10)]
        #expect(plain(PastSetWords.line(own, exercise: pullUp, unit: .kg, language: .english)) == "12, 10 reps")
        #expect(plain(PastSetWords.line(own, exercise: pullUp, unit: .kg, language: .hebrew)) == "12, 10 חזרות")
        let helped = ProgressSamples.exercise(
            23, name: "Assisted Dip", muscleGroup: .triceps, equipment: .machine, loadType: .assistance, step: 5
        )
        let sets = [Self.set(0, 25, 8), Self.set(1, 25, nil)]
        #expect(plain(PastSetWords.line(sets, exercise: helped, unit: .kg, language: .english)) == "25 kg of help × 8, –")
    }

    @Test("What was still possible, in both languages")
    func answers() {
        func both(_ rir: Double?) -> [String?] {
            [PastSetWords.answer(rir, language: .english), PastSetWords.answer(rir, language: .hebrew).map(plain)]
        }
        #expect(both(0) == ["could do no more", "לא נשאר כוח לעוד"])
        #expect(both(1) == ["could do 1 more", "נשאר כוח לעוד אחת"])
        #expect(both(2) == ["could do 2 more", "נשאר כוח לעוד 2"])
        #expect(both(3) == ["could do 3 more", "נשאר כוח לעוד 3"])
        #expect(both(4) == ["could do 4+ more", "נשאר כוח לעוד 4+"])
        #expect(both(1.5) == ["could do 1 or 2 more", "נשאר כוח לעוד 1 או 2"])
        #expect(both(nil) == [nil, nil])
    }

    @Test("The closed row of a set says its kind and answer")
    func summary() {
        #expect(PastSetSheet.summary(Self.set(0, 35, 12), language: .english) == "Normal · could do 2 more")
        #expect(PastSetSheet.summary(Self.set(0, 35, 12, rir: nil, type: .drop), language: .english) == "Drop set")
        #expect(PastSetSheet.summary(Self.set(0, 20, 12, type: .warmup), language: .english) == "Warm-up")
        #expect(PastSetSheet.kindLine(.drop, language: .english) == "Less weight, no pause")
        #expect(PastSetSheet.kindLine(.failure, language: .hebrew) == "לא הייתה אפשרות לעוד חזרה")
        #expect(PastSetSheet.kindLine(.working, language: .english) == nil)
    }
}
