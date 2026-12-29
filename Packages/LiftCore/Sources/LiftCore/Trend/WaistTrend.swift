import Foundation

// Waist: latest value, change, and whether the weekly measurement is due (SPEC: "Waist measurement,
// once a week").
//
// - Only measurements of kind `.waist` with a positive, finite value are read. Values are cm.
// - "Latest" is the measurement with the latest date.
// - "Change" compares the latest measurement with the most recent one taken on an EARLIER calendar
//   day, so measuring twice on one day (a correction) does not show up as a change.
// - A measurement is due when none was taken in the last 7 calendar days, today included: after
//   measuring on a Sunday the next one is due on the following Sunday. Without any measurement one
//   is due.

/// The state of the waist measurements.
public struct WaistSummary: Hashable, Sendable {
    /// The most recent waist measurement; `nil` when there is none.
    public var latest: BodyMeasurementRecord?
    /// The local day of ``latest``.
    public var latestDay: DayKey?
    /// The most recent measurement taken on a calendar day before ``latestDay``; `nil` when there
    /// is none.
    public var previous: BodyMeasurementRecord?
    /// The earliest measurement, when it was taken on a calendar day before ``latestDay``.
    public var first: BodyMeasurementRecord?
    /// Calendar days from ``latestDay`` to today (`0` = measured today, negative when the latest
    /// measurement is dated after today); `nil` without a measurement.
    public var daysSinceLatest: Int?
    /// `true` when no waist measurement was taken in the last 7 calendar days (today included), or
    /// there is none at all.
    public var isDue: Bool

    /// The latest value in cm; `nil` without a measurement.
    public var latestCm: Double? { latest?.value }

    /// ``latest`` minus ``previous`` in cm (negative = smaller waist); `nil` without both.
    public var changeCm: Double? {
        guard let latest, let previous else { return nil }
        return latest.value - previous.value
    }

    /// ``latest`` minus ``first`` in cm (negative = smaller waist); `nil` without both.
    public var changeSinceFirstCm: Double? {
        guard let latest, let first else { return nil }
        return latest.value - first.value
    }

    /// `true` when a value used for a change is marked approximate.
    public var usesApproximateValues: Bool {
        [latest, previous, first].contains { $0?.isApproximate == true }
    }

    /// Creates a summary. Normally produced by ``Trend/waistSummary(measurements:now:calendar:)``.
    public init(
        latest: BodyMeasurementRecord?,
        latestDay: DayKey?,
        previous: BodyMeasurementRecord?,
        first: BodyMeasurementRecord?,
        daysSinceLatest: Int?,
        isDue: Bool
    ) {
        self.latest = latest
        self.latestDay = latestDay
        self.previous = previous
        self.first = first
        self.daysSinceLatest = daysSinceLatest
        self.isDue = isDue
    }
}

extension Trend {
    /// A waist measurement is due when the latest one is at least this many calendar days old.
    public static let waistIntervalDays = 7

    /// The latest waist value, its change and whether the weekly measurement is due. See the rules
    /// at the top of this file.
    /// - Parameters:
    ///   - measurements: All body measurements; only waist values are read.
    ///   - now: The current time.
    ///   - calendar: The calendar whose time zone decides which day an instant belongs to.
    public static func waistSummary(
        measurements: [BodyMeasurementRecord],
        now: Date,
        calendar: Calendar
    ) -> WaistSummary {
        let gregorian = DayKey.gregorian(matching: calendar)
        let today = DayKey(now, gregorian: gregorian)
        let waist = sortedByDate(measurements.filter { $0.kind == .waist && $0.value.isFinite && $0.value > 0 })
        guard let latest = waist.last else {
            return WaistSummary(latest: nil, latestDay: nil, previous: nil, first: nil, daysSinceLatest: nil, isDue: true)
        }
        let latestDay = DayKey(latest.date, gregorian: gregorian)
        let earlier = waist.filter { DayKey($0.date, gregorian: gregorian) < latestDay }
        let daysSince = latestDay.days(to: today)
        return WaistSummary(
            latest: latest,
            latestDay: latestDay,
            previous: earlier.last,
            first: earlier.first,
            daysSinceLatest: daysSince,
            isDue: daysSince >= waistIntervalDays
        )
    }
}
