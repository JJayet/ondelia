import Foundation

/// Tells a deliberate shake from a nudge: several hard jolts within a second.
struct ShakeDetector {
    /// In g; a phone lying still reads 1.
    private static let jolt = 2.0
    private static let jolts = 3
    private static let window: TimeInterval = 1

    private var isJolting = false
    private var recent: [TimeInterval] = []

    /// True on the reading that completes a shake.
    mutating func add(x: Double, y: Double, z: Double, at time: TimeInterval) -> Bool {
        let wasJolting = isJolting
        isJolting = (x * x + y * y + z * z).squareRoot() > Self.jolt
        // One jolt lasts several readings.
        guard isJolting, !wasJolting else { return false }
        recent = recent.filter { time - $0 < Self.window } + [time]
        guard recent.count >= Self.jolts else { return false }
        recent = []
        return true
    }
}
