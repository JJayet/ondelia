// swift-tools-version: 6.2
import PackageDescription

/// What the apps tell their widgets, and the commands the widgets send back. macOS is only
/// there so that `swift test` runs without a simulator.
let package = Package(
    name: "NowPlayingShared",
    platforms: [.iOS(.v26), .watchOS(.v26), .macOS(.v26)],
    products: [.library(name: "NowPlayingShared", targets: ["NowPlayingShared"])],
    targets: [
        .target(name: "NowPlayingShared"),
        .testTarget(name: "NowPlayingSharedTests", dependencies: ["NowPlayingShared"])
    ],
    swiftLanguageModes: [.v6]
)
