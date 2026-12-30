// swift-tools-version: 6.0
import PackageDescription

// NextSet's vector drawings. Foundation only; no UI, no GPU, no artwork files. Shapes are data, the app draws them.
// MuscleKit: which muscles an exercise works. MotionKit: exercise figures computed from a posed 3D skeleton. BodyMapKit: the front and back muscle map.
// LiftCore is used for the `MuscleGroup` names and the seed exercise IDs.
let package = Package(
    name: "MotionKit",
    platforms: [.iOS("26.0"), .watchOS("26.0"), .macOS(.v14)],
    products: [
        .library(name: "MotionKit", targets: ["MotionKit"]),
        .library(name: "BodyMapKit", targets: ["BodyMapKit"]),
        .library(name: "MuscleKit", targets: ["MuscleKit"]),
        .executable(name: "motion-render", targets: ["motion-render"]),
    ],
    dependencies: [.package(path: "../LiftCore")],
    targets: [
        // The one muscle table that both drawings read.
        .target(name: "MuscleKit", dependencies: ["LiftCore"]),
        .target(name: "MotionKit", dependencies: ["LiftCore", "MuscleKit"]),
        .target(name: "BodyMapKit", dependencies: ["LiftCore", "MuscleKit"]),
        .executableTarget(name: "motion-render", dependencies: ["MotionKit"]),
        .testTarget(name: "MotionKitTests", dependencies: ["MotionKit"]),
        .testTarget(name: "BodyMapKitTests", dependencies: ["BodyMapKit"]),
        .testTarget(name: "MuscleKitTests", dependencies: ["MuscleKit", "MotionKit", "BodyMapKit", "LiftCore"]),
    ],
    swiftLanguageModes: [.v6]
)
