// swift-tools-version: 5.9
import PackageDescription

// Four standalone TechDeck patterns. Foundation + XCTest only, so
// `swift test` runs the same on Linux and macOS.
let package = Package(
    name: "TechDeckPatterns",
    products: [
        .library(name: "FixtureIsolation", targets: ["FixtureIsolation"]),
        .library(name: "CueFade", targets: ["CueFade"]),
        .library(name: "PlaybackHold", targets: ["PlaybackHold"]),
        .library(name: "CompanionSync", targets: ["CompanionSync"]),
    ],
    targets: [
        .target(
            name: "FixtureIsolation",
            path: "Sources/01-show-safety-fixture-isolation",
            exclude: ["README.md"]
        ),
        .testTarget(
            name: "FixtureIsolationTests",
            dependencies: ["FixtureIsolation"],
            path: "Tests/01-show-safety-fixture-isolation"
        ),
        .target(
            name: "CueFade",
            path: "Sources/02-cue-fade-ramp-interpolation",
            exclude: ["README.md"]
        ),
        .testTarget(
            name: "CueFadeTests",
            dependencies: ["CueFade"],
            path: "Tests/02-cue-fade-ramp-interpolation"
        ),
        .target(
            name: "PlaybackHold",
            path: "Sources/03-playback-hold-state-machine",
            exclude: ["README.md"]
        ),
        .testTarget(
            name: "PlaybackHoldTests",
            dependencies: ["PlaybackHold"],
            path: "Tests/03-playback-hold-state-machine"
        ),
        .target(
            name: "CompanionSync",
            path: "Sources/04-companion-sync-protocol",
            exclude: ["README.md"]
        ),
        .testTarget(
            name: "CompanionSyncTests",
            dependencies: ["CompanionSync"],
            path: "Tests/04-companion-sync-protocol"
        ),
    ]
)
