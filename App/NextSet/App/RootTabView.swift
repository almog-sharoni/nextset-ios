import LiftData
import SwiftUI

/// The tabs of the app, the cover of the open workout, its mini bar and the Undo toast.
///
/// Each tab is a `NavigationStack` bound to the ``AppRouter`` with the feature's root view inside
/// (`TodayRootView`, `PlanRootView`, `ProgressRootView`). A root view sets its own navigation title, registers its
/// own `navigationDestination`s and keeps the identifier `AppTab.screenAccessibilityIdentifier` on one element (the
/// UI tests wait for it). The screens of ``AppDestination`` can be pushed in every stack.
///
/// The order of the tabs must stay the order of `AppTab.allCases`: UI tests find tabs by position.
struct RootTabView: View {
    @Environment(AppRouter.self) private var router
    @Environment(ActiveWorkoutCoordinator.self) private var activeWorkout
    @Environment(AppServices.self) private var services

    /// Space the Undo message keeps free for the tab bar (and the bar of the open workout above it).
    private var toastClearance: CGFloat {
        showsOpenWorkout ? 116 : 60
    }

    /// The bar of the open workout stands above the tabs on Plan and Progress. On Today the main button says "Continue".
    private var showsOpenWorkout: Bool {
        activeWorkout.isMinimised && router.selectedTab != .today
    }

    var body: some View {
        @Bindable var router = router
        @Bindable var activeWorkout = activeWorkout

        TabView(selection: $router.selectedTab) {
            Tab(value: AppTab.today) {
                stack(.today) { TodayRootView() }
            } label: {
                TabLabel(tab: .today)
            }

            Tab(value: AppTab.plan) {
                stack(.plan) { PlanRootView() }
            } label: {
                TabLabel(tab: .plan)
            }

            Tab(value: AppTab.progress) {
                stack(.progress) { ProgressRootView() }
            } label: {
                TabLabel(tab: .progress)
            }
        }
        // The chosen tab is ink on grey, not coloured.
        .tint(Theme.ink)
        .workoutMiniBar(isEnabled: showsOpenWorkout) {
            if let workoutID = activeWorkout.openWorkoutID {
                WorkoutMiniBar(workoutID: workoutID) {
                    activeWorkout.restore()
                }
            }
        }
        .undoToastHost(bottomClearance: toastClearance)
        .fullScreenCover(isPresented: $activeWorkout.isPresented) {
            Group {
                if let workoutID = activeWorkout.openWorkoutID {
                    WorkoutRootView(workoutID: workoutID)
                }
            }
            // Above the round button: one tap must always reach it.
            .undoToastHost(bottomClearance: 140)
        }
        .task {
            // Crash recovery: an open workout in the store is presented at once.
            activeWorkout.restoreOpenWorkout(using: services.workouts)
        }
        .onChange(of: services.changes.openWorkout) {
            // The open workout changed in the store (started, undone discard, restore, delete).
            activeWorkout.followStore(using: services.workouts)
        }
        .onOpenURL { url in
            router.open(url: url)
        }
        .onChange(of: router.pendingLink, initial: true) {
            if router.consume(.activeWorkout) {
                activeWorkout.restore()
            }
        }
    }

    private func stack<Root: View>(_ tab: AppTab, @ViewBuilder root: () -> Root) -> some View {
        NavigationStack(path: path(tab)) {
            root()
                .navigationDestination(for: AppDestination.self) { $0.screen }
        }
        .workoutColors(.petrol)
    }

    private func path(_ tab: AppTab) -> Binding<NavigationPath> {
        Binding(
            get: { router[path: tab] },
            set: { router[path: tab] = $0 }
        )
    }
}

private extension View {
    /// Puts `content` above the tab bar while `isEnabled` is true (the mini bar of the open workout).
    @ViewBuilder
    func workoutMiniBar<Content: View>(isEnabled: Bool, @ViewBuilder content: () -> Content) -> some View {
        if #available(iOS 26.1, *) {
            tabViewBottomAccessory(isEnabled: isEnabled, content: content)
        } else if isEnabled {
            // iOS 26.0 has no switch: an accessory without content would still draw its empty capsule.
            tabViewBottomAccessory(content: content)
        } else {
            self
        }
    }
}

/// Title and symbol of one tab bar item.
struct TabLabel: View {
    let tab: AppTab

    var body: some View {
        Label {
            Text(tab.title)
        } icon: {
            Image(systemName: tab.systemImage)
                // Outlines, also for the chosen tab: the tab bar would fill them.
                .environment(\.symbolVariants, .none)
        }
    }
}

#Preview("English") {
    RootTabView()
        .shellPreviewEnvironment()
}

#Preview("Hebrew") {
    RootTabView()
        .shellPreviewEnvironment()
        .environment(\.locale, Locale(identifier: "he"))
        .environment(\.layoutDirection, .rightToLeft)
}
