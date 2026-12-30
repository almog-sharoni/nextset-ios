import Foundation
import LiftCore
import LiftData
import SwiftData
import Testing
@testable import NextSet

/// What the onboarding writes, and the helpers of the Settings and About screens.
@MainActor
@Suite("Shell onboarding and settings")
struct ShellOnboardingSettingsTests {
    /// A store and settings of their own for one test.
    private struct Scene {
        let store: TestStore
        let scratch: ScratchDefaults
        let settings: SharedSettings

        @MainActor
        init() throws {
            store = try TestStore()
            scratch = try ScratchDefaults()
            settings = SharedSettings(defaults: scratch.defaults)
        }

        @MainActor
        var setup: OnboardingSetup { OnboardingSetup(context: store.context, settings: settings) }
    }

    private func mondayCalendar() -> Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.firstWeekday = 2
        return calendar
    }

    // MARK: Onboarding

    @Test("The example plan choice seeds the library and the active example plan")
    func examplePlan() throws {
        let scene = try Scene()
        defer { scene.scratch.remove() }
        #expect(!scene.settings.onboardingCompleted)

        try scene.setup.complete(plan: .examplePlan, unit: .lb, ownPlanName: "My plan", calendar: mondayCalendar())

        let plans = try scene.store.saved.planRecords()
        #expect(plans.count == 1)
        #expect(plans.first?.name == SeedData.examplePlanName)
        #expect(plans.first?.isActive == true)
        #expect(plans.first?.days.count == 4)
        #expect(try scene.store.saved.exerciseRecords().count == SeedData.exerciseLibrary().count)
        #expect(scene.settings.weightUnit == .lb)
        #expect(scene.settings.firstWeekday == 2)
        #expect(scene.settings.onboardingCompleted)
    }

    @Test("Build my own creates one empty active plan with the given name, and still seeds the library")
    func ownPlan() throws {
        let scene = try Scene()
        defer { scene.scratch.remove() }

        try scene.setup.complete(
            plan: .ownPlan,
            unit: .kg,
            ownPlanName: "התוכנית שלי",
            calendar: mondayCalendar(),
            now: Sample.base
        )

        let plans = try scene.store.saved.planRecords()
        #expect(plans.count == 1)
        #expect(plans.first?.name == "התוכנית שלי")
        #expect(plans.first?.isActive == true)
        #expect(plans.first?.days.isEmpty == true)
        #expect(plans.first?.updatedAt == Sample.base)
        #expect(try scene.store.saved.exerciseRecords().count == SeedData.exerciseLibrary().count)
        #expect(scene.settings.weightUnit == .kg)
        #expect(scene.settings.onboardingCompleted)
    }

    @Test("Running the setup twice adds nothing twice")
    func idempotent() throws {
        let scene = try Scene()
        defer { scene.scratch.remove() }
        try scene.setup.complete(plan: .ownPlan, unit: .kg, ownPlanName: "A")
        try scene.setup.complete(plan: .ownPlan, unit: .lb, ownPlanName: "B")
        let plans = try scene.store.saved.planRecords()
        #expect(plans.map(\.name) == ["A"])
        #expect(try scene.store.saved.exerciseRecords().count == SeedData.exerciseLibrary().count)
        #expect(scene.settings.weightUnit == .lb)
    }

    @Test("A stored first weekday is kept")
    func firstWeekdayIsKept() throws {
        let scene = try Scene()
        defer { scene.scratch.remove() }
        scene.settings.firstWeekday = 7
        try scene.setup.complete(plan: .examplePlan, unit: .kg, ownPlanName: "A", calendar: mondayCalendar())
        #expect(scene.settings.firstWeekday == 7)
    }

    @Test("Pounds are suggested where the region uses US measures, kilograms elsewhere")
    func suggestedUnit() {
        #expect(OnboardingSetup.suggestedUnit(for: Locale(identifier: "en_US")) == .lb)
        #expect(OnboardingSetup.suggestedUnit(for: Locale(identifier: "he_IL")) == .kg)
        #expect(OnboardingSetup.suggestedUnit(for: Locale(identifier: "de_DE")) == .kg)
    }

    // MARK: Settings and About

    @Test("Weekday names come from the locale")
    func weekdayNames() {
        let english = Locale(identifier: "en_US")
        #expect(SettingsView.weekdayName(1, locale: english) == "Sunday")
        #expect(SettingsView.weekdayName(2, locale: english) == "Monday")
        #expect(SettingsView.weekdayName(7, locale: english) == "Saturday")
        #expect(SettingsView.weekdayName(1, locale: Locale(identifier: "he_IL")) == "יום ראשון")
        #expect(SettingsView.weekdayName(0, locale: english).isEmpty)
        #expect(SettingsView.weekdayName(8, locale: english).isEmpty)
    }

    @Test("Settings offer kg and lb")
    func units() {
        #expect(SettingsView.units == [.kg, .lb])
    }

    @Test("The version text has the version and the build number")
    func versionText() throws {
        let both = try ScratchBundle(info: ["CFBundleShortVersionString": "1.2", "CFBundleVersion": "34"])
        defer { both.remove() }
        #expect(AboutView.versionText(bundle: both.bundle) == "1.2 (34)")
        let main = AboutView.versionText()
        #expect(main != "–")
        #expect(main.contains("("))
    }

    @Test("The app name on the About screen is the Home Screen name")
    func appName() {
        #expect(["NextSet", "הסט הבא"].contains(AboutView.appName()))
    }

    // MARK: String Catalog

    @Test("Shell strings have their Hebrew in the compiled catalog", arguments: [
        ("Settings", "הגדרות"),
        ("Exercise library", "מאגר תרגילים"),
        ("Start workout", "התחל אימון"),
        ("Finish workout", "סיום אימון"),
        ("Undo", "ביטול"),
        ("Weight unit", "יחידת משקל"),
        ("Welcome to NextSet", "ברוכים הבאים אל הסט הבא"),
        ("Step %lld of %lld", "שלב %1$lld מתוך %2$lld"),
        ("%@ kilograms", "%@ קילוגרם"),
    ])
    func hebrewStrings(key: String, expected: String) throws {
        let path = try #require(Bundle.main.path(forResource: "he", ofType: "lproj"))
        let hebrew = try #require(Bundle(path: path))
        #expect(hebrew.localizedString(forKey: key, value: "<missing>", table: nil) == expected)
    }
}
