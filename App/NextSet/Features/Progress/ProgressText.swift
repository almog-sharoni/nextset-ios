import Foundation
import LiftCore

/// The words of the Progress screens. Functions that produce words take the language, so that a unit
/// test can read one text in English and in Hebrew; screens leave it at `.app`.
enum ProgressText {
    // MARK: Direction

    /// Unicode RIGHT-TO-LEFT MARK: an invisible letter of a right-to-left script.
    static let rightToLeftMark = "\u{200F}"

    /// Gives a line of text the reading direction of the language, whatever it starts with.
    ///
    /// A line is laid out in the direction of its first letter. In Hebrew, "1RM משוער" starts with
    /// Latin letters: on its own it would be laid out from left to right and its parts would stand in
    /// the wrong order. A right-to-left mark in front makes it a right-to-left line. The text of a
    /// left-to-right language is returned as it is.
    ///
    /// For text that is shown; VoiceOver labels do not need it.
    static func inReadingDirection(_ text: String, language: DisplayLanguage = .app) -> String {
        language.isRightToLeft ? rightToLeftMark + text : text
    }

    // MARK: Metric

    /// The name on the metric picker: "Top weight", "Est. 1RM", "Volume". For an assistance exercise
    /// the logged weight is the assistance and is named so.
    static func name(of metric: ProgressMetric, loadType: LoadType = .total, language: DisplayLanguage = .app) -> String {
        let bundle = language.bundle
        switch metric {
        case .topWeight:
            if loadType.lessWeightIsProgress {
                return String(localized: "Assistance", bundle: bundle)
            }
            return String(localized: "Top weight", bundle: bundle)
        case .estimatedOneRepMax:
            return String(localized: "Est. 1RM", bundle: bundle)
        case .volume:
            return String(localized: "Volume", bundle: bundle)
        }
    }

    /// The name VoiceOver reads: the abbreviation written out.
    static func spokenName(of metric: ProgressMetric, loadType: LoadType = .total, language: DisplayLanguage = .app) -> String {
        switch metric {
        case .estimatedOneRepMax: String(localized: "Estimated 1RM", bundle: language.bundle)
        case .topWeight, .volume: name(of: metric, loadType: loadType, language: language)
        }
    }

    /// One sentence under the chart that says what the metric is; `nil` when the name says it all.
    static func explanation(of metric: ProgressMetric, loadType: LoadType, language: DisplayLanguage = .app) -> String? {
        let bundle = language.bundle
        switch metric {
        case .topWeight:
            return nil
        case .estimatedOneRepMax:
            return String(localized: "Estimated from weight and reps. Sets of more than 15 reps have no estimate.", bundle: bundle)
        case .volume:
            if loadType == .perHand {
                return String(localized: "Weight × reps of all sets except warm-ups, counted for both hands.", bundle: bundle)
            }
            return String(localized: "Weight × reps of all sets except warm-ups.", bundle: bundle)
        }
    }

    // MARK: Range

    /// The name on the range picker: "3 m", "6 m", "1 y", "All".
    static func name(of range: ProgressRange, language: DisplayLanguage = .app) -> String {
        let bundle = language.bundle
        switch range {
        case .threeMonths: return String(localized: "3 m", bundle: bundle)
        case .sixMonths: return String(localized: "6 m", bundle: bundle)
        case .year: return String(localized: "1 y", bundle: bundle)
        case .all: return String(localized: "All", bundle: bundle)
        }
    }

    /// The name VoiceOver reads: "Last 3 months", "All time".
    static func spokenName(of range: ProgressRange, language: DisplayLanguage = .app) -> String {
        let bundle = language.bundle
        switch range {
        case .threeMonths: return String(localized: "Last 3 months", bundle: bundle)
        case .sixMonths: return String(localized: "Last 6 months", bundle: bundle)
        case .year: return String(localized: "Last year", bundle: bundle)
        case .all: return String(localized: "All time", bundle: bundle)
        }
    }

    // MARK: Trend

    /// The word next to the trend arrow: "Improved", "No change", "Down".
    static func name(of trend: ProgressTrend, language: DisplayLanguage = .app) -> String {
        let bundle = language.bundle
        switch trend {
        case .improved: return String(localized: "Improved", bundle: bundle)
        case .same: return String(localized: "No change", bundle: bundle)
        case .declined: return String(localized: "Down", bundle: bundle)
        }
    }

    /// The SF Symbol of a trend. The arrows point the same way in every language: up is better.
    static func symbol(of trend: ProgressTrend) -> String {
        switch trend {
        case .improved: "arrow.up.right"
        case .same: "arrow.right"
        case .declined: "arrow.down.right"
        }
    }

    // MARK: Values

    /// A value of a metric with its unit as one left-to-right fragment: `"42.5 kg"`, `"56.3 kg"`,
    /// `"12,500 kg"`; `"–"` when it is not known.
    static func value(kilograms: Double?, metric: ProgressMetric, unit: WeightUnit) -> String {
        guard let kilograms, kilograms.isFinite else { return Formatting.blank }
        return LTR.isolate("\(ProgressFormat.number(kilograms: kilograms, metric: metric, unit: unit)) \(unit.symbol)")
    }

    /// What VoiceOver says for a value: "42.5 kilograms", "Weight not recorded".
    static func spokenValue(
        kilograms: Double?,
        metric: ProgressMetric,
        unit: WeightUnit,
        language: DisplayLanguage = .app
    ) -> String {
        let bundle = language.bundle
        guard let kilograms, kilograms.isFinite else {
            return String(localized: "Not recorded", bundle: bundle)
        }
        let number = ProgressFormat.number(kilograms: kilograms, metric: metric, unit: unit)
        switch unit {
        case .kg: return String(localized: "\(number) kilograms", bundle: bundle)
        case .lb: return String(localized: "\(number) pounds", bundle: bundle)
        }
    }

    /// What the header of the chart shows for one session: the top set for the top weight
    /// (`"42.5 kg × 10"`), otherwise the value (`"56.3 kg"`).
    static func headline(of point: ProgressChartPoint, metric: ProgressMetric, unit: WeightUnit) -> String {
        switch metric {
        case .topWeight:
            SetPresenter.summary(weightKg: point.kilograms, reps: point.repsAtTopWeight, unit: unit)
        case .estimatedOneRepMax, .volume:
            value(kilograms: point.kilograms, metric: metric, unit: unit)
        }
    }

    /// What VoiceOver says for one session of the chart: "42.5 kilograms, 10 reps".
    static func spokenHeadline(
        of point: ProgressChartPoint,
        metric: ProgressMetric,
        unit: WeightUnit,
        language: DisplayLanguage = .app
    ) -> String {
        var parts = [spokenValue(kilograms: point.kilograms, metric: metric, unit: unit, language: language)]
        if metric == .topWeight, let reps = point.repsAtTopWeight {
            parts.append(RepsText.count(reps, language: language))
        }
        if point.isDeload {
            parts.append(String(localized: "Lighter week", bundle: language.bundle))
        }
        return parts.joined(separator: ", ")
    }

    /// A change between two displayed values with sign and unit, as one left-to-right fragment:
    /// `"+5 kg"`, `"−2.5 kg"`, `"0 kg"`; `nil` when there is nothing to compare.
    static func change(_ difference: Double?, metric: ProgressMetric, unit: WeightUnit) -> String? {
        guard let difference, difference.isFinite else { return nil }
        return LTR.isolate("\(ProgressFormat.signed(difference, metric: metric)) \(unit.symbol)")
    }

    /// The last top set of a list row: `"42.5 kg × 10"`; `"–"` when no weight was recorded.
    static func topSet(kilograms: Double?, reps: Int?, unit: WeightUnit) -> String {
        guard kilograms != nil else { return Formatting.blank }
        return SetPresenter.summary(weightKg: kilograms, reps: reps, unit: unit)
    }

    /// The value of a standing record: the set for a weight or rep record (`"100 kg × 5"`), the
    /// estimate with one decimal for a 1RM record (`"112.5 kg"`).
    static func value(of record: PersonalRecord, unit: WeightUnit) -> String {
        switch record.kind {
        case .heaviestWeight, .bestRepsAtWeight:
            SetPresenter.summary(weightKg: record.weightKg, reps: record.reps, unit: unit)
        case .bestE1RM:
            value(kilograms: record.value, metric: .estimatedOneRepMax, unit: unit)
        }
    }

    /// What VoiceOver says for a standing record: "45 kilograms, 8 reps" or "56.3 kilograms".
    static func spokenValue(of record: PersonalRecord, unit: WeightUnit, language: DisplayLanguage = .app) -> String {
        switch record.kind {
        case .heaviestWeight, .bestRepsAtWeight:
            [
                WeightDisplay.spoken(record.weightKg, unit: unit, language: language),
                RepsText.count(record.reps, language: language),
            ].joined(separator: ", ")
        case .bestE1RM:
            spokenValue(kilograms: record.value, metric: .estimatedOneRepMax, unit: unit, language: language)
        }
    }

    // MARK: Recent records

    /// The line of a recent record: "Heaviest weight · 45 kg × 8", with "· +2 more" when the exercise
    /// set more records in the same workout.
    static func line(for record: RecentRecord, unit: WeightUnit, language: DisplayLanguage = .app) -> String {
        let event = record.event
        let name = event.kind.displayName(loadType: record.exercise.loadType, in: language)
        let value: String = switch event.kind {
        case .heaviestWeight, .bestRepsAtWeight:
            SetPresenter.summary(weightKg: event.weightKg, reps: event.reps, unit: unit)
        case .bestE1RM:
            Self.value(kilograms: event.newValue, metric: .estimatedOneRepMax, unit: unit)
        }
        var parts = [name, value]
        if record.others > 0 {
            parts.append(String(localized: "+\(record.others) more", bundle: language.bundle))
        }
        // In Hebrew the name of a record can start with "1RM".
        return inReadingDirection(parts.joined(separator: " · "), language: language)
    }

    /// What VoiceOver says for a recent record: the exercise, the record and the day.
    static func spokenLine(
        for record: RecentRecord,
        unit: WeightUnit,
        now: Date,
        calendar: Calendar = .current,
        language: DisplayLanguage = .app
    ) -> String {
        let event = record.event
        let value: String = switch event.kind {
        case .heaviestWeight, .bestRepsAtWeight:
            [
                WeightDisplay.spoken(event.weightKg, unit: unit, language: language),
                RepsText.count(event.reps, language: language),
            ].joined(separator: ", ")
        case .bestE1RM:
            spokenValue(kilograms: event.newValue, metric: .estimatedOneRepMax, unit: unit, language: language)
        }
        return [
            record.exercise.name,
            event.kind.displayName(loadType: record.exercise.loadType, in: language),
            value,
            DateText.relativeDay(record.date, now: now, calendar: calendar, language: language),
        ].joined(separator: ", ")
    }

    // MARK: Counts and dates

    /// "12 sessions", "1 session".
    static func sessionCount(_ count: Int, language: DisplayLanguage = .app) -> String {
        if count == 1 {
            return String(localized: "1 session", bundle: language.bundle)
        }
        return String(localized: "\(count) sessions", bundle: language.bundle, locale: language.locale)
    }

    /// A label of the time axis: "8 Mar" for days and weeks, "Mar" or "Mar 2026" for months, "2026"
    /// for years.
    static func axisDate(
        _ date: Date,
        labels: ProgressDateAxis.Labels,
        calendar: Calendar = .current,
        language: DisplayLanguage = .app
    ) -> String {
        let base = Date.FormatStyle(locale: language.locale, calendar: calendar, timeZone: calendar.timeZone)
        switch labels {
        case .dayAndMonth: return date.formatted(base.day().month(.abbreviated))
        case .month: return date.formatted(base.month(.abbreviated))
        case .monthAndYear: return date.formatted(base.month(.abbreviated).year())
        case .year: return date.formatted(base.year())
        }
    }

    /// What VoiceOver reads for a row of the exercise list: name, last top set, day and trend.
    static func spokenRow(
        _ row: ProgressListRow,
        unit: WeightUnit,
        now: Date,
        calendar: Calendar = .current,
        language: DisplayLanguage = .app
    ) -> String {
        var parts = [row.exercise.name, WeightDisplay.spoken(row.lastTopWeightKg, unit: unit, language: language)]
        if row.lastTopWeightKg != nil, let reps = row.lastReps {
            parts.append(RepsText.count(reps, language: language))
        }
        parts.append(DateText.relativeDay(row.lastDate, now: now, calendar: calendar, language: language))
        if let trend = row.trend {
            parts.append(name(of: trend, language: language))
        }
        return parts.joined(separator: ", ")
    }
}
