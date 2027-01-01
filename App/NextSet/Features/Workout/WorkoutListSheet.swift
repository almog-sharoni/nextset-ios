import LiftCore
import LiftData
import SwiftUI

/// The one sheet of the workout screen (contract 6): the list of exercises, with everything else as pages on top of it.
/// The screen shows it with `.sheet(isPresented: $model.isListOpen) { WorkoutListSheet(model: model) }`.
///
/// No sheet opens while another one closes: a swap, a note, "Change a set" or "End workout" is a page of the stack
/// (`WorkoutModel.listPath`). Opened at a page (`WorkoutModel.openPage`), that page is the bottom of the stack and closing
/// it closes the sheet.
struct WorkoutListSheet: View {
    @Bindable var model: WorkoutModel

    /// What is at the bottom of the stack; decided when the sheet comes up and kept while it goes away.
    private struct Root {
        /// `nil`: the list.
        var page: WorkoutPage?
        /// How many pages of `listPath` are the root.
        var skipped: Int
    }

    @State private var root: Root
    @State private var detent = PresentationDetent.large
    /// The height of "Change a set" when it is all there is.
    @State private var contentHeight: CGFloat = 640

    /// What leaves the workout screen; done when the sheet is gone.
    @State private var afterClosing: (() -> Void)?

    @Environment(ActiveWorkoutCoordinator.self) private var coordinator: ActiveWorkoutCoordinator?
    @Environment(\.dismiss) private var dismiss
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    /// - Parameter page: A page to show alone; `nil`: what `listPath` says, else the list.
    init(model: WorkoutModel, page: WorkoutPage? = nil) {
        self.model = model
        if let page {
            _root = State(initialValue: Root(page: page, skipped: 0))
        } else if let first = model.listPath.first {
            _root = State(initialValue: Root(page: first, skipped: 1))
        } else {
            _root = State(initialValue: Root(page: nil, skipped: 0))
        }
    }

    var body: some View {
        NavigationStack(path: path) {
            Group {
                if let page = root.page {
                    destination(page, isRoot: true)
                } else {
                    ExerciseListPage(
                        model: model, push: push, close: close,
                        hide: { close { coordinator?.minimise() } }, discard: { close { model.discard() } }
                    )
                }
            }
            .navigationDestination(for: WorkoutPage.self) { destination($0, isRoot: false) }
        }
        .workoutColors(WorkoutColors(hex: model.workout?.colorHex ?? ""))
        .modifier(SheetSize(isAsHighAsContent: isAsHighAsContent, height: contentHeight, isList: root.page == nil, detent: $detent))
        .presentationDragIndicator(.visible)
        .onChange(of: model.listPath.count) { _, count in
            // A page needs the room: the keypad lies in it.
            if count > root.skipped { detent = .large }
        }
        .alert(
            Text(verbatim: model.failure?.title ?? ""),
            isPresented: Binding(get: { model.failure != nil }, set: { if !$0 { model.failure = nil } }),
            presenting: model.failure
        ) { failure in
            Button(action: failure.retry) {
                Text("Try again", comment: "Button of an error message")
            }
            Button(role: .cancel) {} label: {
                Text("Not now", comment: "Button: close a message without doing anything")
            }
        } message: { _ in
            Text("Saving went wrong. Your other sets are safe.", comment: "Message: a change in the workout was not saved")
        }
        .onAppear { model.services.undo.hold() }
        .onDisappear(perform: leave)
    }

    private var isAsHighAsContent: Bool {
        guard case .changeSet = root.page else { return false }
        return model.typing == nil && !dynamicTypeSize.isAccessibilitySize
    }

    /// The pages above the root.
    private var path: Binding<[WorkoutPage]> {
        Binding(
            get: { Array(model.listPath.dropFirst(root.skipped)) },
            set: { model.listPath = Array(model.listPath.prefix(root.skipped)) + $0 }
        )
    }

    private func push(_ page: WorkoutPage) {
        if case .changeSet(let setID) = page { model.openChange(of: setID) }
        model.listPath.append(page)
    }

    /// Closes the sheet first and then leaves the screen under it: the two must not go away at once, or the app is left
    /// with a screen that takes no taps.
    private func close(then action: @escaping () -> Void) {
        afterClosing = action
        close()
    }

    /// Closes the whole sheet. Undo gets its usual time from now on.
    private func close() {
        model.services.undo.release(now: model.services.now())
        model.isListOpen = false
        dismiss()
    }

    /// The sheet is gone, by a button or pulled down.
    private func leave() {
        // Pulling the sheet down is "Done" of a set that is changed.
        if model.changing != nil, model.failure == nil {
            if model.typing != nil { model.finishTyping() }
            model.saveChange()
        }
        model.listPath = []
        afterClosing?()
        afterClosing = nil
        model.services.undo.release(now: model.services.now())
    }

    @ViewBuilder
    private func destination(_ page: WorkoutPage, isRoot: Bool) -> some View {
        switch page {
        case .swap(let entryID):
            SwapPage(model: model, entryID: entryID, push: push, close: close)
                .sheetCross(isRoot, close: close)
        case .swapAll(let entryID):
            ExerciseChoicePage(title: WorkoutText.swapExercise(), excluded: Set(model.entries.map(\.exerciseID))) { exercise in
                model.swap(entryID, with: exercise.id)
                if model.failure == nil { close() }
            }
            .sheetCross(isRoot, identifier: "exercisePicker.cancel", close: close)
        case .addExercise:
            ExerciseChoicePage(title: WorkoutText.addExercise()) { exercise in
                model.addExercise(exercise.id)
                if model.failure == nil { close() }
            }
            .sheetCross(isRoot, identifier: "exercisePicker.cancel", close: close)
        case .note(let entryID):
            NotePage(model: model, entryID: entryID)
        case .howTo(let exerciseID):
            ExerciseDetailView(exerciseID: exerciseID)
                .sheetCross(isRoot, close: close)
        case .changeSet:
            ChangeSetView(model: model, isPage: true, isRoot: isRoot, close: close) { contentHeight = $0 }
        case .setKind(let setID):
            SetKindPage(model: model, setID: setID)
                .sheetCross(isRoot, close: close)
        case .cardio(let cardioID):
            WalkRunSheet(
                workoutID: model.workoutID, editing: model.workout?.cardio.first { $0.id == cardioID }, isPage: true
            ) { model.load() }
                .sheetCross(isRoot, close: close)
        case .end:
            EndPage(model: model, close: close) { close { model.discard() } }
        }
    }
}

/// The height the sheet takes: the list and its pages large or half, "Change a set" alone as high as it is.
private struct SheetSize: ViewModifier {
    let isAsHighAsContent: Bool
    let height: CGFloat
    let isList: Bool
    @Binding var detent: PresentationDetent

    func body(content: Content) -> some View {
        content.presentationDetents(detents, selection: $detent)
            .onChange(of: wanted, initial: true) { _, new in
                if let new { detent = new }
            }
    }

    private var detents: Set<PresentationDetent> {
        if isAsHighAsContent { return [.height(height)] }
        return isList ? [.large, .medium] : [.large]
    }

    /// Where the sheet has to be when the choice of heights changes; `nil`: where it is.
    private var wanted: PresentationDetent? {
        if isAsHighAsContent { return .height(height) }
        return isList ? nil : .large
    }
}

private extension View {
    /// The cross of a page that is all there is of the sheet. Pages on top of another one have the system's back button.
    @ViewBuilder
    func sheetCross(_ isShown: Bool, identifier: String = "sheet.close", close: @escaping () -> Void) -> some View {
        if isShown {
            toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(action: close) { Image(systemName: "xmark") }
                        .accessibilityLabel(Text("Close", comment: "Button: close a sheet"))
                        .accessibilityIdentifier(identifier)
                }
            }
        } else {
            self
        }
    }
}

/// The old screen's sheets, shown with the new list and its pages. Goes with the old screen.
struct WorkoutSheetView: View {
    let sheet: WorkoutSheet
    let model: WorkoutModel

    var body: some View {
        WorkoutListSheet(model: model, page: page)
    }

    private var page: WorkoutPage? {
        switch sheet {
        case .exercises: nil
        case .addExercise: .addExercise
        case .swap(let entryID): .swap(entryID: entryID)
        case .notes(let entryID): .note(entryID: entryID)
        case .cardio(let cardioID): .cardio(cardioID: cardioID)
        case .end: .end
        }
    }
}
