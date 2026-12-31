import LiftCore
import SwiftUI

/// A row of the past workouts: a plate or an icon, name, second line and the day.
struct PastRow<Leading: View>: View {
    let title: String
    let second: String
    var trailing: String?
    /// A few words under the day in the colour of the workout: "Heaviest yet".
    var note: String?
    var showsChevron = false
    @ViewBuilder let leading: Leading

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    private var isLargeText: Bool { dynamicTypeSize.isAccessibilitySize }

    var body: some View {
        HStack(spacing: Theme.Spacing.m) {
            leading
                .frame(width: 30)
                .accessibilityHidden(true)
            AdaptiveStack(spacing: Theme.Spacing.xxs) {
                VStack(alignment: .leading, spacing: 1) {
                    Text(verbatim: title)
                        .typeStyle(.body)
                        .foregroundStyle(Theme.ink)
                    Text(verbatim: second)
                        .typeStyle(.second)
                        .foregroundStyle(Theme.sub)
                }
                .multilineTextAlignment(.leading)
                .frame(maxWidth: .infinity, alignment: .leading)
                if trailing != nil || note != nil {
                    VStack(alignment: isLargeText ? .leading : .trailing, spacing: 1) {
                        if let trailing {
                            Text(verbatim: trailing)
                                .typeStyle(.sentence)
                                .foregroundStyle(Theme.sub)
                        }
                        if let note {
                            Text(verbatim: note)
                                .typeStyle(.second)
                                .foregroundStyle(WorkoutColors.petrol.text)
                        }
                    }
                }
            }
            if showsChevron { RowChevron() }
        }
        .padding(.vertical, 8)
        .frame(minHeight: 62)
        .contentShape(.rect)
    }
}

extension ShortDate {
    /// "Today", "Sat, Mar 14".
    static func listDay(_ date: Date, now: Date, language: DisplayLanguage = .app) -> String {
        Calendar.current.isDate(date, inSameDayAs: now)
            ? DateText.relativeDay(date, now: now, language: language)
            : DateText.day(date, relativeTo: now, includesWeekday: true, language: language)
    }
}

/// The letters under a day of the calendar: "UA" for Upper A. Two workouts with the same letters take their first two.
struct HistoryInitials {
    struct Entry: Equatable {
        var name: String
        var initials: String
        var colorHex: String
    }

    let legend: [Entry]
    private let byName: [String: String]

    init(_ index: HistoryIndex) {
        // Newest first: a name keeps the colour it has now.
        var names: [String] = []
        var colors: [String: String] = [:]
        for section in index.sections {
            for case .workout(let workout) in section.items where colors[workout.name] == nil {
                names.append(workout.name)
                colors[workout.name] = workout.colorHex
            }
        }
        let short = names.map(Self.letters)
        var byName: [String: String] = [:]
        for (position, name) in names.enumerated() {
            let isShared = short.count { $0 == short[position] } > 1
            byName[name] = isShared ? String(name.prefix(2)).uppercased() : short[position]
        }
        self.byName = byName
        legend = names.reversed().map { Entry(name: $0, initials: byName[$0] ?? "", colorHex: colors[$0] ?? "") }
    }

    subscript(name: String) -> String {
        byName[name] ?? Self.letters(name)
    }

    /// The first letters of the first two words, or the first two letters of one word.
    static func letters(_ name: String) -> String {
        let words = name.split(whereSeparator: \.isWhitespace)
        if words.count > 1 {
            return words.prefix(2).compactMap(\.first).map(String.init).joined().uppercased()
        }
        return String((words.first ?? "").prefix(2)).uppercased()
    }
}

/// The symbol of a walk, a run and the other cardio entries.
enum HistoryCardioSymbol {
    /// The symbol of every cardio entry whose type has none of its own, and of cardio in general.
    static let general = "figure.walk"

    /// The symbol of an entry: by its known type, the general one for a type the user typed.
    static func name(for cardio: CardioRecord) -> String {
        guard let type = cardio.knownType else { return general }
        switch type {
        case .walk: return "figure.walk"
        case .run: return "figure.run"
        case .treadmill: return "figure.walk.treadmill"
        case .bike: return "bicycle"
        case .elliptical: return "figure.elliptical"
        case .stairs: return "figure.stairs"
        case .rower: return "figure.rower"
        case .swim: return "figure.pool.swim"
        case .other: return general
        }
    }
}
