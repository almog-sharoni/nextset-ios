// swift-tools-version: 6.0
import PackageDescription

// NextSet's vector drawings. Foundation only; no UI, no GPU, no artwork files. Shapes are data, the app draws them.
// MuscleKit: which muscles an exercise works. MotionKit: exercise figures computed from a posed 3D skeleton. BodyMapKit: the front and back muscle map.
// BodyKit: 3D bodies moved by MotionKit's poses (docs/BODY_LAYOUT.md).
// LiftCore is used for the `MuscleGroup` names and the seed exercise IDs.
//
// The drawing code is optimised in debug builds too: one frame takes about 20 times longer without, and debug builds are
// what runs on the simulator, in the UI tests and from Xcode on a phone. Allowed because the app uses the package by path.
let fast: [SwiftSetting] = [.unsafeFlags(["-O"], .when(configuration: .debug))]

let package = Package(
    name: "MotionKit",
    platforms: [.iOS("26.0"), .watchOS("26.0"), .macOS(.v14)],
    products: [
        .library(name: "MotionKit", targets: ["MotionKit"]),
        .library(name: "BodyMapKit", targets: ["BodyMapKit"]),
        .library(name: "MuscleKit", targets: ["MuscleKit"]),
        .library(name: "BodyKit", targets: ["BodyKit"]),
        .executable(name: "body-pack", targets: ["body-pack"]),
        .executable(name: "motion-render", targets: ["motion-render"]),
    ],
    dependencies: [.package(path: "../LiftCore")],
    targets: [
        // The one muscle table that both drawings read.
        .target(name: "MuscleKit", dependencies: ["LiftCore"]),
        .target(name: "MotionKit", dependencies: ["LiftCore", "MuscleKit"], swiftSettings: fast),
        .target(name: "BodyMapKit", dependencies: ["LiftCore", "MuscleKit"], swiftSettings: fast),
        .executableTarget(name: "motion-render", dependencies: ["MotionKit"]),
        // The 3D bodies: everything but the calls of Metal, without UIKit. The app draws them only behind a debug argument.
        .target(name: "BodyKit", dependencies: ["MotionKit"], resources: [.copy("Bodies")], swiftSettings: fast),
        .executableTarget(name: "body-pack", dependencies: ["BodyKit", "MotionKit"]),
        .testTarget(name: "BodyKitTests", dependencies: ["BodyKit", "MotionKit"], resources: [.copy("Fixtures")]),
        .testTarget(name: "MotionKitTests", dependencies: ["MotionKit"]),
        .testTarget(name: "BodyMapKitTests", dependencies: ["BodyMapKit"]),
        .testTarget(name: "MuscleKitTests", dependencies: ["MuscleKit", "MotionKit", "BodyMapKit", "LiftCore"]),
    ],
    swiftLanguageModes: [.v6]
)
