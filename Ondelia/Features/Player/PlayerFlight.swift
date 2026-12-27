import SwiftUI
import UIKit

/// The player between the whole screen and the mini player: cut down to the bar's size, with
/// copies of the cover and of the audiobook's name flying over it.
///
/// Not iOS's zoom: out of the tab bar's accessory, that one lifts the glass bar and dissolves
/// what is in it, whichever view it is given to start from.
@MainActor
final class PlayerFlight {
    enum End { case miniPlayer, player }

    private struct Ends<Value> {
        let miniPlayer: Value
        let player: Value

        subscript(end: End) -> Value { end == .player ? player : miniPlayer }
    }

    private struct Route {
        let bar: CGRect
        let cover: Ends<CGRect>
        let coverCornerRadius: Ends<CGFloat>
        let title: Ends<CGRect>
    }

    /// How far down the cover goes, so that a finger which pulls the player keeps hold of it.
    let travel: CGFloat

    private let player: UIView
    /// None when there is no mini player to fly to: the player then slides down and off.
    private let route: Route?
    /// What shows of the player.
    private let window = UIView()
    private let cover = UIImageView()
    private let shadow = UIImageView()
    private let playerTitle = UIImageView()
    private let miniTitle = UIImageView()

    var flies: Bool { route != nil }

    init(of player: UIView, in container: UIView, with morph: PlayerMorph) {
        self.player = player
        route = Self.route(of: player, in: container, with: morph)
        let distance = route.map { $0.cover.miniPlayer.midY - $0.cover.player.midY } ?? container.bounds.height
        travel = max(distance, 1)
        guard let route else { return }

        window.backgroundColor = .black
        window.layer.cornerCurve = .continuous
        // Not `player.mask`, which adds the view to SwiftUI's: its layer alone does.
        player.layer.mask = window.layer
        // It fades as one: its black would show through its page.
        player.layer.allowsGroupOpacity = true
        draw(route, with: morph, traits: container.traitCollection)
        for copy in [shadow, cover, playerTitle, miniTitle] { container.addSubview(copy) }
    }

    /// The way from one end to the other, not started yet. Paused, it goes where it is put.
    func animator(to end: End, duration: TimeInterval) -> UIViewPropertyAnimator {
        place(at: end == .player ? .miniPlayer : .player)
        fadePlayer(at: end == .player ? .miniPlayer : .player)
        fadeTitles(at: end == .player ? .miniPlayer : .player)

        let animator = UIViewPropertyAnimator(duration: duration, dampingRatio: 0.88)
        animator.addAnimations { [self] in
            place(at: end)
            guard flies else { return }
            // The bar's glass shows through only once the player is nearly its size.
            UIView.animateKeyframes(withDuration: duration, delay: 0) { [self] in
                UIView.addKeyframe(withRelativeStartTime: end == .player ? 0 : 0.6, relativeDuration: 0.4) { [self] in
                    fadePlayer(at: end)
                }
                UIView.addKeyframe(withRelativeStartTime: 0.3, relativeDuration: 0.4) { [self] in fadeTitles(at: end) }
            }
        }
        return animator
    }

    /// Takes the copies away and leaves the player whole.
    func end() {
        for copy in [shadow, cover, playerTitle, miniTitle] { copy.removeFromSuperview() }
        player.layer.mask = nil
        player.alpha = 1
        player.transform = .identity
    }

    // MARK: Places

    private func place(at end: End) {
        guard let route else {
            player.transform = end == .player ? .identity : CGAffineTransform(translationX: 0, y: travel)
            return
        }
        window.frame = end == .player ? player.bounds : route.bar
        window.layer.cornerRadius = end == .player ? 40 : route.bar.height / 2

        let scale = route.cover[end].width / route.cover.player.width
        for copy in [cover, shadow] { Self.put(copy, over: route.cover[end], scale: scale) }
        // The corners are scaled with the rest.
        cover.layer.cornerRadius = route.coverCornerRadius[end] / scale

        let height = route.title[end].height
        Self.put(playerTitle, over: route.title[end], scale: height / route.title.player.height)
        Self.put(miniTitle, over: route.title[end], scale: height / route.title.miniPlayer.height)
    }

    private static func put(_ view: UIView, over frame: CGRect, scale: CGFloat) {
        view.center = CGPoint(x: frame.midX, y: frame.midY)
        view.transform = CGAffineTransform(scaleX: scale, y: scale)
    }

    private func fadePlayer(at end: End) {
        guard flies else { return }
        player.alpha = end == .player ? 1 : 0
        shadow.alpha = end == .player ? 0.5 : 0
    }

    private func fadeTitles(at end: End) {
        playerTitle.alpha = end == .player ? 1 : 0
        miniTitle.alpha = end == .player ? 0 : 1
    }

    private static func route(of player: UIView, in container: UIView, with morph: PlayerMorph) -> Route? {
        guard let side = morph.barInSight,
              let bar = morph.frame(of: .bar, on: side, in: container),
              let miniCover = morph.frame(of: .cover, on: side, in: container),
              let miniTitle = morph.frame(of: .title, on: side, in: container),
              let cover = morph.frame(of: .cover, on: .player, in: container),
              let title = morph.frame(of: .title, on: .player, in: container) else { return nil }
        return Route(
            bar: bar,
            cover: Ends(miniPlayer: miniCover, player: cover),
            coverCornerRadius: Ends(
                // Small while reading along.
                miniPlayer: side.coverCornerRadius, player: min(PlayerMorph.Side.player.coverCornerRadius, cover.width / 4)
            ),
            title: Ends(miniPlayer: miniTitle, player: title)
        )
    }

    // MARK: Copies

    private func draw(_ route: Route, with morph: PlayerMorph, traits: UITraitCollection) {
        let book = morph.book
        let scheme: ColorScheme = traits.userInterfaceStyle == .dark ? .dark : .light
        let side = route.cover.player.width
        // Read now: drawn before it is there, the cover would fly as a grey square.
        _ = CoverImageCache.image(for: book)
        cover.image = Self.image(of: CoverArtView(audiobook: book, size: side, cornerRadius: 0), traits: traits)
        cover.bounds.size = route.cover.player.size
        cover.clipsToBounds = true
        cover.layer.cornerCurve = .continuous

        // As `CoverArtView` draws it.
        let (radius, y) = (side * 0.12, side * 0.06)
        shadow.image = CoverShadowCache.image(
            side: side, cornerRadius: PlayerMorph.Side.player.coverCornerRadius, radius: radius, y: y
        )
        let margin = CoverShadowCache.margin(radius: radius, y: y)
        shadow.bounds.size = CGSize(width: side + 2 * margin, height: side + 2 * margin)

        playerTitle.image = Self.image(
            of: PlayerTitle(title: book?.title).dynamicTypeSize(...DynamicTypeSize.xxxLarge)
                .environment(\.colorScheme, scheme),
            width: route.title.player.width, traits: traits
        )
        miniTitle.image = Self.image(
            of: PlayerTitle(title: book?.title, isInMiniPlayer: true).dynamicTypeSize(...DynamicTypeSize.xxLarge)
                .environment(\.colorScheme, scheme),
            width: route.title.miniPlayer.width, traits: traits
        )
        for title in [playerTitle, miniTitle] { title.bounds.size = title.image?.size ?? .zero }
    }

    private static func image(of view: some View, width: CGFloat? = nil, traits: UITraitCollection) -> UIImage? {
        let renderer = ImageRenderer(
            content: view
                .environment(\.displayScale, traits.displayScale)
                .environment(\.dynamicTypeSize, DynamicTypeSize(traits.preferredContentSizeCategory) ?? .large)
        )
        renderer.scale = traits.displayScale
        // A hair more than it took, or rounding cuts a name that fitted.
        if let width { renderer.proposedSize = ProposedViewSize(width: width + 1, height: nil) }
        return renderer.uiImage
    }
}
