import Foundation

/// Where the sea stands at each moment of the first launch, on the design's canvas of 402 by 874.
enum SeaPose: Equatable, Sendable {
    /// The book, large, on a low sea.
    case open
    /// The sea high and the book small, to leave room for the choices under it.
    case choosing
    case finding
    /// The book has sunk, and covers come up in its place.
    case arrived
    /// The water rises over the whole screen.
    case diving

    fileprivate var level: Double {
        switch self {
        case .open: 0
        case .choosing: -196
        case .finding: -184
        case .arrived: -6
        case .diving: -760
        }
    }

    fileprivate var top: Double {
        switch self {
        case .open: 0
        case .choosing: -48
        case .finding: -46
        case .arrived, .diving: 10
        }
    }

    fileprivate var scale: Double {
        switch self {
        case .open: 1
        case .choosing, .finding: 0.68
        case .arrived, .diving: 0.92
        }
    }

    fileprivate var hasBook: Bool { self != .arrived && self != .diving }
}

/// The sea at one instant: everything needed to draw it, and nothing that moves on its own.
struct SeaFrame: Sendable {
    static let layerCount = 7
    /// The first two layers are behind the book, the others in front.
    static let layersBehind = 0..<2
    static let layersInFront = 2..<layerCount
    /// The middle of the design's canvas, where the book is.
    static let middle = 201.0

    /// Each layer's height at rest and how far it swings.
    private static let layers: [(y: Double, swing: Double)] = [
        (380, 13), (409, 12.5), (438, 12), (470, 11), (504, 10), (538, 8.5), (574, 6.5)
    ]

    fileprivate(set) var pose = SeaPose.open
    fileprivate(set) var time = 0.0
    /// Since the pose last changed.
    fileprivate(set) var elapsed = 0.0
    fileprivate(set) var level = 0.0
    fileprivate(set) var top = 0.0
    fileprivate(set) var scale = 1.0
    fileprivate(set) var sink = 0.0
    /// 1 as the pose changes, then dies down: the sea answers each step.
    fileprivate(set) var surge = 0.0
    /// How far each cover has come up, in the order they do.
    fileprivate(set) var rise = [0.0, 0, 0]
    /// The sky, the five colours of the sea from the horizon, the rings.
    fileprivate(set) var colors: [PaletteColor] = []

    private var swell: Double { 1 + surge * 0.6 }

    /// The height of a layer's crest: two swells that cross, over a slow tide.
    func crest(_ layer: Int, at x: Double) -> Double {
        let (y, swing) = Self.layers[layer]
        let phase = Double(layer) * 0.85
        let waves = 0.72 * sin(0.0165 * x + phase + time * 0.34) + 0.28 * sin(0.031 * x - phase * 0.7 + time * 0.22)
        return y + level + swing * swell * waves + 2 * sin(time * 0.4 + Double(layer) * 0.5)
    }

    /// Where the point at `x` leans to, so that a crest hangs a little forward.
    func lean(_ layer: Int, at x: Double) -> Double {
        x - Self.layers[layer].swing * swell * 0.8 * cos(0.0165 * x + Double(layer) * 0.85 + time * 0.34)
    }

    func color(ofLayer layer: Int) -> PaletteColor {
        let place = Double(layer) * 4 / Double(Self.layerCount - 1)
        let first = min(3, Int(place))
        return colors[first + 1].mixed(with: colors[first + 2], by: place - Double(first))
    }

    var sky: PaletteColor { colors[0] }
    var ring: PaletteColor { colors[6] }
    /// The rings stay faint once there is no moon for them to circle.
    var ringStrength: Double { pose.hasBook ? 1 : 0.45 + 0.55 * max(0, 1 - sink / 200) }

    /// How far the second layer, which the book floats on, is lifted at `x`.
    private func lift(at x: Double) -> Double { crest(1, at: x) - Self.layers[1].y - level }

    // MARK: The book

    var showsBook: Bool { sink < 340 }

    var bookOffset: Double {
        let bob = 4 * sin(time * 0.6) + lift(at: Self.middle) * 0.4
        return top + (401 + bob) * scale - 401 + sink
    }

    var bookTilt: Double {
        let slope = atan2(crest(1, at: 290) - crest(1, at: 110), 180) * 180 / .pi
        return slope * 0.5 + 0.8 * sin(time * 0.5) + sink * 0.03
    }

    // MARK: The covers

    func coverOffset(turn: Int, middle: Double) -> Double {
        let bob = lift(at: middle) * 0.5 + 3.5 * sin(time * 0.75 + Double(turn) * 2)
        return bob + (1 - rise[turn]) * 340 + (pose == .diving ? level * -0.12 : 0)
    }

    func coverTilt(turn: Int, angle: Double) -> Double {
        angle + 1.6 * sin(time * 0.6 + Double(turn) * 1.7) + (1 - rise[turn]) * angle
    }
}

/// Moves the sea from one frame to the next, towards the pose and the colours asked for.
///
/// Not observed: the timeline that draws the sea asks for each frame.
final class SeaMotion {
    private var sea = SeaFrame()
    private var lastDate: Date?
    private var palette: Palette?
    private var recoloredAt = -9.0

    /// `isStill`: nothing moves by itself, and a change lands at once (Reduce Motion).
    func frame(
        at date: Date, pose: SeaPose, palette: Palette, coverCount: Int, isStill: Bool = false
    ) -> SeaFrame {
        // At most a twentieth of a second: back from the background, the sea goes on from where it was.
        let step = isStill ? 9 : min(0.05, max(0, lastDate.map(date.timeIntervalSince) ?? 0))
        lastDate = date

        if pose != sea.pose {
            sea.pose = pose
            sea.surge = 1
            sea.elapsed = 0
        }
        if let former = self.palette, former != palette {
            sea.surge = max(sea.surge, 0.55)
            recoloredAt = sea.time
        }
        self.palette = palette

        if !isStill { sea.time += step }
        sea.elapsed += step

        func ease(_ value: Double, to target: Double, speed: Double) -> Double {
            value + (target - value) * (1 - exp(-step * speed))
        }
        sea.level = ease(sea.level, to: pose.level, speed: 3)
        sea.top = ease(sea.top, to: pose.top, speed: 3.2)
        sea.scale = ease(sea.scale, to: pose.scale, speed: 3.2)
        sea.sink = pose.hasBook
            ? ease(sea.sink, to: 0, speed: 3.4)
            : ease(sea.sink, to: 360, speed: 2.6)
        sea.surge = ease(sea.surge, to: 0, speed: 0.9)
        for turn in sea.rise.indices {
            let isUp = !pose.hasBook && turn < coverCount && (isStill || sea.elapsed > 0.45 + Double(turn) * 0.16)
            sea.rise[turn] = ease(sea.rise[turn], to: isUp ? 1 : 0, speed: 3.2)
        }

        let wanted = [palette.sky] + palette.sea + [palette.ring]
        guard sea.colors.count == wanted.count else {
            sea.colors = wanted
            return sea
        }
        // The new colour spreads from the sky down to the listener.
        for index in wanted.indices where isStill || sea.time - recoloredAt >= Double(index) * 0.07 {
            sea.colors[index] = sea.colors[index].mixed(with: wanted[index], by: 1 - exp(-step * 5))
        }
        return sea
    }
}
