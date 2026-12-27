import SwiftUI

extension View {
    /// Comes up into place as it first appears, `order` steps after the first part of its page. With
    /// `isEntering` off, the page is there already and so is this.
    func rises(
        _ order: Int = 0, by distance: CGFloat = 56, every step: Double = 0.034, after delay: Double = 0,
        when isEntering: Bool = true
    ) -> some View {
        modifier(Rise(delay: delay + Double(max(order, 0)) * step, distance: distance, isEntering: isEntering))
    }

    /// Comes in from a side as it first appears: -1 for the left, 1 for the right. Without one it is there at once.
    func slidesIn(from side: CGFloat?) -> some View {
        modifier(Rise(
            delay: 0, distance: Rise.slide * (side ?? 0), duration: Rise.slideDuration, isSideways: true,
            isEntering: side != nil
        ))
    }

    /// Comes up a little way, quickly: what a page has just got, `order` steps after the first part of it.
    func arrives(_ order: Int = 0, when isNew: Bool) -> some View {
        modifier(Rise(delay: Double(order) * 0.045, distance: 14, duration: 0.22, isEntering: isNew))
    }

    /// Its part in `AppOpening`.
    func opens(_ order: @autoclosure @escaping @MainActor () -> Int) -> some View { modifier(Opening(order: order)) }
}

/// The parts of a page that flew in: they come up one after another. Any other time they are there at once.
struct RisingParts<Content: View>: View {
    var after = 0
    @ViewBuilder let content: Content

    var body: some View {
        Group(subviews: content) { parts in
            ForEach(Array(parts.enumerated()), id: \.element.id) { index, part in
                part.rises(after + index, by: 70, after: 0.07, when: PageFlights.shared.isArriving)
            }
        }
    }
}

/// The Library coming up into place as the app opens, once. All of it within 0.2 s: it is not to be waited for.
@MainActor
enum AppOpening {
    static let duration = 0.14
    private static let spread = 0.06
    static let lastCell = 19
    /// The first time it is asked, with the first audiobooks drawn.
    private static let begin = Date.now
    private static let building = Task { await PageFlights.waitForQuiet() }
    private static var cells = 0

    static var isUnderway: Bool { Date.now.timeIntervalSince(begin) < 1 }

    /// Once the Library is built.
    static func built() async { if isUnderway { await building.value } }

    /// The place of one more cover of the shelf, after what is over it.
    static func nextCell() -> Int {
        guard isUnderway else { return 0 }
        cells += 1
        return min(cells + 5, lastCell)
    }

    static func delay(of order: Int) -> Double { spread * Double(order) / Double(lastCell) }
}

private struct Opening: ViewModifier {
    let order: @MainActor () -> Int
    @State private var isEntering = AppOpening.isUnderway
    @State private var turn = Turn()

    /// Asked for once: a cell counts itself.
    @MainActor
    private final class Turn {
        private var order: Int?

        func order(_ next: () -> Int) -> Int {
            let order = order ?? next()
            self.order = order
            return order
        }
    }

    func body(content: Content) -> some View {
        content.modifier(Rise(
            delay: isEntering ? AppOpening.delay(of: turn.order(order)) : 0, distance: 24, duration: AppOpening.duration,
            isEntering: isEntering
        ))
    }
}

private struct Rise: ViewModifier {
    static let slide: CGFloat = 64
    static let slideDuration = 0.3

    let delay: Double
    let distance: CGFloat
    /// Nil for the spring of a page's parts.
    let duration: Double?
    let isSideways: Bool
    @State private var isEntering: Bool

    init(delay: Double, distance: CGFloat, duration: Double? = nil, isSideways: Bool = false, isEntering: Bool) {
        (self.delay, self.distance, self.duration, self.isSideways) = (delay, distance, duration, isSideways)
        _isEntering = State(initialValue: isEntering)
    }

    func body(content: Content) -> some View {
        if isEntering {
            // As one: covers that overlap would show through each other.
            content.geometryGroup()
                .background {
                    Riser(delay: delay, distance: distance, duration: duration, isSideways: isSideways)
                        .accessibilityHidden(true)
                }
                .compositingGroup()
        } else {
            content
        }
    }
}

/// Brings up what it is behind, as that is first drawn. Core Animation does it: SwiftUI's own springs stop each
/// time the main thread has more of the screen to build.
private struct Riser: UIViewRepresentable {
    let delay: Double
    let distance: CGFloat
    let duration: Double?
    let isSideways: Bool

    func makeUIView(context: Context) -> RiserView { RiserView(self) }
    func updateUIView(_ view: RiserView, context: Context) {}
}

private final class RiserView: UIView {
    private static let hold = "hold"
    private let riser: Riser
    private var isDone = false

    init(_ riser: Riser) {
        self.riser = riser
        super.init(frame: .zero)
        isUserInteractionEnabled = false
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("Not used from a storyboard") }

    override func layoutSubviews() {
        super.layoutSubviews()
        guard !isDone, window != nil, !bounds.isEmpty else { return }
        isDone = true
        // The layer SwiftUI has for the part alone. Without one, the part is there at once.
        guard let part = superview?.superview,
              abs(part.bounds.width - bounds.width) < 1, abs(part.bounds.height - bounds.height) < 1 else { return }
        guard PageFlights.shared.isArriving || AppOpening.isUnderway else { return rise(part.layer) }
        // Out of sight until the page is built, so that all its parts leave together.
        let hold = CABasicAnimation(keyPath: "opacity")
        (hold.fromValue, hold.toValue, hold.duration) = (0, 0, 2)
        part.layer.add(hold, forKey: Self.hold)
        Task {
            await PageFlights.shared.built()
            await AppOpening.built()
            rise(part.layer)
            part.layer.removeAnimation(forKey: Self.hold)
        }
    }

    private func rise(_ layer: CALayer) {
        layer.enter(from: riser.distance, after: riser.delay, in: riser.duration, isSideways: riser.isSideways)
    }
}

/// Slides the row of a list it is in, once for each tab picked. A list keeps the rows it has shown: they are not
/// new when their tab is back, which is what `Rise` goes by.
struct RowSlider: UIViewRepresentable {
    let side: CGFloat?
    let pickedAt: Date

    func makeUIView(context: Context) -> SliderView { SliderView() }

    func updateUIView(_ view: SliderView, context: Context) {
        (view.side, view.pickedAt) = (side, pickedAt)
        view.slide()
    }

    final class SliderView: UIView {
        var side: CGFloat?
        var pickedAt = Date.distantPast
        private var slidAt = Date.distantPast

        override func didMoveToWindow() {
            super.didMoveToWindow()
            slide()
        }

        func slide() {
            guard let side, pickedAt != slidAt, window != nil, let cell else { return }
            slidAt = pickedAt
            cell.contentView.layer.enter(from: Rise.slide * side, in: Rise.slideDuration, isSideways: true)
        }

        private var cell: UICollectionViewCell? {
            sequence(first: self, next: \.superview).lazy.compactMap { $0 as? UICollectionViewCell }.first
        }
    }
}

extension CAAnimation {
    /// Up into place from `distance` under it, on the spring of a page's parts without a `duration`.
    static func rise(by distance: CGFloat, in duration: Double? = nil, isSideways: Bool = false) -> CAAnimation {
        let rise: CABasicAnimation
        if let duration {
            rise = CABasicAnimation()
            rise.duration = duration
            // Sideways a little softer, for the eye to follow.
            rise.timingFunction = isSideways
                ? CAMediaTimingFunction(controlPoints: 0.25, 0.6, 0.25, 1)
                : CAMediaTimingFunction(controlPoints: 0.2, 0.8, 0.2, 1)
        } else {
            let spring = CASpringAnimation(perceptualDuration: 0.62, bounce: 0.1)
            spring.duration = spring.settlingDuration
            rise = spring
        }
        rise.keyPath = isSideways ? "transform.translation.x" : "transform.translation.y"
        rise.fromValue = distance
        rise.toValue = 0
        return rise
    }
}

extension CALayer {
    @MainActor
    func enter(from distance: CGFloat, after delay: Double = 0, in duration: Double?, isSideways: Bool = false) {
        let fade = CABasicAnimation(keyPath: "opacity")
        fade.fromValue = 0
        fade.toValue = 1
        // Sideways it is over early: most of the way would go unseen.
        fade.duration = isSideways ? 0.1 : duration ?? 0.24
        fade.timingFunction = CAMediaTimingFunction(name: .easeOut)
        add(fade, after: delay, forKey: "fade")
        guard !UIAccessibility.isReduceMotionEnabled, distance != 0 else { return }
        add(CAAnimation.rise(by: distance, in: duration, isSideways: isSideways), after: delay, forKey: "rise")
    }

    /// Its clock starts as the screen is next drawn, however long that takes: none of it is missed.
    @MainActor
    func add(_ animation: CAAnimation, after delay: Double, forKey key: String) {
        FrameRate.shared.raise(for: delay + animation.duration)
        animation.beginTime = delay
        animation.fillMode = .backwards
        animation.preferredFrameRateRange = .full
        let group = CAAnimationGroup()
        group.animations = [animation]
        group.duration = delay + animation.duration
        group.preferredFrameRateRange = .full
        add(group, forKey: key)
    }
}
