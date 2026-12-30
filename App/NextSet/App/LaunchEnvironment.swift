import Foundation

/// How the current process was started: normally, by the UI tests, or as the host of the unit tests.
///
/// Code that opens the SwiftData store, asks for permissions or schedules notifications must check
/// ``usesEphemeralData`` first, so that tests never touch real data.
enum LaunchEnvironment {
    /// Launch argument passed by the UI tests (ARCHITECTURE section 7).
    static let uiTestingArgument = "-uiTesting"

    /// Environment variable that XCTest sets in the process that hosts a test bundle.
    static let testConfigurationVariable = "XCTestConfigurationFilePath"

    /// `true` when the app was launched by the UI tests with `-uiTesting`.
    static var isUITesting: Bool {
        isUITesting(arguments: ProcessInfo.processInfo.arguments)
    }

    /// `true` when the app is running only as the host of the unit-test bundle.
    static var isHostingUnitTests: Bool {
        isHostingUnitTests(environment: ProcessInfo.processInfo.environment)
    }

    /// `true` when nothing may be read from or written to the user's real data: UI tests and unit tests.
    static var usesEphemeralData: Bool {
        isUITesting || isHostingUnitTests
    }

    /// Whether `arguments` contain the UI-testing flag.
    static func isUITesting(arguments: [String]) -> Bool {
        arguments.contains(uiTestingArgument)
    }

    /// Whether `environment` belongs to a process that hosts a test bundle.
    static func isHostingUnitTests(environment: [String: String]) -> Bool {
        environment[testConfigurationVariable] != nil
    }
}
