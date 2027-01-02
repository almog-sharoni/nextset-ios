import LiftData
import SwiftData
import SwiftUI
import UIKit

/// Entry point of the NextSet iPhone app.
@main
struct NextSetApp: App {
    @State private var model = AppModel()

    init() {
        // Before the launch ends, so that the tap that started the app arrives.
        ReminderTapHandler.shared.install()
    }

    var body: some Scene {
        WindowGroup {
            AppRootView(model: model)
        }
    }
}

/// The first view of the window: the app when the store is open, the error screen when it is not.
/// Puts the services (``AppServices``), the settings, the router and the workout coordinator into the
/// environment (see ``AppModel``).
struct AppRootView: View {
    /// The state of the app.
    let model: AppModel

    @Environment(\.scenePhase) private var scenePhase

    var body: some View {
        Group {
            switch model.state {
            case .ready(let services):
                content
                    .appLanguageEnvironment(services.settings)
                    .restTimerLifecycle()
                    .reminderLifecycle()
                    .undoAnnouncements()
                    .widgetSnapshotRefresh(services)
                    .modelContainer(services.container)
                    .environment(services)
                    .environment(services.settings)
                    .environment(model.router)
                    .environment(model.activeWorkout)
                    .onChange(of: scenePhase) { _, phase in
                        // Another process (a widget button, an intent) may have written settings.
                        if phase == .active {
                            services.settings.reload()
                        }
                    }
            case .failed(let error):
                StoreErrorView(error: error) {
                    model.retry()
                }
            }
        }
        .preferredColorScheme(model.options.appearance?.colorScheme)
        .environment(\.figureMotion, model.options.figureMotion ?? .automatic)
        .reducesMotionForTests(model.options.reducesMotion)
        #if DEBUG
        .onAppear { PrintGallery.stallIfAsked() }
        .background { if model.options.isDarkPhone { DarkWindow() } }
        #endif
        .task(priority: .utility) {
            // The library of figures is built once; do it before the first list needs it.
            await Task.detached(priority: .utility) { ExerciseVisual.warmUp() }.value
        }
    }

    @ViewBuilder
    private var content: some View {
        #if DEBUG
        if let page = model.options.designPage {
            DesignGallery(page: page)
        } else if let page = model.options.visualsPage {
            VisualsGalleryView(page: page)
        } else if let page = model.options.widgetsPage {
            WidgetGallery(page: page)
        } else {
            RootView()
        }
        #else
        RootView()
        #endif
    }
}

#if DEBUG
/// Makes the window dark for a UI test: the screens in it inherit that as they do from a phone.
private struct DarkWindow: UIViewRepresentable {
    final class Finder: UIView {
        override func didMoveToWindow() {
            super.didMoveToWindow()
            window?.overrideUserInterfaceStyle = .dark
        }
    }

    func makeUIView(context: Context) -> Finder { Finder() }
    func updateUIView(_ view: Finder, context: Context) {}
}
#endif

private extension View {
    /// Reduce Motion for a UI test. The value can only be written under its name for previews, so only in debug builds.
    @ViewBuilder
    func reducesMotionForTests(_ isOn: Bool) -> some View {
        #if DEBUG
        if isOn { environment(\._accessibilityReduceMotion, true) } else { self }
        #else
        self
        #endif
    }
}
