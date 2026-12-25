import LibraryModels
import SwiftUI

/// A cover that comes up from the sea once the books are there.
enum OnboardingCover: Identifiable {
    case book(AudiobookModel)
    case server(item: String, title: String)

    var id: String {
        switch self {
        case .book(let book): book.id.uuidString
        case .server(let item, _): item
        }
    }
}

/// The first launch behind its text: a sea cut out of paper in the listener's colour, an open
/// book riding on it, rings around the moon. It fills the window whatever its shape; the book
/// and the swell keep the design's proportions.
struct OnboardingScene: View {
    let pose: SeaPose
    /// The first in front, two others behind it.
    var covers: [OnboardingCover] = []
    /// Where the book is, across the window; its middle when nil.
    var bookCenter: CGFloat?
    /// Stopped once the last change has played out, to go on from there.
    var isPaused = false

    private let themeManager = ThemeManager.shared
    @State private var motion = SeaMotion()
    /// The last change has played out, and only the slow swell is left.
    @State private var isSettled = false
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let accent = themeManager.accentColor
        let isDark = colorScheme == .dark
        let palette = accent.palette(dark: isDark)

        GeometryReader { geometry in
            let canvas = SeaCanvas(
                size: geometry.size, center: bookCenter ?? geometry.size.width / 2, isDark: isDark, ink: palette.ink
            )
            // The swell moves a few points a second: half the frames show it as well, and leave the
            // main thread to the listener's taps.
            let schedule = AnimationTimelineSchedule(
                minimumInterval: isSettled ? 1.0 / 30 : nil, paused: reduceMotion || (isPaused && isSettled)
            )
            TimelineView(schedule) { timeline in
                let sea = motion.frame(
                    at: timeline.date, pose: pose, palette: palette, coverCount: covers.count, isStill: reduceMotion
                )
                ZStack {
                    Canvas { context, _ in canvas.drawBehind(sea, in: &context) }
                    book(accent.bookArt(dark: isDark), on: sea, canvas)
                    coversView(on: sea, canvas)
                    Canvas { context, _ in canvas.drawInFront(sea, in: &context) }
                }
                // A colour chosen under `withAnimation` would otherwise animate each frame's move.
                .transaction { $0.animation = nil }
            }
        }
        .ignoresSafeArea()
        .allowsHitTesting(false)
        .accessibilityHidden(true)
        .task(id: Change(pose: pose, accent: accent, isDark: isDark, coverCount: covers.count)) {
            isSettled = false
            try? await Task.sleep(for: .seconds(2))
            if !Task.isCancelled { isSettled = true }
        }
    }

    /// What the sea answers to.
    private struct Change: Equatable {
        let pose: SeaPose
        let accent: AccentColor
        let isDark: Bool
        let coverCount: Int
    }

    private func book(_ art: String, on sea: SeaFrame, _ canvas: SeaCanvas) -> some View {
        let base = UnitPoint(x: 0.5, y: 0.88)
        return ZStack {
            Image(decorative: art)
                .resizable()
                .id(art)
                .transition(.opacity)
        }
        .animation(.easeInOut(duration: 0.6), value: art)
        .frame(width: 330 * canvas.unit, height: 183 * canvas.unit)
        .shadow(color: .black.opacity(0.3), radius: 9 * canvas.unit, y: 14 * canvas.unit)
        .scaleEffect(sea.scale, anchor: base)
        .rotationEffect(.degrees(sea.bookTilt), anchor: base)
        .position(canvas.point(SeaFrame.middle, 331.5 + sea.bookOffset))
        .opacity(sea.showsBook ? 1 : 0)
    }

    private func coversView(on sea: SeaFrame, _ canvas: SeaCanvas) -> some View {
        let places = CoverPlace.places(for: covers.count)
        return ForEach(Array(zip(covers, places)), id: \.0.id) { cover, place in
            let side = place.side * canvas.unit
            Group {
                switch cover {
                case .book(let book):
                    CoverArtView(audiobook: book, size: side, cornerRadius: 16 * canvas.unit)
                case .server(let item, let title):
                    AudiobookShelfCover(
                        item: item, title: title, size: side, cornerRadius: 16 * canvas.unit, shadowOpacity: 0.5
                    )
                }
            }
            .rotationEffect(.degrees(sea.coverTilt(turn: place.turn, angle: place.angle)))
            .position(canvas.point(place.x, place.y + sea.coverOffset(turn: place.turn, middle: place.x)))
            .opacity(sea.rise[place.turn] < 0.01 ? 0 : 1)
            .zIndex(Double(place.turn))
        }
    }
}

/// Where a cover comes to rest, on the design's canvas.
struct CoverPlace {
    /// Its middle.
    let x: Double
    let y: Double
    let side: Double
    let angle: Double
    /// When it comes up, and how far in front it is: the last up is the one in front.
    let turn: Int

    /// In the books' order: the first is in front.
    static func places(for count: Int) -> [Self] {
        switch count {
        case ..<1:
            []
        case 1:
            [Self(x: 201, y: 342, side: 176, angle: 0, turn: 0)]
        case 2:
            [
                Self(x: 144, y: 346, side: 164, angle: -6, turn: 1),
                Self(x: 270, y: 356, side: 144, angle: 7, turn: 0)
            ]
        default:
            [
                Self(x: 201, y: 342, side: 176, angle: 0, turn: 2),
                Self(x: 102, y: 360, side: 136, angle: -9, turn: 0),
                Self(x: 300, y: 360, side: 136, angle: 9, turn: 1)
            ]
        }
    }
}

/// Draws a frame of the sea in a window of any shape: the design's canvas, scaled to fit and
/// centred on the book, its waves carried on to both edges.
struct SeaCanvas: Sendable {
    let size: CGSize
    let center: CGFloat
    let isDark: Bool
    let ink: PaletteColor

    /// How large one point of the design is.
    var unit: Double { min(size.width / 402, size.height / 874) }

    func point(_ x: Double, _ y: Double) -> CGPoint {
        CGPoint(x: center + (x - SeaFrame.middle) * unit, y: y * unit)
    }

    /// The window's edges, on the design's canvas.
    private var left: Double { SeaFrame.middle - center / unit }
    private var right: Double { SeaFrame.middle + (size.width - center) / unit }
    private var bottom: Double { size.height / unit }

    func drawBehind(_ sea: SeaFrame, in context: inout GraphicsContext) {
        guard size.width > 0, size.height > 0 else { return }
        context.fill(Path(CGRect(origin: .zero, size: size)), with: .color(sea.sky.color))
        fit(&context)
        let moon = CGPoint(x: SeaFrame.middle + 23 * sea.scale, y: sea.top + 320 * sea.scale)
        let rings: [(radius: Double, strength: Double)] = [
            (78, 0.75), (122, 0.55), (172, 0.42), (228, 0.3), (290, 0.22), (358, 0.15)
        ]
        for ring in rings {
            let radius = ring.radius * sea.scale
            let circle = Path(ellipseIn: CGRect(
                x: moon.x - radius, y: moon.y - radius, width: radius * 2, height: radius * 2
            ))
            context.stroke(
                circle, with: .color(sea.ring.color.opacity(ring.strength * sea.ringStrength)), lineWidth: 1.3
            )
        }
        for layer in SeaFrame.layersBehind { draw(layer, of: sea, in: &context) }
    }

    func drawInFront(_ sea: SeaFrame, in context: inout GraphicsContext) {
        guard size.width > 0, size.height > 0 else { return }
        fit(&context)
        for layer in SeaFrame.layersInFront { draw(layer, of: sea, in: &context) }
        if sea.pose == .diving { drawBubbles(of: sea, in: &context) }
    }

    private func fit(_ context: inout GraphicsContext) {
        context.translateBy(x: center - SeaFrame.middle * unit, y: 0)
        context.scaleBy(x: unit, y: unit)
    }

    /// A sheet of paper: its shadow on the one behind, its colour, its cut edge catching the light.
    private func draw(_ layer: Int, of sea: SeaFrame, in context: inout GraphicsContext) {
        var edge = Path()
        edge.addLines(stride(from: left - 40, through: right + 46, by: 6).map { x in
            CGPoint(x: sea.lean(layer, at: x), y: sea.crest(layer, at: x))
        })
        let shade = isDark ? Color.black : ink.color
        for (width, strength) in [(20.0, 0.035), (13, 0.05), (7, 0.07)] {
            context.stroke(
                edge, with: .color(shade.opacity(isDark ? strength : strength * 0.6)),
                style: StrokeStyle(lineWidth: width, lineJoin: .round)
            )
        }
        var sheet = edge
        sheet.addLine(to: CGPoint(x: right + 60, y: bottom + 26))
        sheet.addLine(to: CGPoint(x: left - 60, y: bottom + 26))
        sheet.closeSubpath()
        context.fill(sheet, with: .color(sea.color(ofLayer: layer).color))
        context.stroke(edge, with: .color(.white.opacity(isDark ? 0.24 : 0.7)), lineWidth: 1.4)
    }

    private func drawBubbles(of sea: SeaFrame, in context: inout GraphicsContext) {
        let width = right - left
        for index in 0..<34 {
            let number = Double(index)
            let x = left + (number * 97.3).truncatingRemainder(dividingBy: width) + 9 * sin(sea.elapsed * 5 + number)
            let radius = Double(2 + index * 7 % 9)
            let y = bottom + 116 + Double(index * 53 % 420) - sea.elapsed * Double(1250 + index * 37 % 500)
            guard y >= sea.crest(SeaFrame.layerCount - 1, at: x) + 14 else { continue }
            let bubble = Path(ellipseIn: CGRect(x: x - radius, y: y - radius, width: radius * 2, height: radius * 2))
            context.fill(bubble, with: .color(.white.opacity(isDark ? 0.1 : 0.6)))
            context.stroke(
                bubble, with: .color(isDark ? .white.opacity(0.5) : ink.color.opacity(0.35)), lineWidth: 1.3
            )
        }
    }
}

#Preview("Sea") {
    OnboardingScene(pose: .open)
}
