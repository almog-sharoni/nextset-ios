import LiftData
import Observation
import SwiftUI

/// The state of the running app: whether the store is open, and the objects every screen shares.
///
/// Created once by ``NextSetApp``. The shared objects are put into the environment by ``AppRootView``:
///
/// | Environment | Type | What it is |
/// |---|---|---|
/// | `@Environment(AppServices.self)` | ``AppServices`` | the data layer: the stores, the change counters, the undo service |
/// | `@Environment(SharedSettings.self)` | `SharedSettings` | units, first weekday, timer sound, haptics, onboarding |
/// | `@Environment(AppRouter.self)` | ``AppRouter`` | selected tab, navigation paths, deep links |
/// | `@Environment(ActiveWorkoutCoordinator.self)` | ``ActiveWorkoutCoordinator`` | the open workout and its cover |
///
/// The SwiftData container is in the environment too (`.modelContainer`), for the UI-test probe only:
/// screens read and write through ``AppServices``.
@MainActor
@Observable
final class AppModel {
    /// Whether the app can show its screens.
    enum State {
        /// The store is open.
        case ready(AppServices)
        /// The store could not be opened; ``StoreErrorView`` is shown.
        case failed(ModelContainerError)
    }

    /// How the process was started.
    let options: LaunchOptions
    /// Navigation state.
    let router = AppRouter()
    /// The open workout.
    let activeWorkout = ActiveWorkoutCoordinator()

    /// The store, or the reason it is not available.
    private(set) var state: State

    /// Opens the store for this launch.
    /// - Parameter options: How the process was started; the real launch options by default.
    init(options: LaunchOptions = LaunchEnvironment.options) {
        self.options = options
        state = AppModel.load(options: options)
    }

    /// Tries to open the store again after a failure.
    func retry() {
        state = AppModel.load(options: options)
    }

    private static func load(options: LaunchOptions) -> State {
        switch AppBootstrap.start(options: options) {
        case .success(let services): .ready(services)
        case .failure(let error): .failed(error)
        }
    }
}

extension LaunchOptions.Appearance {
    /// The SwiftUI colour scheme of the forced appearance.
    var colorScheme: ColorScheme {
        switch self {
        case .light: .light
        case .dark: .dark
        }
    }
}
