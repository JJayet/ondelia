import SwiftUI
import UIKit

/// The page comes in over the one it was opened from, or goes, while its covers fly between the two.
@MainActor
final class PageTransition: NSObject, UIViewControllerAnimatedTransitioning {
    private let trip: Flights.Trip
    private let opens: Bool
    private let stack: UINavigationController
    private let covers = CoverFlights.shared

    init(_ trip: Flights.Trip, opens: Bool, in stack: UINavigationController) {
        (self.trip, self.opens, self.stack) = (trip, opens, stack)
    }

    private var isLibrarian: Bool { if case .librarian = trip.page { true } else { false } }

    /// The covers fly on after it: the page is there to be used.
    func transitionDuration(using context: (any UIViewControllerContextTransitioning)?) -> TimeInterval {
        isLibrarian ? (opens ? 0.62 : 0.43) : (opens ? 0.23 : 0.17)
    }

    func animateTransition(using context: any UIViewControllerContextTransitioning) {
        guard let from = context.view(forKey: .from), let to = context.view(forKey: .to),
              let controller = context.viewController(forKey: .to) else {
            context.completeTransition(true)
            return
        }
        to.frame = context.finalFrame(for: controller)
        // Fades as one, or what is under a cover would show through it.
        (opens ? to : from).layer.allowsGroupOpacity = true
        if opens { context.containerView.addSubview(to) } else { context.containerView.insertSubview(to, at: 0) }
        to.layoutIfNeeded()
        let end = {
            context.completeTransition(!context.transitionWasCancelled)
            Flights.shared.releaseTitles()
        }
        switch (isLibrarian, opens) {
        case (false, true): open(to, from: from, then: end)
        case (false, false): close(from, to: to, then: end)
        case (true, true): openCircle(on: to, then: end)
        case (true, false): closeCircle(on: from, then: end)
        }
    }

    // MARK: - Covers

    /// The covers of the page and those they stand for on the other screen, back to front.
    private func pairs(page: UIView, shelf: UIView) -> [(shelf: CoverMark, page: CoverMark)] {
        switch trip.page {
        case .book(let id):
            let cover = id.uuidString
            guard let end = covers.marks(in: page, where: { $0 == CoverSpot(spot: .page, cover: cover) }).first else { return [] }
            let known = trip.origins.first?.mark.flatMap { $0.frame(in: shelf) == nil ? nil : $0 }
            let start = known ?? covers.touched(of: covers.marks(in: shelf) { $0.cover == cover && $0.spot != .page })
            return start.map { [($0, end)] } ?? []
        case .collection(let id):
            let rows = covers.marks(in: page) { $0.spot == .row(id) }
            // Each lies on the one to its left, and flies over it.
            let tiles = covers.marks(in: shelf) { $0.spot == .tile(id) }
                .sorted { ($0.frame(in: shelf)?.minX ?? 0) < ($1.frame(in: shelf)?.minX ?? 0) }
            return tiles.compactMap { tile in rows.first { $0.place?.cover == tile.place?.cover }.map { (tile, $0) } }
        case .recap(let id):
            let cover = id.uuidString
            guard let end = covers.marks(in: page, where: { $0 == CoverSpot(spot: .recap, cover: cover) }).first,
                  let start = covers.marks(in: shelf, where: { $0 == CoverSpot(spot: .page, cover: cover) }).first else { return [] }
            return [(start, end)]
        case .librarian:
            return []
        }
    }

    private func isInSight(_ frame: CGRect) -> Bool {
        frame.maxY > stack.view.safeAreaInsets.top && frame.minY < stack.view.bounds.height - 30
    }

    private func open(_ page: UIView, from shelf: UIView, then end: @escaping () -> Void) {
        let host: UIView = stack.view
        let isCollection = if case .collection = trip.page { true } else { false }
        for (index, pair) in pairs(page: page, shelf: shelf).enumerated() {
            guard let start = pair.shelf.frame(in: host), let landing = pair.page.frame(in: host), isInSight(start) else { continue }
            trip.origins.append(.init(mark: pair.shelf, frame: start, cornerRadius: pair.shelf.cornerRadius))
            var path = CoverFlights.Path(duration: isCollection ? 0.68 : 0.62, delay: Double(index) * 0.042)
            if !isInSight(landing) { path.opacity = (1, 0) }
            covers.fly(
                to: pair.page, from: start, cornerRadius: pair.shelf.cornerRadius, leaving: pair.shelf,
                in: host, under: stack.navigationBar, along: path
            )
        }
        page.alpha = 0
        UIView.animate(withDuration: transitionDuration(using: nil), delay: 0, options: .curveEaseOut) { page.alpha = 1 } completion: { _ in end() }
    }

    private func close(_ page: UIView, to shelf: UIView, then end: @escaping () -> Void) {
        let host: UIView = stack.view
        let pairs = pairs(page: page, shelf: shelf)
        var flying = 0
        for (index, pair) in pairs.enumerated() {
            guard let start = covers.frame(of: pair.page, in: host), let landing = pair.shelf.frame(in: host),
                  isInSight(landing) else { continue }
            // One after another, and all there at once: a copy left alone would lie over the cover before it.
            var path = CoverFlights.Path(
                spring: Spring(response: 0.36, dampingRatio: 0.94), duration: 0.46 + Double(index) * 0.022,
                delay: Double(pairs.count - 1 - index) * 0.022
            )
            if !isInSight(start) { path.opacity = (0, 1) }
            let cornerRadius = pair.page.cornerRadius * start.width / max(pair.page.view?.bounds.width ?? 0, 1)
            covers.fly(
                to: pair.shelf, from: start, cornerRadius: cornerRadius, leaving: pair.page,
                in: host, under: stack.navigationBar, along: path
            )
            flying += 1
        }
        UIView.animate(withDuration: transitionDuration(using: nil), delay: 0, options: .curveEaseIn) {
            page.alpha = 0
            page.transform = CGAffineTransform(translationX: 0, y: flying > 0 ? 26 : 50)
        } completion: { _ in
            page.alpha = 1
            page.transform = .identity
            end()
        }
    }

    // MARK: - The Librarian

    private func openCircle(on page: UIView, then end: @escaping () -> Void) {
        let host: UIView = stack.view
        let button = covers.marks(in: host) { $0.spot == .orbButton }.first
        guard let button, let start = button.frame(in: host) else {
            page.alpha = 0
            UIView.animate(withDuration: 0.23) { page.alpha = 1 } completion: { _ in end() }
            return
        }
        trip.origins = [.init(mark: button, frame: start, cornerRadius: 0)]
        if let orb = orb(on: page) {
            covers.fly(
                to: orb, from: start, cornerRadius: 0, leaving: button, in: host,
                along: .init(spring: Spring(response: 0.54, dampingRatio: 0.7), duration: 0.82)
            )
        }
        clip(page, around: start, from: start.width * 0.4, to: Self.reach(of: start, in: host), duration: 0.62, curve: (0.5, 0, 0.25, 1), then: end)
    }

    private func closeCircle(on page: UIView, then end: @escaping () -> Void) {
        let host: UIView = stack.view
        guard let origin = trip.origins.first else {
            UIView.animate(withDuration: 0.17) { page.alpha = 0 } completion: { _ in
                page.alpha = 1
                end()
            }
            return
        }
        // The button is back in its bar by the time the orb gets there.
        if let button = covers.marks(in: host, where: { $0.spot == .orbButton }).first,
           let orb = orb(on: page), let start = covers.frame(of: orb, in: host) {
            covers.fly(
                to: button, from: start, cornerRadius: 0, leaving: orb, in: host,
                along: .init(spring: Spring(response: 0.36, dampingRatio: 0.94), duration: 0.47)
            )
        }
        clip(
            page, around: origin.frame, from: Self.reach(of: origin.frame, in: host), to: 1, duration: 0.43, curve: (0.3, 0.6, 0.3, 1), then: end
        )
    }

    /// The one that asks, or the bar's once that is scrolled away.
    private func orb(on page: UIView) -> CoverMark? {
        let host: UIView = stack.view
        let asking = covers.marks(in: page) { $0.spot == .orb }.first { $0.frame(in: host).map(isInSight) == true }
        return asking ?? covers.marks(in: host) { $0.spot == .headingOrb }.first
    }

    /// The farthest corner from it.
    private static func reach(of frame: CGRect, in host: UIView) -> CGFloat {
        hypot(max(frame.midX, host.bounds.width - frame.midX), max(frame.midY, host.bounds.height - frame.midY)) + 20
    }

    private func clip(
        _ page: UIView, around frame: CGRect, from start: CGFloat, to end: CGFloat, duration: TimeInterval,
        curve: (Float, Float, Float, Float), then action: @escaping () -> Void
    ) {
        let center = page.convert(CGPoint(x: frame.midX, y: frame.midY), from: stack.view)
        func circle(_ radius: CGFloat) -> CGPath {
            CGPath(ellipseIn: CGRect(x: center.x - radius, y: center.y - radius, width: radius * 2, height: radius * 2), transform: nil)
        }
        // Its layer alone, as for the player: the view would join SwiftUI's.
        let mask = CAShapeLayer()
        mask.path = circle(end)
        page.layer.mask = mask
        CATransaction.begin()
        CATransaction.setCompletionBlock {
            MainActor.assumeIsolated {
                page.layer.mask = nil
                action()
            }
        }
        let animation = CABasicAnimation(keyPath: "path")
        animation.fromValue = circle(start)
        animation.toValue = circle(end)
        animation.duration = duration
        animation.timingFunction = CAMediaTimingFunction(controlPoints: curve.0, curve.1, curve.2, curve.3)
        mask.add(animation, forKey: "path")
        CATransaction.commit()
    }
}
