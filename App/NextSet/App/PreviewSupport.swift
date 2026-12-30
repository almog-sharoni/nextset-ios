import LiftData
import SwiftData
import SwiftUI

extension View {
    /// Everything a screen of the app expects in its environment, for `#Preview` blocks: an in-memory
    /// store with the exercise library and the example plan, settings on a throw-away defaults suite,
    /// a router, a workout coordinator and a toast center.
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
            .environment(UndoToastCenter())
        if let container = try? ModelContainerFactory.make(inMemory: true) {
            _ = try? SeedStore(context: container.mainContext).install(examplePlan: true)
            return AnyView(content.modelContainer(container))
        }
        return AnyView(content)
    }
}
