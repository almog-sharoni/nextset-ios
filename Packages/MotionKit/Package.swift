// swift-tools-version: 6.0
import PackageDescription

// MotionKit: exercise figures as 2D vector shapes, computed from a posed 3D skeleton.
// Foundation only. LiftCore is used for one thing: the `MuscleGroup` names.
let package = Package(
    name: "MotionKit",
    platforms: [.iOS("26.0"), .watchOS("26.0"), .macOS(.v14)],
    products: [
        .library(name: "MotionKit", targets: ["MotionKit"]),
        .executable(name: "motion-render", targets: ["motion-render"]),
    ],
    dependencies: [.package(path: "../LiftCore")],
    targets: [
        .target(name: "MotionKit", dependencies: ["LiftCore"]),
        .executableTarget(name: "motion-render", dependencies: ["MotionKit"]),
        .testTarget(name: "MotionKitTests", dependencies: ["MotionKit"]),
    ],
    swiftLanguageModes: [.v6]
)
