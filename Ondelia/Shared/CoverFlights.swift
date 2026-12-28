import LibraryModels
import SwiftUI
import UIKit

/// Where a cover is drawn, so that it can fly from there or land there.
struct CoverSpot: Hashable {
    enum Spot: Hashable {
        /// A list or a grid.
        case shelf
        /// The Library's audiobook in progress, and the row of what follows it.
        case hero, upNext
        /// The top of the audiobook's own page.
        case page
        /// The top of the page of its story so far.
        case recap
        /// A collection's: fanned over its name, and in the rows of its page.
        case tile(UUID), row(UUID)
        /// A wanted book in its list, and once it came.
        case wanted, arrival
        /// The Librarian's orb: the button, the one that asks, and the small one in the bar.
        case orbButton, orb, headingOrb
    }

    let spot: Spot
    let cover: String

    static let orb = "orb"
}

/// With `isLit`, it has the light top left edge of the Library's covers.
typealias DecodedCover = @MainActor (_ pixels: CGFloat) -> (image: UIImage, isLit: Bool)?

/// One cover on a screen. Hidden while its copy is on the way.
@MainActor
@Observable
final class CoverMark {
    fileprivate(set) var isHidden = false
    fileprivate(set) var landings = 0
    @ObservationIgnored fileprivate(set) weak var view: UIView?
    @ObservationIgnored fileprivate(set) var place: CoverSpot?
    @ObservationIgnored fileprivate(set) var cornerRadius: CGFloat = 0
    /// Draws it at a side, with no corners and no shadow: the copy adds them.
    @ObservationIgnored fileprivate(set) var picture: ((CGFloat) -> AnyView)?
    /// The cover that is drawn there, already decoded, at that many pixels or as near as there is.
    @ObservationIgnored fileprivate(set) var image: DecodedCover?

    func frame(in host: UIView) -> CGRect? {
        guard let view, view.window != nil, !view.bounds.isEmpty else { return nil }
        return view.convert(view.bounds, to: host)
    }
}

extension View {
    /// Marks where a cover is. With `pops`, what lands here springs back from that scale.
    func coverPlace(
        _ spot: CoverSpot.Spot, of source: CollectionCovers.Source, cornerRadius: CGFloat, pops: CGFloat? = nil
    ) -> some View {
        let image: DecodedCover = { pixels in
            switch source {
            case .book(let book): CoverImageCache.nearest(book.id, tier: CoverImageCache.tier(for: pixels)).map { ($0, true) }
            case .server(let item): AudiobookShelfImages.cached(item).map { ($0, false) }
            }
        }
        return coverPlace(CoverSpot(spot: spot, cover: source.id), cornerRadius: cornerRadius, pops: pops, image: image) { side in
            // Decoded at once: it would fly as a grey square.
            if case .book(let book) = source { _ = CoverImageCache.image(for: book) }
            return AnyView(CollectionCover(source: source, size: side, cornerRadius: 0, shadowOpacity: 0))
        }
    }

    func coverPlace(
        _ place: CoverSpot, cornerRadius: CGFloat, pops: CGFloat? = nil, image: DecodedCover? = nil,
        picture: @escaping (CGFloat) -> AnyView
    ) -> some View {
        modifier(CoverPlaceModifier(place: place, cornerRadius: cornerRadius, pops: pops, image: image, picture: picture))
    }
}

private struct CoverPlaceModifier: ViewModifier {
    let place: CoverSpot
    let cornerRadius: CGFloat
    let pops: CGFloat?
    let image: DecodedCover?
    let picture: (CGFloat) -> AnyView
    @State private var mark = CoverMark()

    func body(content: Content) -> some View {
        Group {
            if let pops { content.nudges(scale: pops, trigger: mark.landings) } else { content }
        }
        .opacity(mark.isHidden ? 0 : 1)
        .background { Marker(mark: mark, modifier: self).accessibilityHidden(true) }
    }

    /// An empty view the size of the cover, for UIKit to measure.
    private struct Marker: UIViewRepresentable {
        let mark: CoverMark
        let modifier: CoverPlaceModifier

        func makeUIView(context: Context) -> UIView {
            let view = MarkerView()
            view.isUserInteractionEnabled = false
            view.mark = mark
            mark.view = view
            mark.place = modifier.place
            CoverFlights.shared.add(mark)
            return view
        }

        func updateUIView(_ view: UIView, context: Context) {
            mark.place = modifier.place
            mark.cornerRadius = modifier.cornerRadius
            mark.picture = modifier.picture
            mark.image = modifier.image
        }
    }
}

private final class MarkerView: UIView {
    weak var mark: CoverMark?

    override func willMove(toWindow new: UIWindow?) {
        super.willMove(toWindow: new)
        if new == nil, window != nil, let mark { CoverFlights.shared.leave(mark, from: convert(bounds, to: nil)) }
    }
}

/// Moves copies of covers from one place to another, over the screens.
@MainActor
final class CoverFlights: NSObject {
    static let shared = CoverFlights()

    struct Path {
        var spring = Spring(response: 0.44, dampingRatio: 0.82)
        var duration = 0.62
        var delay = 0.0
        /// How far off the straight line it goes halfway, how much it leans and swells there.
        var arc = CGSize.zero
        var lean = 0.0
        var swell = 0.0
        /// From and to: a place out of sight has it fade on the way.
        var opacity = (1.0, 1.0)
    }

    private struct WeakMark { weak var mark: CoverMark? }
    private var marks: [WeakMark] = []
    private var flights: [CoverFlight] = []
    private var link: CADisplayLink?
    /// Where those that have just left the screen were, in the window.
    private var gone: [CoverSpot: (frame: CGRect, cornerRadius: CGFloat, at: Date)] = [:]
    /// Those about to come, for a cover that waits for them. Hidden from the start.
    private var awaited: Set<CoverSpot> = []
    /// The last touch in the window. An audiobook shown twice opens from the cover under the finger.
    var lastTouch = CGPoint.zero

    fileprivate func add(_ mark: CoverMark) {
        marks.removeAll { $0.mark?.view == nil }
        marks.append(WeakMark(mark: mark))
        if let place = mark.place, awaited.contains(place) { mark.isHidden = true }
    }

    fileprivate func leave(_ mark: CoverMark, from frame: CGRect) {
        gone = gone.filter { $0.value.at.timeIntervalSinceNow > -1 }
        if let place = mark.place { gone[place] = (frame, mark.cornerRadius, .now) }
    }

    private func mark(at place: CoverSpot) -> CoverMark? {
        marks.lazy.compactMap(\.mark).first { $0.place == place && $0.view?.window != nil && $0.view?.bounds.isEmpty == false }
    }

    /// Across one screen, as what is on it changes: the start may have just gone, and the end be about to come.
    /// With `drops`, what has no start on the screen falls into place.
    func fly(from start: CoverSpot, to end: CoverSpot, along path: Path, drops: Bool = false) {
        guard !UIAccessibility.isReduceMotionEnabled else { return }
        let known = mark(at: start).flatMap { mark in mark.view.map { ($0.convert($0.bounds, to: nil), mark.cornerRadius) } }
        awaited.insert(end)
        mark(at: end)?.isHidden = true
        Task {
            // Drawn with the change, in the next frame or the one after.
            var landing: CoverMark?
            for _ in 0..<6 where landing == nil {
                try? await Task.sleep(for: .milliseconds(12))
                landing = mark(at: end)
            }
            awaited.remove(end)
            // Shown twice, or not laid out in time: those nothing flies to would stay hidden.
            for mark in marks.compactMap(\.mark) where mark.place == end && mark !== landing && !isFlying(mark) {
                mark.isHidden = false
            }
            guard let landing, let view = landing.view else { return }
            var path = path
            var from = known ?? gone[start].map { ($0.frame, $0.cornerRadius) }
            if from == nil, drops {
                let frame = view.convert(view.bounds, to: nil)
                from = (frame.insetBy(dx: frame.width * 0.325, dy: frame.height * 0.325).offsetBy(dx: 0, dy: -54), 4)
                path = Path(spring: Spring(response: 0.54, dampingRatio: 0.7), duration: 0.7, delay: 0.05, lean: -16, opacity: (0, 1))
            }
            guard let from, let host = Self.host(of: view) else {
                landing.isHidden = false
                return
            }
            landing.isHidden = true
            fly(
                to: landing, from: host.view.convert(from.0, from: nil), cornerRadius: from.1,
                in: host.view, under: host.bar, along: path
            )
        }
    }

    private func isFlying(_ mark: CoverMark) -> Bool { flights.contains { $0.end === mark || $0.leaving === mark } }

    /// The stack a cover is in: over it, and under its bar.
    private static func host(of view: UIView) -> (view: UIView, bar: UIView?)? {
        let controllers = sequence(first: view as UIResponder, next: \.next).lazy.compactMap { $0 as? UIViewController }
        if let stack = controllers.compactMap(\.navigationController).first { return (stack.view, stack.navigationBar) }
        return view.window.map { ($0, nil) }
    }

    /// The covers in `root` whose place suits, in the order they came.
    func marks(in root: UIView, where suits: (CoverSpot) -> Bool) -> [CoverMark] {
        marks.compactMap(\.mark).filter { mark in
            guard let view = mark.view, let place = mark.place, view.window != nil, !view.bounds.isEmpty else { return false }
            return suits(place) && view.isDescendant(of: root)
        }
    }

    /// Of several, the one under the finger.
    func touched(of marks: [CoverMark]) -> CoverMark? {
        func distance(_ mark: CoverMark) -> CGFloat {
            guard let view = mark.view, let window = view.window else { return .infinity }
            let frame = view.convert(view.bounds, to: window)
            let (x, y) = (lastTouch.x - frame.midX, lastTouch.y - frame.midY)
            return x * x + y * y
        }
        return marks.min { distance($0) < distance($1) }
    }

    /// Where the cover is now, in flight or not.
    func frame(of mark: CoverMark, in host: UIView) -> CGRect? {
        if let flight = flights.first(where: { $0.end === mark }), let frame = flight.frame(in: host) { return frame }
        return mark.frame(in: host)
    }

    /// Flies `mark`'s cover to it from `start`, in the coordinates of `host`, over everything in it but `bar`.
    /// `leaving` is hidden meanwhile.
    func fly(
        to mark: CoverMark, from start: CGRect, cornerRadius: CGFloat, leaving: CoverMark? = nil,
        in host: UIView, under bar: UIView? = nil, along path: Path = Path()
    ) {
        guard let end = mark.frame(in: host), start.width > 0 else {
            mark.isHidden = false
            return
        }
        flights.filter { $0.end === mark || $0.end === leaving }.forEach(stop)
        let flight = CoverFlight(
            to: mark, at: end, from: start, cornerRadius: cornerRadius, leaving: leaving, in: host, along: path
        )
        guard let flight else {
            mark.isHidden = false
            return
        }
        if let bar, bar.superview === host { host.insertSubview(flight.copy, belowSubview: bar) } else { host.addSubview(flight.copy) }
        for mark in [mark, leaving] { mark?.isHidden = true }
        flights.append(flight)
        FrameRate.shared.raise(for: path.delay + path.duration + 0.2)
        flight.move()
        if link == nil {
            let link = CADisplayLink(target: self, selector: #selector(step))
            link.preferredFrameRateRange = .full
            link.add(to: .main, forMode: .common)
            self.link = link
        }
    }

    @objc private func step(_ link: CADisplayLink) {
        for flight in flights {
            guard flight.isOver || flight.host == nil else {
                flight.follow()
                continue
            }
            stop(flight)
            flight.end.landings += 1
        }
        if flights.isEmpty {
            link.invalidate()
            self.link = nil
        }
    }

    private func stop(_ flight: CoverFlight) {
        flights.removeAll { $0 === flight }
        flight.copy.removeFromSuperview()
        for mark in [flight.end, flight.leaving] { mark?.isHidden = false }
    }
}
