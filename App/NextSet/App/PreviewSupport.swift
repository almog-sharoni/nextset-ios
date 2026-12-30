import LiftData
import SwiftData
import SwiftUI

extension View {
    /// Everything a screen of the app expects in its environment, for `#Preview` blocks: ``AppServices``
    /// on an in-memory store with the exercise library and the example plan, settings on a throw-away
    /// defaults suite, a router and a workout coordinator. Without a store (it could not be created)
    /// the services are missing and a screen that needs them cannot be previewed.
    ///
    /// ```swift
    /// #Preview { SettingsView().shellPreviewEnvironment() }
    /// ```
    @MainActor
    func shellPreviewEnvironment() -> some View {
        let settings = SharedSettings(defaults: UserDefaults(suiteName: "NextSet.previews") ?? .standard)
        settings.onboardingCompleted = true
        let content = self
            .environment(settings)
            .environment(AppRouter())
            .environment(ActiveWorkoutCoordinator())
        if let container = try? ModelContainerFactory.make(inMemory: true) {
            let services = AppServices(container: container, settings: settings)
            _ = try? services.seed.install(examplePlan: true)
            return AnyView(content.environment(services).modelContainer(container))
        }
        return AnyView(content)
    }
}
