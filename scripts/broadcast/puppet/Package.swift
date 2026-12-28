// swift-tools-version:5.9
// The living painting's engine, tried without Xcode (on Linux, in Docker). See README.md.
//
// Nothing here is a copy: every target compiles the app's own files through links.
//   PuppetCheck      replays the workshop's golden games on PuppetCore.swift and compares every number
//   ChessGameKiller  PuppetCore.swift alone, under the app's module name, so that the app's own
//                    test file (ChessGameKillerTests/PuppetCoreTests.swift) can be run here as it is
import PackageDescription

let package = Package(
    name: "PuppetCheck",
    targets: [
        .executableTarget(name: "PuppetCheck", path: "Sources/PuppetCheck"),
        .target(name: "ChessGameKiller", path: "Sources/ChessGameKiller"),
        .testTarget(name: "PuppetCoreTests", dependencies: ["ChessGameKiller"], path: "Tests/PuppetCoreTests")
    ]
)
