// swift-tools-version: 6.2
import PackageDescription

/// What the iPhone and the Apple Watch say to each other, and the iPhone's list of chapters still
/// to send. Neither WatchConnectivity nor the data models: each app applies the messages to its
/// own library. macOS is only there so that `swift test` runs without a simulator.
let package = Package(
    name: "WatchSync",
    platforms: [.iOS(.v26), .watchOS(.v26), .macOS(.v26)],
    products: [
        .library(name: "WatchSync", targets: ["WatchSync"])
    ],
    dependencies: [
        .package(path: "../AudiobookShelfClient")
    ],
    targets: [
        .target(
            name: "WatchSync",
            dependencies: [.product(name: "AudiobookShelfClient", package: "AudiobookShelfClient")]
        ),
        .testTarget(name: "WatchSyncTests", dependencies: ["WatchSync"])
    ],
    swiftLanguageModes: [.v6]
)
