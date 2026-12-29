// swift-tools-version: 6.0
import PackageDescription

// LiftData: the SwiftData layer of NextSet (@Model classes, the ModelContainer factory, record mapping, stores).
// Apple platforms only: SwiftData does not exist on Linux, so this package is compiled and tested in CI on macOS
// (through the NextSet Xcode project), never in the Linux container. No third-party dependencies.
let package = Package(
    name: "LiftData",
    platforms: [
        .iOS("26.0"),
        .watchOS("26.0"),
        // macOS is listed only so that the package can be opened and built on its own on a Mac.
        .macOS("26.0"),
    ],
    products: [
        .library(name: "LiftData", targets: ["LiftData"]),
    ],
    dependencies: [
        .package(path: "../LiftCore"),
    ],
    targets: [
        .target(
            name: "LiftData",
            dependencies: [
                .product(name: "LiftCore", package: "LiftCore"),
            ]
        ),
    ],
    swiftLanguageModes: [.v6]
)
