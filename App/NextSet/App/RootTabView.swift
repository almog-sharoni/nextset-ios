import LiftData
import SwiftUI

/// The tabs of the app, the cover of the open workout, its mini bar and the Undo toast.
///
/// Each tab is a `NavigationStack` bound to the ``AppRouter`` with the feature's root view inside
/// (`TodayRootView`, `HistoryRootView`, `ProgressRootView`, `BodyRootView`, `MoreRootView`). A root view
/// sets its own navigation title, registers its `navigationDestination`s and keeps the identifier
/// `AppTab.screenAccessibilityIdentifier` on one element (the UI tests wait for it).
///
/// The order of the tabs must stay the order of `AppTab.allCases`: UI tests find tabs by position.
struct RootTabView: View {
    @Environment(AppRouter.self) private var router
    @Environment(ActiveWorkoutCoordinator.self) private var activeWorkout
    @Environment(AppServices.self) private var services

    /// Space the Undo toast keeps free for the tab bar (and the mini bar above it).
    private var toastClearance: CGFloat {
        activeWorkout.isMinimised ? 116 : 60
    }

    var body: some View {
        @Bindable var router = router
        @Bindable var activeWorkout = activeWorkout

        TabView(selection: $router.selectedTab) {
            Tab(value: AppTab.today) {
                NavigationStack(path: path(.today)) { TodayRootView() }
            } label: {
                TabLabel(tab: .today)
            }

            Tab(value: AppTab.history) {
                NavigationStack(path: path(.history)) { HistoryRootView() }
            } label: {
                TabLabel(tab: .history)
            }

            Tab(value: AppTab.progress) {
                NavigationStack(path: path(.progress)) { ProgressRootView() }
            } label: {
                TabLabel(tab: .progress)
            }

            Tab(value: AppTab.body) {
                NavigationStack(path: path(.body)) { BodyRootView() }
            } label: {
                TabLabel(tab: .body)
            }

            Tab(value: AppTab.more) {
                NavigationStack(path: path(.more)) { MoreRootView() }
            } label: {
                TabLabel(tab: .more)
            }
        }
        .workoutMiniBar(isEnabled: activeWorkout.isMinimised) {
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
            .undoToastHost()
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
