// swift-tools-version: 6.0
import PackageDescription

// LiftCore: the pure-logic core of NextSet.
// Foundation only: no UI, no SwiftData, no third-party dependencies. Builds on Linux and on Apple platforms.
let package = Package(
    name: "LiftCore",
    platforms: [
        .iOS("26.0"),
        .watchOS("26.0"),
        // macOS is listed only so that `swift test` can run on a macOS CI runner.
        .macOS(.v14),
    ],
    products: [
        .library(name: "LiftCore", targets: ["LiftCore"]),
    ],
    targets: [
        .target(name: "LiftCore"),
        .testTarget(name: "LiftCoreTests", dependencies: ["LiftCore"]),
    ],
    swiftLanguageModes: [.v6]
)
