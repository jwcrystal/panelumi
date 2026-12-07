// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "Panelumi",
    platforms: [.macOS(.v14)],
    products: [
        .library(name: "PanelumiKit", targets: ["PanelumiKit"]),
        .library(name: "PanelumiCore", targets: ["PanelumiCore"]),
        .executable(name: "Panelumi", targets: ["Panelumi"]),
    ],
    targets: [
        .target(name: "PanelumiKit"),
        .target(name: "PanelumiCore", dependencies: ["PanelumiKit"]),
        .executableTarget(name: "Panelumi", dependencies: ["PanelumiCore"]),
        .testTarget(name: "PanelumiKitTests", dependencies: ["PanelumiKit"]),
        .testTarget(name: "ScreenshotTests", dependencies: ["PanelumiCore"]),
        // Guards the consuming side of the handoff contract: an ordinary client
        // of PanelumiCore, not a @testable one, so removing `Sendable` or
        // making an initializer internal fails here under complete concurrency
        // checking with warnings as errors. It cannot catch a non-Sendable
        // stored property added to `CaptureHandoff` that keeps `: Sendable`:
        // PanelumiCore builds in Swift 5 language mode, where that is only a
        // warning CI does not gate, so the test target stays green. Sealing
        // that definition-side hole needs PanelumiCore itself moved to the
        // Swift 6 language mode. `.swiftLanguageMode(.v6)` is not used here
        // because it requires a tools-version bump past the 5.9 baseline.
        .testTarget(
            name: "HandoffContractTests",
            dependencies: ["PanelumiCore"],
            swiftSettings: [.unsafeFlags(["-strict-concurrency=complete", "-warnings-as-errors"])]
        ),
    ]
)
