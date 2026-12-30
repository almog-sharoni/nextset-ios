import Foundation
import LiftCore
import LiftData
import Testing
@testable import NextSet

/// The Body tab (docs/DESIGN.md 4.5): what the screen shows is what LiftCore `Trend` computes, the
/// chart draws only what was measured, and the sheets store exactly what was typed.
@MainActor
@Suite("Body")
struct BodyFeatureTests {
    /// 2027-02-10 10:00 UTC, a Wednesday.
    private let now = Date(timeIntervalSince1970: 1_802_253_600)

    private var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC")!
        calendar.firstWeekday = 1
        return calendar
    }

    private func hasHebrewLetters(_ text: String) -> Bool {
        text.unicodeScalars.contains { (0x05D0...0x05EA).contains($0.value) }
    }

    /// A weigh-in `daysAgo` days before `now`, at 07:00.
    private func weighIn(_ kilograms: Double, daysAgo: Int, approximate: Bool = false, number: Int? = nil) -> BodyMeasurementRecord {
        let day = calendar.startOfDay(for: now).addingTimeInterval(-Double(daysAgo) * 86_400)
        return BodyMeasurementRecord(
            id: Sample.id(number ?? 1_000 + daysAgo),
            date: day.addingTimeInterval(7 * 3_600),
            kind: .weight,
            value: kilograms,
            isApproximate: approximate,
            updatedAt: now
        )
    }

    private func waistEntry(_ centimetres: Double, daysAgo: Int) -> BodyMeasurementRecord {
        let day = calendar.startOfDay(for: now).addingTimeInterval(-Double(daysAgo) * 86_400)
        return BodyMeasurementRecord(
            id: Sample.id(2_000 + daysAgo),
            date: day.addingTimeInterval(7 * 3_600),
            kind: .waist,
            value: centimetres,
            updatedAt: now
        )
    }

    private func makeGoal(min: Double? = 79, max: Double? = 81, daysAhead: Int? = 70) -> GoalRecord {
        GoalRecord(
            targetMinKg: min,
            targetMaxKg: max,
            targetDate: daysAhead.map { calendar.startOfDay(for: now).addingTimeInterval(Double($0) * 86_400) },
            updatedAt: now
        )
    }

    // MARK: Snapshot and header

    @Test("The snapshot holds LiftCore's numbers for the fixtures, newest weigh-in first")
    func snapshotMatchesLiftCore() throws {
        let contents = TestFixtures.syntheticHistory(now: now, calendar: calendar)
        let goal = try #require(contents.goals.first)
        let snapshot = BodySnapshot.make(measurements: contents.bodyMeasurements, goal: goal, now: now, calendar: calendar)

        let summary = Trend.weightSummary(measurements: contents.bodyMeasurements, goal: goal, now: now, calendar: calendar)
        #expect(snapshot.summary == summary)
        #expect(snapshot.waist == Trend.waistSummary(measurements: contents.bodyMeasurements, now: now, calendar: calendar))
        #expect(snapshot.series == Trend.rollingAverages(contents.bodyMeasurements, now: now, calendar: calendar))
        #expect(snapshot.weights.count == contents.bodyMeasurements.filter { $0.kind == .weight }.count)
        #expect(snapshot.waists.count == contents.bodyMeasurements.filter { $0.kind == .waist }.count)
        #expect(snapshot.weights.map(\.date) == snapshot.weights.map(\.date).sorted(by: >))
        #expect(snapshot.lastWeight?.date == contents.bodyMeasurements.filter { $0.kind == .weight }.map(\.date).max())

        // The header: the average to one decimal in the display unit, the rates as signed changes.
        let average = try #require(summary.currentAverageKg)
        #expect(BodyText.averageNumber(average, unit: .kg) == Formatting.number(average, maxDecimals: 1))
        #expect(
            BodyText.averageNumber(average, unit: .lb)
                == Formatting.number(Units.convert(average, from: .kg, to: .lb), maxDecimals: 1)
        )
        #expect(BodyText.average(average, unit: .kg) == LTR.isolate("\(Formatting.number(average, maxDecimals: 1)) kg"))
        #expect(BodyText.spokenAverage(average, unit: .kg, language: .english).hasSuffix("kilograms"))
        #expect(BodyText.spokenAverage(average, unit: .lb, language: .english).hasSuffix("pounds"))

        // The fixtures are enough to judge: nothing is missing, and the line is LiftCore's judgement.
        #expect(summary.judgement != .insufficientData)
        #expect(summary.weeklyRateKg != nil)
        #expect(summary.neededWeeklyRateKg != nil)
        #expect(BodyText.missing(in: summary, calendar: calendar, now: now, language: .english).isEmpty)
        #expect(
            TrendPresenter.line(for: summary, language: .english)
                == TrendPresenter.line(for: summary.judgement, insufficiency: nil, language: .english)
        )
        let basis = try #require(BodyText.basis(of: summary, language: .english))
        #expect(basis.contains(String(summary.current.measurementCount)))
        #expect(basis.contains("approximate") == (summary.current.approximateCount > 0))
    }

    @Test("Without an average the header is blank, never zero")
    func blankAverage() {
        #expect(BodyText.averageNumber(nil, unit: .kg) == Formatting.blank)
        #expect(BodyText.average(nil, unit: .lb) == Formatting.blank)
        #expect(BodyText.spokenAverage(nil, unit: .kg, language: .english) == "Not enough data yet")
        #expect(hasHebrewLetters(BodyText.spokenAverage(nil, unit: .kg, language: .hebrew)))
        #expect(BodyText.rate(nil, unit: .kg) == Formatting.blank)
        #expect(BodyText.rate(-0.184, unit: .kg) == LTR.isolate("\u{2212}0.18 kg"))
        #expect(BodyText.rate(0.25, unit: .kg) == LTR.isolate("+0.25 kg"))
        #expect(BodyText.rate(-0.001, unit: .kg) == LTR.isolate("0 kg"))
        #expect(BodyText.rate(-0.5, unit: .lb) == LTR.isolate("\u{2212}1.1 lb"))
    }

    @Test("One weigh-in alone never decides the wording, whatever its value")
    func singleWeighInDoesNotJudge() {
        let goal = makeGoal()
        var lines: Set<String> = []
        var missing: Set<[String]> = []
        // Below the range, inside it and far above it: the judgement is made on averages of at least
        // two days, so the line and what is missing are the same every time.
        for value in [60.0, 80.0, 120.0] {
            let snapshot = BodySnapshot.make(measurements: [weighIn(value, daysAgo: 0)], goal: goal, now: now, calendar: calendar)
            #expect(snapshot.summary.judgement == .insufficientData)
            lines.insert(TrendPresenter.line(for: snapshot.summary, language: .english))
            missing.insert(BodyText.missing(in: snapshot.summary, calendar: calendar, now: now, language: .english))
        }
        #expect(lines.count == 1)
        #expect(missing.count == 1)
        let sentence = missing.first?.first ?? ""
        #expect(sentence.contains(String(Trend.minimumDaysPerWindow)))
        #expect(sentence.contains("So far: 1"))

        // A second weigh-in on the same day does not make a second day.
        let sameDay = BodySnapshot.make(
            measurements: [weighIn(80, daysAgo: 0), weighIn(80.4, daysAgo: 0, number: 77)],
            goal: goal, now: now, calendar: calendar
        )
        #expect(sameDay.summary.judgement == .insufficientData)
        #expect(BodyText.basis(of: sameDay.summary, language: .english) == "From 2 weigh-ins")
        #expect(BodyText.basis(of: BodySnapshot.make(
            measurements: [weighIn(80, daysAgo: 0, approximate: true)], goal: goal, now: now, calendar: calendar
        ).summary, language: .english) == "From 1 weigh-in · Includes approximate weigh-ins")
    }

    @Test("When data is missing the screen says what is missing, in both languages")
    func missingLines() {
        // Nothing at all.
        let empty = BodySnapshot.make(measurements: [], goal: nil, now: now, calendar: calendar)
        #expect(empty.summary.judgement == .insufficientData)
        #expect(BodyText.basis(of: empty.summary) == nil)
        #expect(BodyText.missing(in: empty.summary, calendar: calendar, now: now, language: .english)
            == ["Log a weight to see your 7-day average."])

        // Old weigh-ins only: the last one is named.
        let old = BodySnapshot.make(
            measurements: [weighIn(82, daysAgo: 20), weighIn(81.8, daysAgo: 18)], goal: makeGoal(), now: now, calendar: calendar
        )
        let oldLines = BodyText.missing(in: old.summary, calendar: calendar, now: now, language: .english)
        #expect(oldLines.count == 1)
        #expect(oldLines.first?.hasPrefix("Log a weight to see your 7-day average again. Last weigh-in: ") == true)

        // This week is there, the week before is not: no rate.
        let thisWeek = [weighIn(82, daysAgo: 0), weighIn(82.2, daysAgo: 2), weighIn(82.4, daysAgo: 4)]
        let noRate = BodySnapshot.make(measurements: thisWeek, goal: makeGoal(), now: now, calendar: calendar)
        #expect(noRate.summary.weeklyRateKg == nil)
        let noRateLines = BodyText.missing(in: noRate.summary, calendar: calendar, now: now, language: .english)
        #expect(noRateLines.count == 1)
        #expect(noRateLines.first?.hasPrefix("The weekly rate compares") == true)
        #expect(noRateLines.first?.hasSuffix("have 0.") == true)

        // Both weeks are there; the goal is what is missing.
        let twoWeeks = thisWeek + [weighIn(82.8, daysAgo: 8), weighIn(83, daysAgo: 10)]
        let noGoal = BodySnapshot.make(measurements: twoWeeks, goal: nil, now: now, calendar: calendar)
        #expect(noGoal.summary.weeklyRateKg != nil)
        #expect(BodyText.missing(in: noGoal.summary, calendar: calendar, now: now, language: .english)
            == ["Set a goal weight to see the rate you need."])
        let noDate = BodySnapshot.make(measurements: twoWeeks, goal: makeGoal(daysAhead: nil), now: now, calendar: calendar)
        #expect(BodyText.missing(in: noDate.summary, calendar: calendar, now: now, language: .english)
            == ["Add a target date to your goal to see the rate you need."])
        let passed = BodySnapshot.make(measurements: twoWeeks, goal: makeGoal(daysAhead: -3), now: now, calendar: calendar)
        #expect(BodyText.missing(in: passed.summary, calendar: calendar, now: now, language: .english)
            == ["Choose a new target date to see the rate you need."])
        let complete = BodySnapshot.make(measurements: twoWeeks, goal: makeGoal(), now: now, calendar: calendar)
        #expect(BodyText.missing(in: complete.summary, calendar: calendar, now: now, language: .english).isEmpty)
        #expect(complete.summary.judgement != .insufficientData)

        for summary in [empty, old, noRate, noGoal, noDate, passed].map(\.summary) {
            let hebrew = BodyText.missing(in: summary, calendar: calendar, now: now, language: .hebrew)
            #expect(!hebrew.isEmpty)
            #expect(hebrew.allSatisfy(hasHebrewLetters))
        }
    }

    @Test("Every judgement has a symbol of its own next to its words")
    func judgementSymbols() {
        let symbols = TrendJudgement.allCases.map { BodyText.symbol(for: $0) }
        #expect(Set(symbols).count == TrendJudgement.allCases.count)
        #expect(symbols.allSatisfy { !$0.isEmpty })
    }

    // MARK: Texts

    @Test("Goal range, days left, centimetres and the time of an entry")
    func texts() {
        #expect(BodyText.goalRange(minKg: 79, maxKg: 81, unit: .kg) == LTR.isolate("79\(Formatting.rangeSeparator)81 kg"))
        #expect(BodyText.goalRange(minKg: 80, maxKg: 80, unit: .kg) == LTR.isolate("80 kg"))
        #expect(BodyText.goalRange(minKg: nil, maxKg: 81, unit: .kg) == LTR.isolate("81 kg"))
        #expect(BodyText.goalRange(minKg: nil, maxKg: nil, unit: .kg) == Formatting.blank)
        #expect(BodyText.goalRange(minKg: 79, maxKg: 81, unit: .lb).hasSuffix("lb" + LTR.end))

        #expect(BodyText.daysLeft(nil) == nil)
        #expect(BodyText.daysLeft(70, language: .english) == "70 days left")
        #expect(BodyText.daysLeft(1, language: .english) == "1 day left")
        #expect(BodyText.daysLeft(0, language: .english) == "The target date has passed")
        #expect(hasHebrewLetters(BodyText.daysLeft(70, language: .hebrew) ?? ""))
        #expect(hasHebrewLetters(BodyText.daysLeft(1, language: .hebrew) ?? ""))

        #expect(BodyText.centimetres(88.5) == LTR.isolate("88.5 cm"))
        #expect(BodyText.centimetres(nil) == Formatting.blank)
        #expect(BodyText.signedCentimetres(-1.5) == LTR.isolate("\u{2212}1.5 cm"))
        #expect(BodyText.signedCentimetres(0.5) == LTR.isolate("+0.5 cm"))
        #expect(BodyText.signedCentimetres(0) == LTR.isolate("0 cm"))
        #expect(BodyText.signedCentimetres(nil) == Formatting.blank)
        #expect(BodyText.spokenCentimetres(88.5, language: .english) == "88.5 centimeters")
        #expect(hasHebrewLetters(BodyText.spokenCentimetres(88.5, language: .hebrew)))

        // A waist stays in cm whatever the weight unit is.
        let waist = waistEntry(88.5, daysAgo: 3)
        #expect(BodyText.value(of: waist, unit: .lb) == LTR.isolate("88.5 cm"))
        let weight = weighIn(82.4, daysAgo: 1, approximate: true)
        #expect(BodyText.value(of: weight, unit: .kg) == WeightDisplay.text(82.4, unit: .kg, purpose: .body))
        let spoken = BodyText.spokenEntry(weight, unit: .kg, now: now, calendar: calendar, language: .english)
        #expect(spoken.contains("Approximate"))
        #expect(spoken.contains("Yesterday"))

        let when = BodyEntryRow.when(weight.date, now: now, calendar: calendar, language: .english)
        #expect(when.hasPrefix("Yesterday · "))
        #expect(when.contains("7:00") || when.contains("07:00"))
    }

    @Test("The list of all entries is grouped by month, newest first")
    func months() {
        // 10 February: 5 days back is 5 February, 15 and 30 days back are in January.
        let entries = [weighIn(82, daysAgo: 0), weighIn(82.1, daysAgo: 5), weighIn(82.5, daysAgo: 15), weighIn(83, daysAgo: 30)]
        let months = BodyEntriesView.months(of: entries, calendar: calendar)
        #expect(months.map(\.measurements.count) == [2, 2])
        #expect(months.flatMap(\.measurements) == entries)
        #expect(BodyEntriesView.title(of: months[0], calendar: calendar, language: .english) == "February 2027")
        #expect(BodyEntriesView.title(of: months[1], calendar: calendar, language: .english) == "January 2027")
        #expect(BodyEntriesView.months(of: [], calendar: calendar).isEmpty)
    }

    // MARK: Chart

    @Test("The chart draws the weigh-ins of the fixtures and nothing that was not measured")
    func chartOfFixtures() throws {
        let contents = TestFixtures.syntheticHistory(now: now, calendar: calendar)
        let goal = try #require(contents.goals.first)
        let snapshot = BodySnapshot.make(measurements: contents.bodyMeasurements, goal: goal, now: now, calendar: calendar)
        let daily = Trend.dailyWeights(contents.bodyMeasurements, calendar: calendar)
        let byDay = Dictionary(uniqueKeysWithValues: daily.map { ($0.day, $0) })

        let all = BodyChartModel.make(
            series: snapshot.series, summary: snapshot.summary, goal: goal, range: .all, unit: .kg, calendar: calendar
        )
        // One point per day with a weigh-in, with that day's value; no other points.
        #expect(all.points.map(\.day) == daily.map(\.day))
        for point in all.points {
            let day = try #require(byDay[point.day])
            #expect(point.value == day.valueKg)
            #expect(point.isApproximate == day.isApproximate)
            #expect(point.date == point.day.startDate(in: calendar))
        }
        #expect(all.hasApproximatePoints == daily.contains(where: \.isApproximate))
        // The line is LiftCore's seven-day average, day by day.
        let averages = snapshot.series.compactMap { point in point.averageKg.map { (point.day, $0) } }
        #expect(all.averages.map(\.day) == averages.map(\.0))
        #expect(all.averages.map(\.value) == averages.map(\.1))
        // The goal: band and date.
        let lowest = try #require(goal.targetMinKg)
        let highest = try #require(goal.targetMaxKg)
        #expect(all.goalBand == lowest...highest)
        let targetDay = DayKey(try #require(goal.targetDate), calendar: calendar)
        #expect(all.goalDate == targetDay.startDate(in: calendar))
        // Everything drawn is inside the axes.
        for model in BodyChartRange.allCases.map({ range in
            BodyChartModel.make(series: snapshot.series, summary: snapshot.summary, goal: goal, range: range, unit: .kg, calendar: calendar)
        }) {
            #expect(model.points.allSatisfy { model.xDomain.contains($0.date) && model.yDomain.contains($0.value) })
            #expect(model.averages.allSatisfy { model.xDomain.contains($0.date) && model.yDomain.contains($0.value) })
            let band = try #require(model.goalBand)
            #expect(model.yDomain.lowerBound <= band.lowerBound && model.yDomain.upperBound >= band.upperBound)
            if let goalDate = model.goalDate {
                #expect(model.xDomain.contains(goalDate))
            }
            #expect(model.yDomain.upperBound - model.yDomain.lowerBound >= BodyChartModel.minimumSpan)
        }
    }

    @Test("The time axis names at most three days, none at the right edge", arguments: [15, 16, 32, 93, 184, 400, 1500])
    func axisDates(span: Int) throws {
        let start = now
        let end = try #require(calendar.date(byAdding: .day, value: span, to: start))
        let dates = BodyChartModel.axisDates(in: start...end, calendar: calendar)
        #expect((2...3).contains(dates.count))
        #expect(dates == dates.sorted())
        #expect(dates.allSatisfy { $0 > start && $0.timeIntervalSince(start) <= end.timeIntervalSince(start) * 0.76 })
    }

    @Test("The period decides how far back the chart looks and whether the goal date is in view")
    func chartRanges() throws {
        let measurements = stride(from: 0, through: 120, by: 3).map { weighIn(84 - Double(120 - $0) * 0.02, daysAgo: $0) }
        let goal = makeGoal(daysAhead: 70)
        let snapshot = BodySnapshot.make(measurements: measurements, goal: goal, now: now, calendar: calendar)
        let today = snapshot.summary.today
        func model(_ range: BodyChartRange) -> BodyChartModel {
            BodyChartModel.make(series: snapshot.series, summary: snapshot.summary, goal: goal, range: range, unit: .kg, calendar: calendar)
        }

        let month = model(.month)
        #expect(month.points.allSatisfy { $0.day >= today.adding(days: -30) })
        #expect(month.points.count == 11)
        // 70 days ahead is further than a month looks back: the rule would squeeze the data.
        #expect(month.goalDate == nil)
        #expect(month.xDomain.upperBound == today.adding(days: 1).startDate(in: calendar))

        let threeMonths = model(.threeMonths)
        #expect(threeMonths.points.count == 31)
        #expect(threeMonths.goalDate == today.adding(days: 70).startDate(in: calendar))
        #expect(threeMonths.xDomain.upperBound == today.adding(days: 71).startDate(in: calendar))

        let all = model(.all)
        #expect(all.points.count == measurements.count)
        #expect(all.goalDate != nil)
        #expect(all.xDomain.lowerBound == today.adding(days: -121).startDate(in: calendar))

        // A goal date that has passed but lies inside the period stays in view.
        let passed = makeGoal(daysAhead: -10)
        let passedSnapshot = BodySnapshot.make(measurements: measurements, goal: passed, now: now, calendar: calendar)
        let passedModel = BodyChartModel.make(
            series: passedSnapshot.series, summary: passedSnapshot.summary, goal: passed, range: .month, unit: .kg, calendar: calendar
        )
        #expect(passedModel.goalDate == today.adding(days: -10).startDate(in: calendar))

        // No goal: no band, no rule.
        let plain = BodySnapshot.make(measurements: measurements, goal: nil, now: now, calendar: calendar)
        let plainModel = BodyChartModel.make(
            series: plain.series, summary: plain.summary, goal: nil, range: .all, unit: .kg, calendar: calendar
        )
        #expect(plainModel.goalBand == nil)
        #expect(plainModel.goalDate == nil)
    }

    @Test("A gap breaks the average line; days without a weigh-in get no point")
    func chartGaps() {
        let measurements = [weighIn(84, daysAgo: 30), weighIn(83.8, daysAgo: 29), weighIn(82.2, daysAgo: 2), weighIn(82, daysAgo: 0)]
        let snapshot = BodySnapshot.make(measurements: measurements, goal: nil, now: now, calendar: calendar)
        let model = BodyChartModel.make(
            series: snapshot.series, summary: snapshot.summary, goal: nil, range: .all, unit: .kg, calendar: calendar
        )
        #expect(model.points.count == 4)
        #expect(Set(model.averages.map(\.segment)) == [0, 1])
        // Inside a stretch the days follow each other; the stretches are apart.
        for segment in [0, 1] {
            let days = model.averages.filter { $0.segment == segment }.map(\.day)
            #expect(zip(days, days.dropFirst()).allSatisfy { $0.days(to: $1) == 1 })
        }
        // No average is drawn for a day whose seven days hold no weigh-in.
        let today = snapshot.summary.today
        #expect(!model.averages.contains { $0.day == today.adding(days: -15) })

        // Selection: the nearest day with a weigh-in, and only such a day.
        let between = today.adding(days: -14).startDate(in: calendar)
        #expect(model.point(nearest: between)?.day == today.adding(days: -2))
        #expect(model.point(on: today.adding(days: -14)) == nil)
        #expect(model.point(on: today)?.value == 82)
        #expect(model.point(on: nil) == nil)
    }

    @Test("The chart is in the display unit, and one weigh-in still gets a readable axis")
    func chartUnitsAndSmallData() {
        let one = BodySnapshot.make(measurements: [weighIn(82, daysAgo: 0)], goal: makeGoal(), now: now, calendar: calendar)
        let kg = BodyChartModel.make(series: one.series, summary: one.summary, goal: makeGoal(), range: .month, unit: .kg, calendar: calendar)
        let lb = BodyChartModel.make(series: one.series, summary: one.summary, goal: makeGoal(), range: .month, unit: .lb, calendar: calendar)
        #expect(kg.points.map(\.value) == [82])
        #expect(lb.points.map(\.value) == [Units.convert(82, from: .kg, to: .lb)])
        #expect(lb.goalBand == Units.convert(79, from: .kg, to: .lb)...Units.convert(81, from: .kg, to: .lb))
        // The x axis spans at least two weeks: a first weigh-in is not a dot on an axis of one day.
        let span = kg.xDomain.upperBound.timeIntervalSince(kg.xDomain.lowerBound) / 86_400
        #expect(span >= Double(BodyChartModel.minimumDays))

        // A single target weight is a band of zero height.
        let single = makeGoal(min: 80, max: 80)
        let singleSnapshot = BodySnapshot.make(measurements: [weighIn(82, daysAgo: 0)], goal: single, now: now, calendar: calendar)
        let singleModel = BodyChartModel.make(
            series: singleSnapshot.series, summary: singleSnapshot.summary, goal: single, range: .month, unit: .kg, calendar: calendar
        )
        #expect(singleModel.goalBand == 80...80)

        // No data at all: an empty chart with valid axes.
        let empty = BodySnapshot.make(measurements: [], goal: nil, now: now, calendar: calendar)
        let emptyModel = BodyChartModel.make(
            series: empty.series, summary: empty.summary, goal: nil, range: .threeMonths, unit: .kg, calendar: calendar
        )
        #expect(emptyModel.points.isEmpty && emptyModel.averages.isEmpty)
        #expect(emptyModel.xDomain.lowerBound < emptyModel.xDomain.upperBound)
        #expect(emptyModel.yDomain.lowerBound < emptyModel.yDomain.upperBound)

        #expect(BodyChartModel.yDomain(for: [82]) == 81...83)
        #expect(BodyChartModel.yDomain(for: [79, 84]).contains(79) && BodyChartModel.yDomain(for: [79, 84]).contains(84))
        #expect(BodyChartModel.yDomain(for: [0.2]).lowerBound == 0)

        let spoken = BodyChartView.spoken(
            BodyChartModel.Point(day: one.summary.today, date: now, value: 82.44, isApproximate: true, average: 82.61),
            unit: .kg, language: .english
        )
        #expect(spoken == "82.4 kilograms, Approximate, 7-day average: 82.6 kilograms")
    }

    // MARK: Log and edit

    @Test("Minus and plus step by a tenth from what is typed, or from the last weigh-in")
    func stepping() {
        #expect(MeasurementInput.step(for: .weight) == 0.1)
        #expect(MeasurementInput.step(for: .waist) == 0.5)
        #expect(MeasurementInput.stepped("82.4", by: 0.1) == "82.5")
        #expect(MeasurementInput.stepped("82,4", by: -0.1) == "82.3")
        #expect(MeasurementInput.stepped("82.9", by: 0.1) == "83")
        #expect(MeasurementInput.stepped("", by: 0.1, startingFrom: "82.4") == "82.5")
        #expect(MeasurementInput.stepped("", by: -0.1, startingFrom: "82.4") == "82.3")
        #expect(MeasurementInput.stepped("", by: 0.1) == nil)
        #expect(MeasurementInput.stepped("0.1", by: -0.1) == nil)
        #expect(MeasurementInput.stepped("88", by: 0.5) == "88.5")
        // Ten taps do not drift.
        var text = "82"
        for _ in 0..<10 {
            text = MeasurementInput.stepped(text, by: 0.1) ?? text
        }
        #expect(text == "83")

        #expect(MeasurementInput.unitSymbol(for: .weight, unit: .lb) == "lb")
        #expect(MeasurementInput.unitSymbol(for: .waist, unit: .lb) == "cm")
        #expect(MeasurementInput.storedValue(fromInput: "88,5", kind: .waist, unit: .lb) == 88.5)
        #expect(MeasurementInput.storedValue(fromInput: "181.7", kind: .weight, unit: .lb) == Units.kilograms(fromDisplayValue: 181.7, in: .lb))
        #expect(MeasurementInput.storedValue(fromInput: "0", kind: .weight, unit: .kg) == nil)
        #expect(MeasurementInput.storedValue(fromInput: "-3", kind: .waist, unit: .kg) == nil)
        #expect(MeasurementInput.storedValue(fromInput: "", kind: .weight, unit: .kg) == nil)
        #expect(MeasurementInput.inputText(forStored: 82.4, kind: .weight, unit: .kg) == "82.4")
        #expect(MeasurementInput.inputText(forStored: 88.5, kind: .waist, unit: .lb) == "88.5")
    }

    @Test("Logging stores kg, the approximate mark, the note and the date; several a day are kept")
    func logging() throws {
        let world = try StoreWorld(seeded: false)
        let earlier = now.addingTimeInterval(-3 * 86_400)

        let first = try LogWeightSheet.log(
            "181.7", unit: .lb, date: earlier, isApproximate: true, note: "  Hotel scale \n", now: now, in: world.body
        )
        #expect(first.kind == .weight)
        #expect(first.value == Units.kilograms(fromDisplayValue: 181.7, in: .lb))
        #expect(first.date == earlier)
        #expect(first.isApproximate)
        #expect(first.note == "Hotel scale")

        // Two more on one day: both are stored, LiftCore averages them.
        try LogWeightSheet.log("82", unit: .kg, date: nil, now: now, in: world.body)
        try LogWeightSheet.log("83", unit: .kg, date: now.addingTimeInterval(-3_600), now: now, in: world.body)
        let snapshot = try BodySnapshot.load(from: world.body, now: now, calendar: calendar)
        #expect(snapshot.weights.count == 3)
        #expect(snapshot.series.last?.valueKg == 82.5)
        #expect(snapshot.series.last?.daily?.measurementCount == 2)

        let waist = try MeasurementInput.save(
            "88,5", kind: .waist, unit: .lb, date: nil, isApproximate: false, note: "", now: now, in: world.body
        )
        #expect(waist.kind == .waist)
        #expect(waist.value == 88.5)
        #expect(try BodySnapshot.load(from: world.body, now: now, calendar: calendar).waists == [waist])

        #expect(throws: StoreError.self) {
            try MeasurementInput.save("", kind: .waist, unit: .kg, date: nil, isApproximate: false, note: "", now: now, in: world.body)
        }
        #expect(try world.body.measurements().count == 4)
    }

    @Test("Editing keeps the stored value while the text is untouched, and changes what was changed")
    func editing() throws {
        let world = try StoreWorld(seeded: false)
        let stored = try world.body.logWeight(82.45, now: now)
        let later = now.addingTimeInterval(600)

        // Shown in lb and saved again without typing: the kilograms do not move.
        let shown = MeasurementInput.inputText(forStored: stored.value, kind: .weight, unit: .lb)
        #expect(MeasurementInput.storedValue(fromInput: shown, kind: .weight, unit: .lb) != stored.value)
        let marked = try MeasurementInput.save(
            shown, kind: .weight, unit: .lb, date: stored.date, isApproximate: true, note: "After travel",
            replacing: stored, originalText: shown, now: later, in: world.body
        )
        #expect(marked.id == stored.id)
        #expect(marked.value == 82.45)
        #expect(marked.isApproximate)
        #expect(marked.note == "After travel")
        #expect(marked.date == stored.date)

        // A typed value replaces it; a new date moves it.
        let yesterday = now.addingTimeInterval(-86_400)
        let changed = try MeasurementInput.save(
            "182", kind: .weight, unit: .lb, date: yesterday, isApproximate: false, note: "",
            replacing: marked, originalText: shown, now: later, in: world.body
        )
        #expect(changed.id == stored.id)
        #expect(changed.value == Units.kilograms(fromDisplayValue: 182, in: .lb))
        #expect(changed.date == yesterday)
        #expect(!changed.isApproximate)
        #expect(changed.note.isEmpty)
        #expect(try world.body.measurements().count == 1)

        // Delete goes through the undo service and comes back.
        try world.body.delete(changed.id, now: later, undo: world.undo)
        #expect(try world.body.measurements().isEmpty)
        #expect(try BodySnapshot.load(from: world.body, now: now, calendar: calendar).weights.isEmpty)
    }

    @Test("The messages of the sheets say what to do, in both languages")
    func messages() {
        let invalid = StoreError.invalidValue(field: "waist")
        #expect(MeasurementInput.message(for: invalid, kind: .waist, language: .english) == "Enter a measurement above zero.")
        #expect(MeasurementInput.message(for: invalid, kind: .weight, language: .english) == "Enter a weight above zero.")
        #expect(MeasurementInput.message(for: StoreError.storage("disk"), kind: .waist, language: .english)
            .hasPrefix("The measurement was not saved. "))
        #expect(MeasurementInput.deleteMessage(for: StoreError.storage("disk"), language: .english)
            .hasPrefix("The measurement was not deleted. "))
        #expect(hasHebrewLetters(MeasurementInput.message(for: invalid, kind: .waist, language: .hebrew)))
        #expect(hasHebrewLetters(MeasurementInput.message(for: StoreError.storage("disk"), kind: .waist, language: .hebrew)))
        #expect(hasHebrewLetters(MeasurementInput.deleteMessage(for: StoreError.storage("disk"), language: .hebrew)))
        for problem in GoalInput.Problem.allCases {
            #expect(!GoalInput.message(for: problem, language: .english).isEmpty)
            #expect(hasHebrewLetters(GoalInput.message(for: problem, language: .hebrew)))
        }
    }

    // MARK: Goal

    @Test("The goal editor refuses a range that is the wrong way round or not a weight")
    func goalValidation() {
        var input = GoalInput()
        #expect(input.problems(unit: .kg).isEmpty)
        input.targetMin = "79"
        input.targetMax = "81"
        #expect(input.problems(unit: .kg).isEmpty)
        input.targetMax = "79"
        #expect(input.problems(unit: .kg).isEmpty)
        input.targetMax = "78,5"
        #expect(input.problems(unit: .kg) == [.rangeOrder])
        input.targetMax = "0"
        #expect(input.problems(unit: .kg) == [.invalidWeight])
        input.targetMax = "81"
        input.startWeight = "8.4.1"
        #expect(input.problems(unit: .kg) == [.invalidWeight])
        input.startWeight = "  "
        #expect(input.problems(unit: .kg).isEmpty)

        #expect(GoalInput.parse("", unit: .kg) == .empty)
        #expect(GoalInput.parse("80", unit: .kg) == .kilograms(80))
        #expect(GoalInput.parse("176", unit: .lb) == .kilograms(Units.kilograms(fromDisplayValue: 176, in: .lb)))
        #expect(GoalInput.parse("-80", unit: .kg) == .invalid)
    }

    @Test("Saving a goal stores what was typed, keeps untouched weights exact and leaves the daily targets alone")
    func goalApply() throws {
        let world = try StoreWorld(seeded: false)
        let targetDate = now.addingTimeInterval(70 * 86_400)
        try world.body.setGoal(now: now) { goal in
            goal.startWeightKg = 84
            goal.targetMinKg = 79
            goal.targetMaxKg = 81
            goal.targetDate = targetDate
            goal.dailyProteinGrams = 160
            goal.dailyCalories = 2_300
            goal.dailySteps = 8_000
            goal.weeklyCardioMinutes = 90
        }
        let stored = try #require(try world.body.goal())

        // Opened in lb: the fields show pounds.
        let original = GoalInput(goal: stored, unit: .lb)
        #expect(original.targetMin == Formatting.weight(kilograms: 79, in: .lb, purpose: .body))
        #expect(original.targetDate == targetDate)
        #expect(original.startDate == nil)

        // Only the upper end is typed; the start weight is cleared.
        var edited = original
        edited.targetMax = "180"
        edited.startWeight = ""
        edited.startDate = now
        edited.targetDate = nil
        let saved = try world.body.setGoal(now: now.addingTimeInterval(60)) { goal in
            edited.apply(to: &goal, unit: .lb, original: original)
        }
        #expect(saved.targetMinKg == 79)
        #expect(saved.targetMaxKg == Units.kilograms(fromDisplayValue: 180, in: .lb))
        #expect(saved.startWeightKg == nil)
        #expect(saved.startDate == now)
        #expect(saved.targetDate == nil)
        #expect(saved.dailyProteinGrams == 160)
        #expect(saved.dailyCalories == 2_300)
        #expect(saved.dailySteps == 8_000)
        #expect(saved.weeklyCardioMinutes == 90)

        // A new goal from an empty editor.
        let fresh = try StoreWorld(seeded: false)
        var input = GoalInput(goal: try fresh.body.goal(), unit: .kg)
        #expect(input == GoalInput())
        input.targetMin = "79"
        input.targetMax = "81"
        input.targetDate = targetDate
        let created = try fresh.body.setGoal(now: now) { goal in
            input.apply(to: &goal, unit: .kg, original: GoalInput())
        }
        #expect(created.targetMinKg == 79)
        #expect(created.targetMaxKg == 81)
        #expect(created.targetDate == targetDate)
        #expect(created.startWeightKg == nil)
        #expect(created.dailyCalories == nil)
    }
}
