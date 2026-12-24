// swift-tools-version: 6.2
import PackageDescription

/// Plays an audiobook's files, on the device or streamed, as one timeline, and knows which files
/// are audio and safe to open. Neither the library nor the audio session: each app has its own.
/// macOS is only there so that `swift test` runs without a simulator.
let package = Package(
    name: "Playback",
    platforms: [.iOS(.v26), .watchOS(.v26), .macOS(.v26)],
    products: [
        .library(name: "Playback", targets: ["Playback"])
    ],
    targets: [
        .target(name: "Playback"),
        .testTarget(name: "PlaybackTests", dependencies: ["Playback"])
    ],
    swiftLanguageModes: [.v6]
)
