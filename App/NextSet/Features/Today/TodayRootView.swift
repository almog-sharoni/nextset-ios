import LiftCore
import LiftData
import SwiftUI

/// The Today tab (docs/DESIGN.md 6.1): date, headline, one sentence, the stage, one line of news, the
/// main button and the week. ``TodayDay`` says which of the states it is, ``TodayDayView`` draws it.
///
/// Identifiers for UI tests: `screen.today` (the date), `today.title`, `today.summary` (the sentence under
/// the headline), `today.news`, `today.startWorkout`, `today.more`, `today.resume`, `today.next`,
/// `today.logCardio`, `today.logWeight`, `today.cardio.<index>`, `today.week.<index>.<state>`,
/// `today.example`, `today.buildOwn`, `today.withoutPlan`, `today.choosePlan`.
struct TodayRootView: View {
    @Environment(AppServices.self) private var services
    @Environment(SharedSettings.self) private var settings
    @Environment(AppRouter.self) private var router
    @Environment(ActiveWorkoutCoordinator.self) private var coordinator
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    @State private var content: TodayContent?
    @State private var failure: (any Error)?
    @State private var actionFailure: TodayActionFailure?
    @State private var previewTarget: TodayPreviewTarget?
    @State private var pendingAction: TodayPendingAction?
    @State private var isLoggingWeight = false
    @State private var cardioTarget: TodayCardioTarget?
    @State private var shownWorkout: TodayPreviewTarget?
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
            easyDay: settings.easyDay,
            firstWeekday: settings.firstWeekday,
            refresh: refresh
        )
    }

    var body: some View {
        GeometryReader { proxy in
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    header
                    if let failure {
                        ErrorState(failure) { reload() }
                    } else if let content {
                        TodayDayView(day: TodayDay(content), height: proxy.size.height, actions: dayActions)
                    }
                }
                .padding(.horizontal, Theme.Spacing.margin)
                .padding(.bottom, Theme.Spacing.m)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .scrollBounceBehavior(.basedOnSize)
        }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            // At the accessibility text sizes the main button stays above the tab bar.
            if dynamicTypeSize.isAccessibilitySize, failure == nil, let content,
               [TodayDay.State.due, .open].contains(TodayDay(content).state) {
                TodayMainButton(day: TodayDay(content), actions: dayActions)
                    .padding(.horizontal, Theme.Spacing.margin)
                    .padding(.vertical, Theme.Spacing.xs)
                    .background(Theme.page)
                    .background(alignment: .top) {
                        // What scrolls away under the button fades; a line of text is never cut in half.
                        LinearGradient(colors: [Theme.page.opacity(0), Theme.page], startPoint: .top, endPoint: .bottom)
                            .frame(height: 72)
                            .offset(y: -72)
                            .allowsHitTesting(false)
                    }
            }
        }
        .opaqueStatusBar()
        .screenBackground()
        .toolbar(.hidden, for: .navigationBar)
        .workoutColors(content.map { TodayDay($0).colors } ?? .petrol)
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
            if router.consume(.weighIn) {
                isLoggingWeight = true
            }
        }
        .navigationDestination(item: $shownWorkout) { target in
            WorkoutDetailView(workoutID: target.id)
        }
        .sheet(item: $previewTarget, onDismiss: runPendingAction) { target in
            // Start and Continue act once the sheet is gone: the shell presents the open workout over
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
        .sheet(item: $cardioTarget) { target in
            WalkRunSheet(workoutID: nil, editing: target.entry)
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

    /// The date, and at the end the gear. At the accessibility text sizes "…" stands beside the gear and the date is
    /// only spoken: the headline needs its place.
    private var header: some View {
        let title = TodayText.dateTitle(content?.now ?? services.now())
        let date = Text(verbatim: title)
            .typeStyle(.sentence)
            .foregroundStyle(Theme.sub)
            .accessibilityAddTraits(.isHeader)
            .accessibilityIdentifier(AppTab.today.screenAccessibilityIdentifier)
        return Group {
            if dynamicTypeSize.isAccessibilitySize {
                HStack(spacing: 10) {
                    Color.clear
                        .frame(height: 52)
                        .accessibilityElement()
                        .accessibilityLabel(Text(verbatim: title))
                        .accessibilityAddTraits(.isHeader)
                        .accessibilityIdentifier(AppTab.today.screenAccessibilityIdentifier)
                    if let content, TodayDay(content).state == .due {
                        TodayStartMenu(hasWeighInToday: content.hasWeighInToday, actions: dayActions, size: 52)
                    }
                    gear
                }
            } else {
                HStack(spacing: Theme.Spacing.s) {
                    date
                    Spacer(minLength: 0)
                    gear
                }
                .frame(minHeight: 44)
            }
        }
    }

    private var isBackupOverdue: Bool {
        content?.isBackupOverdue(lastExport: LastBackupDate.read(settings)) == true
    }

    private var gearSize: CGFloat { dynamicTypeSize.isAccessibilitySize ? 52 : 44 }

    private var gear: some View {
        NavigationLink(value: AppDestination.settings) {
            Image(systemName: AppDestination.settings.systemImage)
                .font(.system(size: 19, weight: .medium))
                .foregroundStyle(Theme.ink)
                .frame(width: gearSize, height: gearSize)
                .glassEffect(.regular.interactive(), in: Circle())
                .overlay(alignment: .topTrailing) {
                    if isBackupOverdue {
                        // Petrol, not red: a copy that is due is not an error.
                        Circle().fill(WorkoutColors.petrol.plate).frame(width: 10, height: 10)
                            .offset(x: -2, y: 2)
                            .accessibilityHidden(true)
                    }
                }
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text(AppDestination.settings.title))
        .accessibilityValue(isBackupOverdue ? Text("Time for a new copy", comment: "VoiceOver: what the dot on the gear means") : Text(verbatim: ""))
        .accessibilityIdentifier(AppDestination.settings.entryAccessibilityIdentifier)
        .padding(.trailing, -4)
    }

    private var dayActions: TodayActions {
        TodayActions(
            start: start,
            resume: { coordinator.restore() },
            showList: { previewTarget = TodayPreviewTarget(id: $0) },
            showWorkout: { shownWorkout = TodayPreviewTarget(id: $0) },
            logCardio: { cardioTarget = TodayCardioTarget(entry: $0) },
            weighIn: { isLoggingWeight = true },
            startWithExample: startWithExample,
            buildOwn: buildOwn,
            trainWithoutPlan: trainWithoutPlan,
            choosePlan: { router.open(.tab(.plan)) }
        )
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

    /// Adds the example plan and makes it the active one.
    private func startWithExample() {
        do {
            try services.seed.installExamplePlan(isActive: false)
            let now = services.now()
            try services.plans.setActivePlan(SeedData.PlanID.examplePlan, now: now)
            reload()
        } catch {
            actionFailure = TodayActionFailure(error)
        }
    }

    /// An empty plan of one's own, when there is none yet, and the Plan tab.
    private func buildOwn() {
        do {
            if try services.plans.plans().isEmpty {
                try services.plans.createPlan(
                    name: String(localized: "My plan", bundle: .appLanguage, comment: "Name of the empty plan created by 'Build my own plan'"),
                    activate: true,
                    now: services.now()
                )
                reload()
            }
            router.open(.tab(.plan))
        } catch {
            actionFailure = TodayActionFailure(error)
        }
    }

    private func trainWithoutPlan() {
        do {
            // There is nothing to do yet: the exercises open with it.
            coordinator.opensLibraryNext = true
            try services.workouts.startEmpty(
                name: String(localized: "Workout", bundle: .appLanguage),
                colorHex: "#0D6F79",
                notFeelingWell: services.isEasyDay,
                now: services.now()
            )
        } catch {
            coordinator.opensLibraryNext = false
            actionFailure = TodayActionFailure(error)
        }
    }
}

/// The walk or run of the sheet: a new one, or an entry of today to change.
struct TodayCardioTarget: Identifiable {
    let entry: CardioRecord?
    let id = UUID()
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
    var easyDay: DayKey?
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
