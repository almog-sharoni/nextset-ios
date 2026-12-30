import Foundation
import LiftCore
import Testing
@testable import NextSet

/// The words of the Progress screens (`Features/Progress/ProgressText.swift`) in English and Hebrew,
/// and the screens' reading of a real store.
@MainActor
@Suite("Progress text and store")
struct ProgressTextTests {
    /// 2026-03-15 09:30:00 UTC, the frozen clock of the UI tests.
    static let now = Date(timeIntervalSince1970: 1_773_567_000)

    static var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC") ?? .gmt
        return calendar
    }

    /// The text without the invisible left-to-right isolates.
    private func plain(_ text: String) -> String {
        text.replacingOccurrences(of: LTR.start, with: "").replacingOccurrences(of: LTR.end, with: "")
    }

    private func hasHebrewLetters(_ text: String) -> Bool {
        text.unicodeScalars.contains { (0x05D0...0x05EA).contains($0.value) }
    }

    private func expectBothLanguages(_ make: (DisplayLanguage) -> String, _ what: String) {
        let english = make(.english)
        let hebrew = make(.hebrew)
        #expect(!plain(english).trimmingCharacters(in: .whitespaces).isEmpty && !english.contains("%"), "English of \(what): \(english)")
        #expect(!plain(hebrew).trimmingCharacters(in: .whitespaces).isEmpty && !hebrew.contains("%"), "Hebrew of \(what): \(hebrew)")
        #expect(!hasHebrewLetters(english), "English of \(what) must not be Hebrew: \(english)")
        #expect(hasHebrewLetters(hebrew), "Hebrew of \(what) is missing: \(hebrew)")
    }

    // MARK: Names

    @Test("Metrics, ranges and trends have a name in both languages")
    func names() {
        for metric in ProgressMetric.allCases {
            for loadType in [LoadType.total, .perHand, .assistance] {
                expectBothLanguages({ ProgressText.name(of: metric, loadType: loadType, language: $0) }, "metric \(metric)")
                expectBothLanguages({ ProgressText.spokenName(of: metric, loadType: loadType, language: $0) }, "spoken metric \(metric)")
            }
        }
        #expect(ProgressText.name(of: .topWeight, language: .english) == "Top weight")
        #expect(ProgressText.name(of: .topWeight, loadType: .assistance, language: .english) == "Assistance")
        #expect(ProgressText.name(of: .estimatedOneRepMax, language: .english) == "Est. 1RM")
        #expect(ProgressText.spokenName(of: .estimatedOneRepMax, language: .english) == "Estimated 1RM")
        #expect(ProgressText.name(of: .volume, language: .english) == "Volume")

        #expect(ProgressText.explanation(of: .topWeight, loadType: .total, language: .english) == nil)
        expectBothLanguages({ ProgressText.explanation(of: .estimatedOneRepMax, loadType: .total, language: $0) ?? "" }, "what the estimate is")
        expectBothLanguages({ ProgressText.explanation(of: .volume, loadType: .total, language: $0) ?? "" }, "what the volume is")
        expectBothLanguages({ ProgressText.explanation(of: .volume, loadType: .perHand, language: $0) ?? "" }, "what the volume per hand is")
        #expect(ProgressText.explanation(of: .volume, loadType: .perHand, language: .english)
            != ProgressText.explanation(of: .volume, loadType: .total, language: .english))

        for range in ProgressRange.allCases {
            expectBothLanguages({ ProgressText.name(of: range, language: $0) }, "range \(range)")
            expectBothLanguages({ ProgressText.spokenName(of: range, language: $0) }, "spoken range \(range)")
        }
        #expect(ProgressRange.allCases.map { ProgressText.name(of: $0, language: .english) } == ["3 m", "6 m", "1 y", "All"])
        #expect(Set(ProgressRange.allCases.map { ProgressText.name(of: $0, language: .hebrew) }).count == 4)

        for trend in ProgressTrend.allCases {
            expectBothLanguages({ ProgressText.name(of: trend, language: $0) }, "trend \(trend)")
            #expect(!ProgressText.symbol(of: trend).isEmpty)
        }
        #expect(Set(ProgressTrend.allCases.map(ProgressText.symbol(of:))).count == 3)
    }

    // MARK: Values

    @Test("Values carry their unit and are blank, never zero, when unknown")
    func values() {
        #expect(plain(ProgressText.value(kilograms: 42.5, metric: .topWeight, unit: .kg)) == "42.5 kg")
        #expect(plain(ProgressText.value(kilograms: 42.5, metric: .topWeight, unit: .lb)) == "93.5 lb")
        #expect(plain(ProgressText.value(kilograms: 53.3333, metric: .estimatedOneRepMax, unit: .kg)) == "53.3 kg")
        #expect(plain(ProgressText.value(kilograms: 16_000, metric: .volume, unit: .kg)) == "16,000 kg")
        #expect(plain(ProgressText.value(kilograms: 16_000, metric: .volume, unit: .lb)) == "35,274 lb")
        #expect(ProgressText.value(kilograms: nil, metric: .volume, unit: .kg) == Formatting.blank)
        #expect(ProgressText.value(kilograms: 42.5, metric: .topWeight, unit: .kg).hasPrefix(LTR.start))

        #expect(ProgressText.spokenValue(kilograms: 42.5, metric: .topWeight, unit: .kg, language: .english) == "42.5 kilograms")
        #expect(ProgressText.spokenValue(kilograms: 42.5, metric: .topWeight, unit: .lb, language: .english) == "93.5 pounds")
        expectBothLanguages({ ProgressText.spokenValue(kilograms: 42.5, metric: .topWeight, unit: .kg, language: $0) }, "spoken value")
        expectBothLanguages({ ProgressText.spokenValue(kilograms: nil, metric: .topWeight, unit: .kg, language: $0) }, "spoken unknown value")

        #expect(plain(ProgressText.change(5, metric: .topWeight, unit: .kg) ?? "") == "+5 kg")
        #expect(plain(ProgressText.change(-2.5, metric: .topWeight, unit: .lb) ?? "") == "\u{2212}2.5 lb")
        #expect(plain(ProgressText.change(0, metric: .volume, unit: .kg) ?? "") == "0 kg")
        #expect(ProgressText.change(nil, metric: .topWeight, unit: .kg) == nil)

        #expect(plain(ProgressText.topSet(kilograms: 42.5, reps: 10, unit: .kg)) == "42.5 kg × 10")
        #expect(plain(ProgressText.topSet(kilograms: 42.5, reps: nil, unit: .kg)) == "42.5 kg × –")
        #expect(ProgressText.topSet(kilograms: nil, reps: 10, unit: .kg) == Formatting.blank)
    }

    @Test("The header of the chart shows the top set for the top weight and the value otherwise")
    func headlines() {
        let point = ProgressChartPoint(
            id: UUID(), date: Self.now, value: 42.5, kilograms: 42.5, repsAtTopWeight: 10, isDeload: false, segment: 0
        )
        #expect(plain(ProgressText.headline(of: point, metric: .topWeight, unit: .kg)) == "42.5 kg × 10")
        #expect(plain(ProgressText.headline(of: point, metric: .topWeight, unit: .lb)) == "93.5 lb × 10")
        #expect(plain(ProgressText.headline(of: point, metric: .estimatedOneRepMax, unit: .kg)) == "42.5 kg")
        #expect(ProgressText.spokenHeadline(of: point, metric: .topWeight, unit: .kg, language: .english) == "42.5 kilograms, 10 reps")

        let light = ProgressChartPoint(
            id: UUID(), date: Self.now, value: 30, kilograms: 30, repsAtTopWeight: 8, isDeload: true, segment: 0
        )
        #expect(ProgressText.spokenHeadline(of: light, metric: .topWeight, unit: .kg, language: .english) == "30 kilograms, 8 reps, Lighter week")
        expectBothLanguages({ ProgressText.spokenHeadline(of: light, metric: .topWeight, unit: .kg, language: $0) }, "spoken lighter week")
    }

    @Test("Standing records read as a set or as an estimate")
    func records() throws {
        let sample = ProgressSamples.year(now: Self.now)
        let progress = ExerciseProgress(exercise: sample.exercise, history: sample.history)
        let heaviest = try #require(progress.records.heaviestWeight)
        #expect(plain(ProgressText.value(of: heaviest, unit: .kg)).hasPrefix("102.5 kg × "))
        #expect(plain(ProgressText.value(of: heaviest, unit: .lb)).hasPrefix("226 lb × "))
        #expect(ProgressText.spokenValue(of: heaviest, unit: .kg, language: .english).hasPrefix("102.5 kilograms, "))
        expectBothLanguages({ ProgressText.spokenValue(of: heaviest, unit: .kg, language: $0) }, "spoken record")

        let estimate = try #require(progress.records.bestE1RM)
        let text = plain(ProgressText.value(of: estimate, unit: .kg))
        #expect(text.hasSuffix(" kg"))
        #expect(!text.contains("×"))
        // One decimal at most.
        let number = text.dropLast(3)
        #expect((number.split(separator: ".").last?.count ?? 0) <= 1 || !number.contains("."))
        #expect(ProgressText.spokenValue(of: estimate, unit: .kg, language: .english).hasSuffix(" kilograms"))
    }

    // MARK: List

    @Test("Rows and recent records read in both languages")
    func listTexts() throws {
        let samples = ProgressSamples.all(now: Self.now)
        let overview = ProgressOverview(
            history: samples.flatMap(\.history).sorted { $0.startedAt < $1.startedAt },
            exercises: Dictionary(samples.map { ($0.exercise.id, $0.exercise) }, uniquingKeysWith: { _, last in last }),
            now: Self.now
        )
        let squat = try #require(overview.rows.first { $0.id == samples[0].exercise.id })
        let english = ProgressText.spokenRow(squat, unit: .kg, now: Self.now, calendar: Self.calendar, language: .english)
        #expect(english.hasPrefix("Barbell Back Squat, 102.5 kilograms, "))
        #expect(english.contains("Yesterday"))
        expectBothLanguages({ ProgressText.spokenRow(squat, unit: .lb, now: Self.now, calendar: Self.calendar, language: $0) }, "spoken row")

        // A row without a weight says so and does not read reps.
        let gaps = ProgressSamples.gaps(now: Self.now)
        let ticksOnly = ProgressOverview(
            history: Array(gaps.history.prefix(7)), exercises: [gaps.exercise.id: gaps.exercise], now: Self.now
        )
        let row = try #require(ticksOnly.rows.first)
        let spoken = ProgressText.spokenRow(row, unit: .kg, now: Self.now, calendar: Self.calendar, language: .english)
        #expect(spoken.contains("Weight not recorded"))
        #expect(!spoken.contains("reps"))

        let record = try #require(overview.recentRecords.first)
        let line = plain(ProgressText.line(for: record, unit: .kg, language: .english))
        #expect(line.contains(" · "))
        #expect(line.contains("kg"))
        expectBothLanguages({ ProgressText.line(for: record, unit: .kg, language: $0) }, "record line")
        expectBothLanguages(
            { ProgressText.spokenLine(for: record, unit: .kg, now: Self.now, calendar: Self.calendar, language: $0) },
            "spoken record line"
        )
        #expect(ProgressText.spokenLine(for: record, unit: .kg, now: Self.now, calendar: Self.calendar, language: .english)
            .hasPrefix(record.exercise.name))

        #expect(ProgressText.sessionCount(1, language: .english) == "1 session")
        #expect(ProgressText.sessionCount(12, language: .english) == "12 sessions")
        expectBothLanguages({ ProgressText.sessionCount(1, language: $0) }, "one session")
        expectBothLanguages({ ProgressText.sessionCount(12, language: $0) }, "sessions")
    }

    @Test("Axis dates are short: day and month, a month, month and year, or a year")
    func axisDates() {
        let date = Date(timeIntervalSince1970: 1_772_928_000) // 2026-03-08 00:00 UTC
        func label(_ labels: ProgressDateAxis.Labels, _ language: DisplayLanguage = .english) -> String {
            ProgressText.axisDate(date, labels: labels, calendar: Self.calendar, language: language)
        }
        #expect(label(.dayAndMonth).contains("8") && label(.dayAndMonth).contains("Mar"))
        #expect(label(.month) == "Mar")
        #expect(label(.monthAndYear).contains("Mar") && label(.monthAndYear).contains("2026") && !label(.monthAndYear).contains("8"))
        #expect(label(.year) == "2026")
        for labels in ProgressDateAxis.Labels.allCases where labels != .year {
            #expect(hasHebrewLetters(label(labels, .hebrew)), "Hebrew of \(labels)")
        }
        #expect(label(.year, .hebrew).contains("2026"))
    }

    @Test("A shown line gets the reading direction of the language")
    func readingDirection() throws {
        // In Hebrew "Est. 1RM" starts with Latin letters; the mark in front keeps it right to left.
        let hebrew = ProgressText.name(of: .estimatedOneRepMax, language: .hebrew)
        #expect(ProgressText.inReadingDirection(hebrew, language: .hebrew) == ProgressText.rightToLeftMark + hebrew)
        #expect(ProgressText.inReadingDirection("Est. 1RM", language: .english) == "Est. 1RM")

        let squat = ProgressSamples.year(now: Self.now)
        let overview = ProgressOverview(history: squat.history, exercises: [squat.exercise.id: squat.exercise], now: Self.now)
        let record = try #require(overview.recentRecords.first)
        #expect(ProgressText.line(for: record, unit: .kg, language: .hebrew).hasPrefix(ProgressText.rightToLeftMark))
        #expect(!ProgressText.line(for: record, unit: .kg, language: .english).contains(ProgressText.rightToLeftMark))
    }

    // MARK: Layout

    @Test("Chips wrap to a new row when the next one does not fit")
    func chipRows() {
        let chip = CGSize(width: 100, height: 44)
        let one = ChipFlow.rows(of: [chip, chip, chip], width: 320, spacing: 8)
        #expect(one.map(\.indices) == [[0, 1, 2]])
        #expect(one.first?.width == 316)
        let two = ChipFlow.rows(of: [chip, chip, chip], width: 300, spacing: 8)
        #expect(two.map(\.indices) == [[0, 1], [2]])
        #expect(two.map(\.height) == [44, 44])
        // A chip wider than the container is a row of its own, as wide as the container.
        let wide = ChipFlow.rows(of: [CGSize(width: 500, height: 60), chip], width: 300, spacing: 8)
        #expect(wide.map(\.indices) == [[0], [1]])
        #expect(wide.first?.width == 300)
        #expect(ChipFlow.rows(of: [], width: 300, spacing: 8).isEmpty)
        // Without a limit everything is one row.
        #expect(ChipFlow.rows(of: [chip, chip, chip, chip], width: .infinity, spacing: 8).count == 1)
    }

    @Test("A session of the set history reads its day, workout and sets")
    func spokenSession() throws {
        let sample = ProgressSamples.year(now: Self.now)
        let progress = ExerciseProgress(exercise: sample.exercise, history: sample.history)
        let last = try #require(progress.sessions.first)
        let english = ExerciseSessionCard.spoken(last, now: Self.now, unit: .kg, calendar: Self.calendar, language: .english)
        #expect(english.hasPrefix("Yesterday, Lower B, "))
        #expect(english.contains("102.5 kilograms"))
        #expect(english.contains("Warm-up"))
        let hebrew = ExerciseSessionCard.spoken(last, now: Self.now, unit: .lb, calendar: Self.calendar, language: .hebrew)
        #expect(hasHebrewLetters(hebrew))
        #expect(!hebrew.contains("%"))
        let light = try #require(progress.sessions.first { $0.isDeload })
        #expect(ExerciseSessionCard.spoken(light, now: Self.now, unit: .kg, calendar: Self.calendar, language: .english).contains("Lighter week"))
    }

    // MARK: Store

    @Test("The screens read the exercise, its series and the list from the store")
    func readsTheStore() throws {
        let world = try StoreWorld()
        let ids = IDSource()
        let first = try world.logSession(at: Sample.base, ids: ids, weight: 40, reps: 8)
        let second = try world.logSession(at: Sample.base.addingTimeInterval(week), ids: ids, weight: 42.5, reps: 8)
        let now = Sample.base.addingTimeInterval(week + 86_400)
        let exerciseID = try #require(second.orderedExercises.first?.exerciseID)

        let progress = try #require(try ExerciseDetailView.progress(of: exerciseID, exercises: world.exercises, workouts: world.workouts))
        #expect(progress.exercise.id == exerciseID)
        #expect(progress.series.map(\.workoutID) == [first.id, second.id])
        #expect(progress.sessions.map(\.workoutID) == [second.id, first.id])
        #expect(!progress.records.isEmpty)
        let chart = progress.chart(metric: .topWeight, range: .all, unit: .kg, now: now, calendar: Self.calendar)
        #expect(chart.points.count == 2)
        #expect(chart.points.map(\.id) == [first.id, second.id])
        #expect((chart.change ?? 0) >= 0)

        let missing = try ExerciseDetailView.progress(of: Sample.id(987_654), exercises: world.exercises, workouts: world.workouts)
        #expect(missing?.exercise.id == nil)

        let overview = try ProgressRootView.overview(exercises: world.exercises, workouts: world.workouts, now: now)
        #expect(overview.rows.count == second.orderedExercises.count)
        #expect(overview.rows.allSatisfy { $0.sessionCount == 2 && $0.lastDate == second.startedAt })
        #expect(overview.rows.contains { $0.id == exerciseID })
        #expect(!overview.muscleGroups.isEmpty)

        // Without history there is nothing to list.
        let empty = try StoreWorld()
        let nothing = try ProgressRootView.overview(exercises: empty.exercises, workouts: empty.workouts, now: now)
        #expect(nothing.rows.isEmpty)
        #expect(nothing.recentRecords.isEmpty)
        let unused = try #require(try empty.library().first)
        let untouched = try #require(try ExerciseDetailView.progress(of: unused.id, exercises: empty.exercises, workouts: empty.workouts))
        #expect(untouched.sessions.isEmpty)
        #expect(untouched.metrics == [.topWeight])
    }
}
