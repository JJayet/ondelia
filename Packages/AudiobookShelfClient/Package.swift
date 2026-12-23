// swift-tools-version: 6.2
import PackageDescription

/// Talking to an AudiobookShelf server: requests, sign-in and tokens. What the app stores and
/// shows stays in the app. `NetworkSupport` is what the Hardcover client needs too. macOS is
/// only there so that `swift test` runs without a simulator.
let package = Package(
    name: "AudiobookShelfClient",
    platforms: [.iOS(.v26), .watchOS(.v26), .macOS(.v26)],
    products: [
        .library(name: "AudiobookShelfClient", targets: ["AudiobookShelfClient"]),
        .library(name: "NetworkSupport", targets: ["NetworkSupport"])
    ],
    targets: [
        .target(name: "NetworkSupport"),
        .target(name: "AudiobookShelfClient", dependencies: ["NetworkSupport"]),
        .testTarget(name: "AudiobookShelfClientTests", dependencies: ["AudiobookShelfClient", "NetworkSupport"])
    ],
    swiftLanguageModes: [.v6]
)
