import LiftCore
import LiftData
import SwiftUI

// MARK: - Workout card

/// A card with the name of a workout on its plate colour and content below (docs/DESIGN.md 4.1 "Due
/// card: plate-colour header with the name"). The colour never stands alone: the header carries the
/// name and a caption that says what the card is.
struct TodayPlateCard<Content: View>: View {
    private let caption: LocalizedStringResource
    private let name: String
    private let plate: PlateColor
    private let content: Content

    /// Creates the card.
    /// - Parameters:
    ///   - caption: What the card is: "Today's workout", "Workout in progress".
    ///   - name: The workout's name as the user entered it (not translated).
    ///   - plate: The workout's plate colour.
    ///   - content: What is below the header, laid out in a leading-aligned column.
    init(
        caption: LocalizedStringResource,
        name: String,
        plate: PlateColor,
        @ViewBuilder content: () -> Content
    ) {
        self.caption = caption
        self.name = name
        self.plate = plate
        self.content = content()
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            VStack(alignment: .leading, spacing: Theme.Spacing.xxs) {
                Text(caption)
                    .font(.subheadline.weight(.medium))
                Text(verbatim: name)
                    .font(.title2.bold())
                    .fixedSize(horizontal: false, vertical: true)
            }
            .foregroundStyle(plate.onFill)
            .padding(.horizontal, Theme.Spacing.m)
            .padding(.vertical, Theme.Spacing.s)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(plate.fill)
            .accessibilityElement(children: .combine)
            .accessibilityAddTraits(.isHeader)

            VStack(alignment: .leading, spacing: 0) {
                content
            }
            .padding(.horizontal, Theme.Spacing.m)
            .padding(.vertical, Theme.Spacing.xxs)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .background(Theme.cardBackground)
        .clipShape(RoundedRectangle(cornerRadius: Theme.Radius.card, style: .continuous))
    }
}

// MARK: - Open workout

/// The open workout: when it was started and how far it is. The pinned **Resume workout** button of the
/// screen brings it to the front.
struct TodayResumeCard: View {
    /// The open workout.
    let workout: WorkoutRecord
    /// The current time.
    let now: Date

    private var name: String {
        workout.name.isEmpty ? String(localized: "Workout") : workout.name
    }

    var body: some View {
        let all = TodayContent.setCount(of: workout)
        TodayPlateCard(caption: "Workout in progress", name: name, plate: PlateColor(hex: workout.colorHex)) {
            VStack(alignment: .leading, spacing: Theme.Spacing.xs) {
                Text(verbatim: TodayText.progress(of: workout))
                    .font(.headline)
                    .accessibilityIdentifier("today.resume.progress")
                if all > 0 {
                    ProgressView(value: Double(min(workout.doneSetCount, all)), total: Double(all))
                        .tint(Theme.ink)
                        .accessibilityHidden(true)
                }
                Text(verbatim: TodayText.started(workout, now: now))
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                if workout.notFeelingWell {
                    ReasonLine(.info, text: "Not feeling well · no increases")
                }
            }
            .padding(.vertical, Theme.Spacing.xs)
        }
    }
}

// MARK: - Rest day

/// A day without a workout to do: a rest day, or the workout of today is done. Names the next workout;
/// a tap on it opens its preview.
struct TodayRestCard: View {
    /// The snapshot of the day.
    let content: TodayContent
    /// Opens the preview of a plan day.
    let onSelect: (UUID) -> Void

    private var isDone: Bool {
        content.mode == .doneToday
    }

    var body: some View {
        Card {
            HStack(alignment: .firstTextBaseline, spacing: Theme.Spacing.xs) {
                Image(systemName: isDone ? Theme.Symbol.done : "moon.zzz.fill")
                    .foregroundStyle(isDone ? Theme.positive : Color.secondary)
                    .accessibilityHidden(true)
                if isDone {
                    Text("Done for today", comment: "Today: title when the workout planned for today is completed")
                } else {
                    Text("Rest day", comment: "Today: title on a day without a planned workout")
                }
            }
            .font(.title2.bold())
            .accessibilityElement(children: .combine)
            .accessibilityAddTraits(.isHeader)
            .accessibilityIdentifier(isDone ? "today.doneToday" : "today.restDay")

            if isDone {
                Text("Today's workout is completed.", comment: "Today: sentence under 'Done for today'")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            } else {
                Text("No workout is planned for today.", comment: "Today: sentence under 'Rest day'")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }

            if let next = content.schedule.next {
                Divider()
                nextRow(next)
            }
        }
    }

    private func nextRow(_ next: UpcomingWorkout) -> some View {
        let when = TodayText.when(next)
        let title = String(localized: "Next workout")
        return Button {
            onSelect(next.planDay.id)
        } label: {
            HStack(spacing: Theme.Spacing.s) {
                VStack(alignment: .leading, spacing: Theme.Spacing.xxs) {
                    Text(verbatim: title)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                    PlateBadge(next.planDay.name, colorHex: next.planDay.colorHex)
                    if let when {
                        Text(verbatim: when)
                            .font(.subheadline)
                    }
                }
                Spacer(minLength: Theme.Spacing.xs)
                Image(systemName: "chevron.forward")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(.tertiary)
                    .accessibilityHidden(true)
            }
            .frame(maxWidth: .infinity, minHeight: Theme.Size.minHitTarget, alignment: .leading)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text(verbatim: [title, next.planDay.name, when].compactMap { $0 }.joined(separator: ", ")))
        .accessibilityHint(Text("Shows the exercises of this workout"))
        .accessibilityIdentifier("today.next")
    }
}

/// The workouts of the week that are still open, to start on a day without a planned workout. A tap
/// opens the preview, which has the **Start workout** button.
struct TodayStartableList: View {
    /// The open plan days in week order.
    let days: [PlanDayStatus]
    /// Opens the preview of a plan day.
    let onSelect: (UUID) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.Spacing.xs) {
            SectionHeader("Start another workout")
            Card(padding: 0) {
                VStack(alignment: .leading, spacing: 0) {
                    ForEach(Array(days.enumerated()), id: \.element.id) { index, status in
                        if index > 0 {
                            Divider()
                                .padding(.leading, Theme.Spacing.m)
                        }
                        row(status, index: index)
                    }
                }
            }
        }
    }

    private func row(_ status: PlanDayStatus, index: Int) -> some View {
        let weekday = TodayText.weekday(of: status.planDay, style: .full)
        return Button {
            onSelect(status.id)
        } label: {
            HStack(spacing: Theme.Spacing.s) {
                VStack(alignment: .leading, spacing: Theme.Spacing.xxs) {
                    PlateBadge(status.planDay.name, colorHex: status.planDay.colorHex)
                    Text(verbatim: weekday)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
                Spacer(minLength: Theme.Spacing.xs)
                Image(systemName: "chevron.forward")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(.tertiary)
                    .accessibilityHidden(true)
            }
            .padding(.horizontal, Theme.Spacing.m)
            .padding(.vertical, Theme.Spacing.s)
            .frame(maxWidth: .infinity, minHeight: Theme.Size.minHitTarget, alignment: .leading)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text(verbatim: status.planDay.name + ", " + weekday))
        .accessibilityHint(Text("Shows the exercises of this workout"))
        .accessibilityIdentifier("today.other.\(index)")
    }
}

// MARK: - Not feeling well

/// The "not feeling well" switch with one line that says what it does (docs/SPEC.md progression rule
/// 9). The value is a setting: it is stored at once and stays until it is switched off.
struct TodayNotFeelingWellCard: View {
    /// The accessibility identifier of the switch.
    let identifier: String

    @Environment(SharedSettings.self) private var settings

    var body: some View {
        Card {
            Toggle(
                isOn: Binding(
                    get: { settings.notFeelingWell },
                    set: { settings.notFeelingWell = $0 }
                )
            ) {
                VStack(alignment: .leading, spacing: Theme.Spacing.xxs) {
                    Text("Not feeling well", comment: "Today: switch that turns weight increases off")
                        .font(.body.weight(.medium))
                    Text(
                        "No increases, and swaps without lying on the floor",
                        comment: "Today: one line under the 'Not feeling well' switch that says what it does"
                    )
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                }
            }
            .frame(minHeight: Theme.Size.minHitTarget)
            .accessibilityIdentifier(identifier)
        }
    }
}

// MARK: - Quick logs

/// "Log today's weight": shown while no body weight was logged today.
struct TodayLogWeightRow: View {
    /// Opens the "log weight" sheet.
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: Theme.Spacing.s) {
                Image(systemName: "scalemass")
                    .font(.title3)
                    .foregroundStyle(.secondary)
                    .accessibilityHidden(true)
                Text("Log today's weight", comment: "Today: row that opens the sheet to log the body weight")
                    .font(.body.weight(.medium))
                    .multilineTextAlignment(.leading)
                Spacer(minLength: Theme.Spacing.xs)
                Image(systemName: "plus")
                    .font(.body.weight(.semibold))
                    .foregroundStyle(.secondary)
                    .accessibilityHidden(true)
            }
            .padding(.horizontal, Theme.Spacing.m)
            .padding(.vertical, Theme.Spacing.s)
            .frame(maxWidth: .infinity, minHeight: Theme.Size.primaryControl, alignment: .leading)
            .background(
                Theme.cardBackground,
                in: RoundedRectangle(cornerRadius: Theme.Radius.card, style: .continuous)
            )
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("today.logWeight")
    }
}

/// The cardio of today that is not part of a workout. Each entry can be deleted; the delete can be
/// undone from the toast.
struct TodayCardioList: View {
    /// The entries, oldest first.
    let entries: [CardioRecord]
    /// Deletes an entry.
    let onDelete: (CardioRecord) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.Spacing.xs) {
            SectionHeader("Cardio today")
            Card(padding: 0) {
                VStack(alignment: .leading, spacing: 0) {
                    ForEach(Array(entries.enumerated()), id: \.element.id) { index, entry in
                        if index > 0 {
                            Divider()
                                .padding(.leading, Theme.Spacing.m)
                        }
                        row(entry, index: index)
                    }
                }
            }
        }
    }

    private func row(_ entry: CardioRecord, index: Int) -> some View {
        let name = CardioType.displayName(ofStoredType: entry.type)
        return HStack(spacing: Theme.Spacing.s) {
            VStack(alignment: .leading, spacing: Theme.Spacing.xxs) {
                Text(verbatim: name)
                    .font(.headline)
                Text(verbatim: TodayText.cardioValues(of: entry))
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
            .accessibilityElement(children: .combine)
            .accessibilityIdentifier("today.cardio.\(index)")
            Spacer(minLength: Theme.Spacing.xs)
            Button {
                onDelete(entry)
            } label: {
                Image(systemName: "trash")
                    .minimumHitTarget()
            }
            .buttonStyle(.plain)
            .foregroundStyle(Theme.negative)
            .accessibilityLabel(Text("Delete cardio", comment: "Today, VoiceOver: button that deletes a cardio entry"))
            .accessibilityValue(Text(verbatim: name))
            .accessibilityIdentifier("today.cardio.\(index).delete")
        }
        .padding(.leading, Theme.Spacing.m)
        .padding(.trailing, Theme.Spacing.xs)
        .padding(.vertical, Theme.Spacing.xs)
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

#Preview("Cards") {
    ScrollView {
        VStack(spacing: Theme.Spacing.m) {
            TodayPlateCard(caption: "Today's workout", name: "Upper A", plate: .red) {
                Text(verbatim: "Chest Press Machine")
                    .padding(.vertical, Theme.Spacing.s)
            }
            TodayNotFeelingWellCard(identifier: "preview")
            TodayLogWeightRow {}
        }
        .padding()
    }
    .screenBackground()
    .shellPreviewEnvironment()
}
