// swift-tools-version: 6.0
import PackageDescription

// MotionKit: vector drawings for NextSet. Foundation only; no UI, no GPU. Shapes are data, the app draws them.
let package = Package(
    name: "MotionKit",
    platforms: [.iOS("26.0"), .watchOS("26.0"), .macOS(.v14)],
    products: [
        .library(name: "BodyMapKit", targets: ["BodyMapKit"]),
    ],
    dependencies: [.package(path: "../LiftCore")],
    targets: [
        .target(name: "BodyMapKit", dependencies: [.product(name: "LiftCore", package: "LiftCore")]),
        .testTarget(name: "BodyMapKitTests", dependencies: ["BodyMapKit"]),
    ],
    swiftLanguageModes: [.v6]
)
