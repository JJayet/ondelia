import SwiftUI
import UIKit

/// One copy on its way. Core Animation moves it from its first frame to its last: it goes on while the main
/// thread is busy building the page it lands on.
@MainActor
final class CoverFlight {
    private static let key = "flight"

    let copy = UIView()
    let end: CoverMark
    let leaving: CoverMark?
    let path: CoverFlights.Path
    private(set) weak var host: UIView?
    private let image = UIImageView()
    private let side: CGFloat
    private let start: CGRect
    private let startCornerRadius: CGFloat
    private var last: CGRect
    private let asked = CACurrentMediaTime()

    init?(
        to mark: CoverMark, at end: CGRect, from start: CGRect, cornerRadius: CGFloat, leaving: CoverMark?,
        in host: UIView, along path: CoverFlights.Path
    ) {
        (self.end, self.leaving, self.path, self.host) = (mark, leaving, path, host)
        (self.start, startCornerRadius, last) = (start, cornerRadius, end)
        side = max(start.width, end.width)
        copy.isUserInteractionEnabled = false
        copy.bounds.size = CGSize(width: side, height: side)
        guard draw(mark, for: host.traitCollection) else { return nil }
        copy.addSubview(image)
        guard mark.place?.cover != CoverSpot.orb else { return }
        image.clipsToBounds = true
        image.layer.cornerCurve = .continuous
        copy.layer.shadowPath = UIBezierPath(roundedRect: copy.bounds, cornerRadius: mark.cornerRadius * side / end.width).cgPath
        copy.layer.shadowOpacity = 0.3
        copy.layer.shadowRadius = side * 0.08
        copy.layer.shadowOffset = CGSize(width: 0, height: side * 0.05)
    }

    /// The decoded cover itself when there is one. Drawing the view takes the screen several frames.
    private func draw(_ mark: CoverMark, for traits: UITraitCollection) -> Bool {
        if let cover = mark.image?(side * traits.displayScale) {
            image.image = cover.image
            image.contentMode = .scaleAspectFill
            image.frame = copy.bounds
            if cover.isLit {
                // As `CoverArtView` has it.
                let light = CAGradientLayer()
                light.frame = copy.bounds
                light.colors = [UIColor(white: 1, alpha: 0.18).cgColor, UIColor(white: 1, alpha: 0).cgColor]
                (light.startPoint, light.endPoint) = (.zero, CGPoint(x: 1, y: 1))
                image.layer.addSublayer(light)
            }
            return true
        }
        guard let picture = mark.picture else { return false }
        let renderer = ImageRenderer(
            content: picture(side)
                .environment(\.displayScale, traits.displayScale)
                .environment(\.colorScheme, traits.userInterfaceStyle == .dark ? .dark : .light)
        )
        renderer.scale = traits.displayScale
        guard let drawn = renderer.uiImage else { return false }
        image.image = drawn
        // An orb's light goes past it.
        image.bounds.size = drawn.size
        image.center = CGPoint(x: side / 2, y: side / 2)
        return true
    }

    // MARK: - Where it is

    /// As it is on the screen now.
    func frame(in view: UIView) -> CGRect? {
        guard copy.window != nil, let host else { return nil }
        let layer = copy.layer.presentation() ?? copy.layer
        let transform = layer.affineTransform()
        let side = side * hypot(transform.a, transform.b)
        let frame = CGRect(x: layer.position.x - side / 2, y: layer.position.y - side / 2, width: side, height: side)
        return host.convert(frame, to: view)
    }

    /// When its first frame was drawn: Core Animation writes that down. Nil before.
    private var began: CFTimeInterval? {
        copy.layer.animation(forKey: Self.key).flatMap { $0.beginTime > 0 ? $0.beginTime : nil }
    }

    private var duration: TimeInterval { path.delay + path.duration }

    var isOver: Bool {
        let now = copy.layer.convertTime(CACurrentMediaTime(), from: nil)
        // Never drawn, it would wait for ever.
        return began.map { now - $0 >= duration } ?? (now - asked > duration + 1)
    }

    // MARK: - On its way

    /// The page it lands on may still be moving, or be scrolled.
    func follow() {
        guard let host, let now = end.frame(in: host),
              max(abs(now.midX - last.midX), abs(now.midY - last.midY), abs(now.width - last.width)) > 0.5 else { return }
        last = now
        move()
    }

    /// The whole way at once, on the same clock when it has set off already.
    func move() {
        let began = began ?? 0
        let count = Int((duration * 60).rounded(.up))
        let poses = (0...count).map { pose(at: max(duration * Double($0) / Double(count) - path.delay, 0)) }
        func animation(_ keyPath: String, _ values: [Any]) -> CAKeyframeAnimation {
            let animation = CAKeyframeAnimation(keyPath: keyPath)
            animation.values = values
            animation.duration = duration
            return animation
        }
        func add(_ animation: CAAnimation, to layer: CALayer) {
            animation.duration = duration
            animation.beginTime = began
            animation.fillMode = .both
            // Until the main thread takes it away.
            animation.isRemovedOnCompletion = false
            animation.preferredFrameRateRange = .full
            layer.add(animation, forKey: Self.key)
        }
        let group = CAAnimationGroup()
        group.animations = [
            animation("position", poses.map { NSValue(cgPoint: $0.center) }),
            animation("transform", poses.map { NSValue(caTransform3D: CATransform3DMakeAffineTransform($0.transform)) }),
            animation("opacity", poses.map(\.opacity))
        ]
        add(group, to: copy.layer)
        if image.clipsToBounds { add(animation("cornerRadius", poses.map(\.cornerRadius)), to: image.layer) }
    }

    private struct Pose {
        let center: CGPoint
        let transform: CGAffineTransform
        let opacity: Double
        let cornerRadius: CGFloat
    }

    private func pose(at time: TimeInterval) -> Pose {
        let progress = time == 0 ? 0 : path.spring.value(target: 1.0, time: time)
        let middle = sin(.pi * min(max(progress, 0), 1))
        func mix(_ from: CGFloat, _ to: CGFloat) -> CGFloat { from + (to - from) * progress }

        let scale = mix(start.width, last.width) / side * (1 + path.swell * middle)
        return Pose(
            center: CGPoint(
                x: mix(start.midX, last.midX) + path.arc.width * middle, y: mix(start.midY, last.midY) + path.arc.height * middle
            ),
            transform: CGAffineTransform(rotationAngle: path.lean * .pi / 180 * middle).scaledBy(x: scale, y: scale),
            opacity: path.opacity.0 + (path.opacity.1 - path.opacity.0) * min(max(progress, 0), 1),
            // The corners are scaled with the rest.
            cornerRadius: max(mix(startCornerRadius, end.cornerRadius) / scale, 0)
        )
    }
}
