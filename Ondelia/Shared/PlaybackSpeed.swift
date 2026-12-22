import Foundation

/// The speeds offered in Settings, in the player, in the car and on the watch.
enum PlaybackSpeed {
    static let choices: [Float] = [0.75, 1.0, 1.25, 1.5, 1.75, 2.0, 2.5, 3.0]
    static let range: ClosedRange<Float> = 0.5...3.0
    /// What the player's Slower and Faster change the speed by.
    static let fineStep: Float = 0.05

    static func displayName(_ speed: Float) -> String {
        "\(speed.formatted(.number.precision(.fractionLength(0...2))))x"
    }

    /// The choices, with the current speed in its place when it lies between two of them.
    static func choices(including current: Float) -> [Float] {
        guard !choices.contains(where: { isSame($0, current) }), current > 0 else { return choices }
        return (choices + [current]).sorted()
    }

    static func isSame(_ lhs: Float, _ rhs: Float) -> Bool { abs(lhs - rhs) < 0.01 }

    /// One fine step, on the grid of steps whatever the speed was before, inside the range.
    static func stepped(_ speed: Float, by steps: Int) -> Float {
        min(max(rounded(speed) + Float(steps) * fineStep, range.lowerBound), range.upperBound).onGrid
    }

    /// The next choice up or down from a speed that need not be one, itself at either end.
    static func choice(from speed: Float, by step: Int) -> Float {
        if step > 0 { return choices.first { $0 > speed && !isSame($0, speed) } ?? max(speed, choices.last ?? speed) }
        return choices.last { $0 < speed && !isSame($0, speed) } ?? min(speed, choices.first ?? speed)
    }

    /// Without the crumbs that adding 0.05 over and over leaves behind.
    private static func rounded(_ speed: Float) -> Float { (speed * 100).rounded() / 100 }
}

private extension Float {
    var onGrid: Float { (self / PlaybackSpeed.fineStep).rounded() * 5 / 100 }
}
