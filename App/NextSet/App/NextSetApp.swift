import LiftData
import SwiftData
import SwiftUI

/// Entry point of the NextSet iPhone app.
@main
struct NextSetApp: App {
    @State private var model = AppModel()

    var body: some Scene {
        WindowGroup {
            AppRootView(model: model)
        }
    }
}

/// The first view of the window: the app when the store is open, the error screen when it is not.
/// Puts the store, the settings, the router, the workout coordinator and the toast center into the
/// environment (see ``AppModel``).
struct AppRootView: View {
    /// The state of the app.
    let model: AppModel

    @Environment(\.scenePhase) private var scenePhase

    var body: some View {
        Group {
            switch model.state {
            case .ready(let dependencies):
                RootView()
                    .modelContainer(dependencies.container)
                    .environment(dependencies.settings)
                    .environment(model.router)
                    .environment(model.activeWorkout)
                    .environment(model.undoToasts)
                    .onChange(of: scenePhase) { _, phase in
                        // Another process (a widget button, an intent) may have written settings.
                        if phase == .active {
                            dependencies.settings.reload()
                        }
                    }
            case .failed(let error):
                StoreErrorView(error: error) {
                    model.retry()
                }
            }
        }
        .preferredColorScheme(model.options.appearance?.colorScheme)
    }
}
