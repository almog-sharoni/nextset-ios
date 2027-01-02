import LiftCore
import LiftData
import SwiftUI

/// The upper line of the page: the name of the exercise, which opens the list, and Undo at its other end.
struct WorkoutPageTop: View {
    let model: WorkoutModel
    let places: WorkoutPlaces
    let picture: WorkoutPicture
    /// The colour of the words; on the colour of the end it is that of the block.
    var onColor: Color?
    let onUndo: () -> Void

    @WordScale private var scale

    /// Between the name and Undo.
    static let gap = 12.0
    /// Chevron and the room before it.
    static let chevron = 19.0

    /// What the letters of the name have beside Undo.
    static func nameRoom(in room: Double, undo: Double?) -> Double { room - (undo.map { $0 + gap } ?? 0) - chevron }

    var body: some View {
        // The gap is the spacer's alone: a spacing of the stack would count on both sides of it and cut the name.
        HStack(spacing: 0) {
            if let exercise = picture.exercise, onColor == nil { name(exercise) }
            Spacer(minLength: model.lastStep == nil ? 0 : Self.gap)
            if model.lastStep != nil { undo.transition(.opacity) }
        }
        .frame(width: places.room, height: 44)
        .onGlass(x: WorkoutPlaces.margin, y: places.block.nameTop - 8)
        .animation(.easeOut(duration: 0.16), value: model.lastStep != nil)
    }

    // MARK: The name

    private func name(_ exercise: WorkoutPicture.Exercise) -> some View {
        let text = exercise.name
        // A long name makes room for Undo under the colour of the first set, which covers it.
        let room = Self.nameRoom(in: places.room, undo: model.lastStep == nil ? nil : undoWidth)
        let size = max(WordFit.size(text, 22 * scale, weight: .medium, in: room), 19)
        let number = model.entries.firstIndex { $0.id == exercise.entryID } ?? 0
        return Button { model.isListOpen = true } label: {
            HStack(spacing: 6) {
                Text(verbatim: LTR.isolate(text))
                    .font(.system(size: size, weight: .medium, design: .rounded))
                    .tracking(-0.2)
                    .lineLimit(1)
                    .truncationMode(.tail)
                Image(systemName: "chevron.down")
                    .font(.system(size: 13, weight: .semibold))
                    .opacity(0.55)
                    .padding(.top, 3)
            }
            .foregroundStyle(Theme.ink)
            .frame(height: 44)
        }
        .buttonStyle(WordButtonStyle())
        .frame(maxWidth: room + Self.chevron, alignment: .leading)
        .fixedSize(horizontal: false, vertical: true)
        .id(exercise.entryID)
        .transition(.opacity)
        .accessibilityLabel(Text(verbatim: WorkoutText.exercise(text, number: number + 1, of: model.entries.count)))
        .accessibilityAddTraits(.isHeader)
        .accessibilityAction(named: Text(verbatim: WorkoutText.nextExerciseAction())) { model.swipe(1) }
        .accessibilityAction(named: Text(verbatim: WorkoutText.previousExerciseAction())) { model.swipe(-1) }
        .accessibilityShowsLargeContentViewer { Text(verbatim: LTR.isolate(text)) }
        .accessibilityIdentifier("workout.exerciseName")
        .accessibilitySortPriority(100)
    }

    // MARK: Undo

    private var undoWidth: Double { Self.undoWidth(WorkoutText.undo(), scale: scale) }
    static func undoWidth(_ word: String, scale: Double) -> Double { WordFit.width(word, size: 16 * scale, weight: .medium) + 6 + 19 * scale }

    private var undo: some View {
        Button(action: onUndo) {
            HStack(spacing: 6) {
                Image(systemName: "arrow.uturn.backward").font(.system(size: 15 * scale, weight: .semibold))
                Text(verbatim: WorkoutText.undo()).font(.system(size: 16 * scale, weight: .medium, design: .rounded))
            }
            .lineLimit(1)
            .fixedSize()
            .foregroundStyle(onColor ?? Theme.sub)
            // Towards the name its target ends before the name begins.
            .padding(.leading, Self.gap - 1)
            .padding(.trailing, 14)
            .frame(height: 44)
        }
        .buttonStyle(WordButtonStyle())
        .padding(.leading, 1 - Self.gap)
        .padding(.trailing, -14)
        .accessibilityLabel(Text(verbatim: model.spokenUndo))
        .accessibilityInputLabels([Text(verbatim: WorkoutText.undo())])
        .accessibilityShowsLargeContentViewer { Label(WorkoutText.undo(), systemImage: "arrow.uturn.backward") }
        .accessibilityIdentifier("workout.undo")
        .accessibilitySortPriority(95)
    }
}

/// The small line under the name; at most one, and mostly none.
enum PageStatus: Equatable {
    case kind(SetType)
    /// The next set of this exercise has been waiting since the end of its rest.
    case waiting(since: Date)
    /// The next set is one of another exercise, and it waits.
    case otherWaits(UUID, name: String)
    /// The rest of another exercise goes on.
    case otherRest(UUID, name: String, end: Date)
    /// The rest of another exercise is over, and nothing was saved since.
    case otherReady(UUID, name: String)

    /// - Parameter picture: What is on the page now.
    @MainActor
    static func current(_ model: WorkoutModel, picture: WorkoutPicture) -> PageStatus? {
        if picture.kind != .working, picture.scene != .full { return .kind(picture.kind) }
        guard picture.scene == .lifting, let here = picture.exercise?.entryID else { return nil }
        let now = model.services.now()
        if let waiting = model.waitingSet {
            let id = waiting.next.workoutExerciseID
            return id == here ? .waiting(since: waiting.since) : .otherWaits(id, name: waiting.next.exerciseName(in: model))
        }
        guard let rest = model.services.restTimer.state, !rest.wasSkipped, rest.workoutID == model.workoutID, rest.setID != nil,
              let id = rest.workoutExerciseID, id != here,
              // After the last set of an exercise its rest belongs to the one that comes next.
              model.entries.first(where: { $0.id == id })?.hasOpenSets == true
        else { return nil }
        return rest.isFinished(at: now) ? .otherReady(id, name: rest.exerciseName) : .otherRest(id, name: rest.exerciseName, end: rest.endDate)
    }

    func text(now: Date) -> String {
        switch self {
        case .kind(let type): WorkoutText.kind(type) ?? ""
        case .waiting(let since): WorkoutText.waiting(now.timeIntervalSince(since))
        case .otherWaits(_, let name): WorkoutText.isWaiting(name)
        case .otherRest(_, let name, let end): WorkoutText.rest(of: name, left: max(0, end.timeIntervalSince(now)).rounded(.up))
        case .otherReady(_, let name): WorkoutText.isReady(name)
        }
    }

    /// Where a tap goes.
    var target: UUID? {
        switch self {
        case .kind, .waiting: nil
        case .otherWaits(let id, _), .otherRest(let id, _, _), .otherReady(let id, _): id
        }
    }
}

private extension UpcomingSet {
    @MainActor
    func exerciseName(in model: WorkoutModel) -> String {
        model.entries.first { $0.id == workoutExerciseID }.flatMap(model.exercise)?.name ?? WorkoutWords.missingExercise
    }
}

struct WorkoutStatusLine: View {
    let model: WorkoutModel
    let places: WorkoutPlaces
    let picture: WorkoutPicture
    /// The line that stands there: the person below makes room for it.
    @Binding var status: PageStatus?

    @WordScale private var scale
    /// A set begins to wait, and the time in the line goes on, without any change in the model: once a second it is asked.
    @State private var now = Date.distantPast

    var body: some View {
        ZStack(alignment: .topLeading) {
            if let status {
                let text = status.text(now: max(now, model.services.now()))
                Group {
                    if let target = status.target {
                        Button { model.go(to: target) } label: { label(text).frame(minHeight: 44, alignment: .top) }
                            .buttonStyle(WordButtonStyle())
                    } else {
                        label(text)
                    }
                }
                .accessibilityIdentifier("workout.status")
                .accessibilitySortPriority(90)
                .transition(.opacity)
            }
        }
        .frame(width: places.room, height: 44, alignment: .topLeading)
        .onGlass(x: WorkoutPlaces.margin, y: places.statusTop)
        .animation(.easeOut(duration: 0.16), value: status == nil)
        .onChange(of: PageStatus.current(model, picture: picture), initial: true) { _, new in status = new }
        .task(id: picture.scene) {
            while !Task.isCancelled, picture.scene == .lifting {
                let current = PageStatus.current(model, picture: picture)
                if current != status { status = current }
                if current != nil { now = model.services.now() }
                try? await Task.sleep(for: .seconds(1))
            }
        }
    }

    private func label(_ text: String) -> some View {
        Text(verbatim: text)
            .font(.system(size: 15 * scale, design: .rounded).monospacedDigit())
            .foregroundStyle(Theme.sub)
            .lineLimit(2)
            .multilineTextAlignment(.leading)
            .fixedSize(horizontal: false, vertical: true)
    }
}
