// swift-tools-version: 6.2
import PackageDescription

/// What the library stores, on the iPhone and the watch and in iCloud, with every released version
/// of it (`docs/adr/0006-released-models-are-frozen.md`). Only the data: how it is worded and shown
/// stays in the apps. macOS is only there so that `swift test` runs without a simulator.
let package = Package(
    name: "LibraryModels",
    platforms: [.iOS(.v26), .watchOS(.v26), .macOS(.v26)],
    products: [
        .library(name: "LibraryModels", targets: ["LibraryModels"])
    ],
    targets: [
        .target(name: "LibraryModels"),
        .testTarget(name: "LibraryModelsTests", dependencies: ["LibraryModels"])
    ],
    swiftLanguageModes: [.v6]
)
