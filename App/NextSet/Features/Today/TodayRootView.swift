import LiftCore
import LiftData
import SwiftUI

/// The Today tab (docs/DESIGN.md 4.1): the workout that is due today or a rest day with the next
/// workout, the week of the active plan, the open workout to go on with, and two quick logs (cardio,
/// body weight).
///
/// The screen reads everything through ``TodayController`` and reads again when a store changes
/// (`services.changes`), when "not feeling well" or the first weekday changes, when the app comes back
/// to the front and when a new day starts. Starting a workout is one store call; the shell presents the
/// open workout by itself.
///
/// Identifiers for UI tests: `screen.today` (weekday and date at the top, present in every state),
/// `today.week.<index>.<open|inProgress|done>` (the tiles of the week, in week order),
/// `today.exercise.<index>.<increase|hold|decrease|firstTime|none>` (the rows of the due workout),
/// `today.increaseNotice`, `today.notFeelingWell`, `today.startWorkout`, `today.resume`, `today.next`,
/// `today.other.<index>`, `today.logCardio`, `today.cardio.<index>`, `today.logWeight`, `today.openPlan`;
/// the preview sheet and the cardio sheet document their own.
struct TodayRootView: View {
    @Environment(AppServices.self) private var services
    @Environment(SharedSettings.self) private var settings
    @Environment(AppRouter.self) private var router
    @Environment(ActiveWorkoutCoordinator.self) private var coordinator
    @Environment(\.scenePhase) private var scenePhase

    @State private var content: TodayContent?
    @State private var failure: (any Error)?
    @State private var actionFailure: TodayActionFailure?
    @State private var previewTarget: TodayPreviewTarget?
    @State private var pendingAction: TodayPendingAction?
    @State private var isLoggingWeight = false
    @State private var isLoggingCardio = false
    @State private var refresh = 0

    private var controller: TodayController {
        TodayController(services: services)
    }

    /// Everything the content depends on besides the clock.
    private var reloadToken: TodayReloadToken {
        let changes = services.changes
        return TodayReloadToken(
            openWorkout: changes.openWorkout,
            history: changes.history,
            cardio: changes.cardio,
            plans: changes.plans,
            exercises: changes.exercises,
            body: changes.body,
            notFeelingWell: settings.notFeelingWell,
            firstWeekday: settings.firstWeekday,
            refresh: refresh
        )
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Theme.Spacing.m) {
                dateHeader
                if let failure {
                    ErrorState(failure) { reload() }
                } else if let content {
                    TodayContentView(
                        content: content,
                        onSelect: { previewTarget = TodayPreviewTarget(id: $0) },
                        onLogWeight: { isLoggingWeight = true },
                        onLogCardio: { isLoggingCardio = true },
                        onDeleteCardio: deleteCardio,
                        onOpenPlan: { router.open(.tab(.plan)) }
                    )
                } else {
                    ProgressView()
                        .frame(maxWidth: .infinity, minHeight: 120)
                }
            }
            .padding(.horizontal, Theme.Spacing.m)
            .padding(.top, Theme.Spacing.xs)
            .padding(.bottom, Theme.Spacing.l)
        }
        .screenBackground()
        .navigationTitle(Text(AppTab.today.title))
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) { DestinationLink(destination: .settings) }
        }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            if failure == nil, let content {
                pinnedAction(for: content)
            }
        }
        .onAppear { reload() }
        // Under the workout cover nobody sees Today, and reading all of it on every set tap and typed
        // character made logging slower as the history grew: it is read once when the cover closes.
        .onChange(of: reloadToken) {
            if !coordinator.isPresented {
                reload()
            }
        }
        .onChange(of: coordinator.isPresented) {
            if !coordinator.isPresented {
                reload()
            }
        }
        .onChange(of: scenePhase) {
            if scenePhase == .active {
                reload()
            }
        }
        .task(id: TodayDayTick(day: content?.schedule.today, refresh: refresh)) {
            await waitForNextDay()
        }
        .onChange(of: router.pendingLink, initial: true) {
            if router.consume(.startTodaysWorkout) {
                startTodaysWorkout()
            }
        }
        .sheet(item: $previewTarget, onDismiss: runPendingAction) { target in
            // Start and Resume act once the sheet is gone: the shell presents the open workout over
            // the whole screen, and one presentation has to end before the next begins.
            TodayPreviewSheet(
                planDayID: target.id,
                onStart: { planDayID in
                    pendingAction = .start(planDayID)
                    previewTarget = nil
                },
                onResume: {
                    pendingAction = .resume
                    previewTarget = nil
                }
            )
        }
        .sheet(isPresented: $isLoggingWeight) {
            LogWeightSheet()
        }
        .sheet(isPresented: $isLoggingCardio) {
            TodayCardioSheet()
        }
        .alert(
            Text("Something went wrong", comment: "Title shown when data could not be read or saved"),
            isPresented: Binding(
                get: { actionFailure != nil },
                set: { if !$0 { actionFailure = nil } }
            ),
            presenting: actionFailure
        ) { _ in
            Button {
                actionFailure = nil
            } label: {
                Text("OK", comment: "Button: dismiss an alert")
            }
        } message: { problem in
            Text(verbatim: problem.message)
        }
    }

    // MARK: Parts

    /// Weekday and date. The navigation title stays "Today": a large title does not wrap, and the date
    /// would be cut at the large text sizes.
    private var dateHeader: some View {
        Text(verbatim: TodayText.dateTitle(content?.now ?? services.now()))
            .font(.title3.weight(.semibold))
            .foregroundStyle(.secondary)
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityAddTraits(.isHeader)
            .accessibilityIdentifier(AppTab.today.screenAccessibilityIdentifier)
    }

    /// The main action of the day, pinned above the tab bar: go on with the open workout or start the
    /// one that is due.
    @ViewBuilder
    private func pinnedAction(for content: TodayContent) -> some View {
        switch content.mode {
        case .resume:
            if let workout = content.openWorkout {
                PrimaryButton("Resume workout", systemImage: "play.fill", plate: PlateColor(hex: workout.colorHex)) {
                    coordinator.restore()
                }
                .accessibilityIdentifier("today.resume")
                .modifier(TodayPinnedBar())
            }
        case .due:
            if let due = content.dueStatus {
                PrimaryButton(
                    "Start workout",
                    systemImage: "play.fill",
                    plate: PlateColor(hex: due.planDay.colorHex)
                ) {
                    start(due.id)
                }
                .accessibilityIdentifier("today.startWorkout")
                .modifier(TodayPinnedBar())
            }
        case .noPlan, .noActivePlan, .emptyPlan, .doneToday, .restDay:
            EmptyView()
        }
    }

    // MARK: Reading

    private func reload() {
        do {
            content = try controller.load()
            failure = nil
        } catch {
            content = nil
            failure = error
        }
    }

    /// Sleeps until the next day starts by the app's clock, then reads again.
    private func waitForNextDay() async {
        let now = services.now()
        let calendar = Calendar.current
        let startOfToday = calendar.startOfDay(for: now)
        guard let next = calendar.date(byAdding: .day, value: 1, to: startOfToday) else { return }
        let seconds = max(next.timeIntervalSince(now), 0) + 1
        do {
            try await Task.sleep(for: .seconds(seconds))
        } catch {
            return
        }
        refresh += 1
    }

    // MARK: Actions

    private func start(_ planDayID: UUID) {
        do {
            try controller.start(planDay: planDayID)
        } catch {
            actionFailure = TodayActionFailure(error)
        }
    }

    private func runPendingAction() {
        guard let action = pendingAction else { return }
        pendingAction = nil
        switch action {
        case .start(let planDayID): start(planDayID)
        case .resume: coordinator.restore()
        }
    }

    private func startTodaysWorkout() {
        do {
            switch try controller.startTodaysWorkout() {
            case .resumed:
                coordinator.restore()
            case .started, .nothingDue:
                // A started workout is presented by the shell; on a rest day the screen says so.
                break
            }
        } catch {
            actionFailure = TodayActionFailure(error)
        }
    }

    private func deleteCardio(_ entry: CardioRecord) {
        do {
            try services.workouts.removeCardio(entry.id, now: services.now(), undo: services.undo)
        } catch {
            actionFailure = TodayActionFailure(error)
        }
    }
}

/// The plan day whose preview sheet is open.
struct TodayPreviewTarget: Identifiable, Hashable {
    /// The UUID of the plan day.
    let id: UUID
}

/// What the preview sheet asked for; done when the sheet is gone.
enum TodayPendingAction: Equatable {
    /// Start the workout of a plan day.
    case start(UUID)
    /// Bring the open workout to the front.
    case resume
}

/// Everything the content of Today depends on besides the clock: when one value moves, the screen
/// reads again.
struct TodayReloadToken: Equatable {
    var openWorkout: Int
    var history: Int
    var cardio: Int
    var plans: Int
    var exercises: Int
    var body: Int
    var notFeelingWell: Bool
    var firstWeekday: Int
    var refresh: Int
}

/// The day on screen and the number of forced refreshes: the identity of the task that waits for the
/// next day.
struct TodayDayTick: Equatable {
    var day: DayKey?
    var refresh: Int
}

/// An action that failed, for the alert.
struct TodayActionFailure: Identifiable {
    let id = UUID()
    /// The sentence to show.
    let message: String

    /// Creates the failure of `error`.
    init(_ error: any Error) {
        message = TodayText.message(for: error)
    }
}

/// The bar a pinned main action sits in: the screen background, so that scrolled content does not show
/// through around the button.
struct TodayPinnedBar: ViewModifier {
    func body(content: Content) -> some View {
        content
            .padding(.horizontal, Theme.Spacing.m)
            .padding(.vertical, Theme.Spacing.s)
            .background(Theme.background)
    }
}

#Preview("Today") {
    NavigationStack {
        TodayRootView()
    }
    .shellPreviewEnvironment()
}

#Preview("Today, Hebrew") {
    NavigationStack {
        TodayRootView()
    }
    .shellPreviewEnvironment()
    .environment(\.locale, Locale(identifier: "he"))
    .environment(\.layoutDirection, .rightToLeft)
}
