// swift-tools-version: 6.0
import PackageDescription

// NextSet's vector drawings. Foundation only; no UI, no GPU, no artwork files. Shapes are data, the app draws them.
// MotionKit: exercise figures computed from a posed 3D skeleton. BodyMapKit: the front and back muscle map.
// LiftCore is used for the `MuscleGroup` names and the seed exercise IDs.
let package = Package(
    name: "MotionKit",
    platforms: [.iOS("26.0"), .watchOS("26.0"), .macOS(.v14)],
    products: [
        .library(name: "MotionKit", targets: ["MotionKit"]),
        .library(name: "BodyMapKit", targets: ["BodyMapKit"]),
        .executable(name: "motion-render", targets: ["motion-render"]),
    ],
    dependencies: [.package(path: "../LiftCore")],
    targets: [
        .target(name: "MotionKit", dependencies: ["LiftCore"]),
        .target(name: "BodyMapKit", dependencies: ["LiftCore"]),
        .executableTarget(name: "motion-render", dependencies: ["MotionKit"]),
        .testTarget(name: "MotionKitTests", dependencies: ["MotionKit"]),
        .testTarget(name: "BodyMapKitTests", dependencies: ["BodyMapKit"]),
    ],
    swiftLanguageModes: [.v6]
)
