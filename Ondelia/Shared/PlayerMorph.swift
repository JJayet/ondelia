import LibraryModels
import SwiftUI
import UIKit

/// The two ends of the cover's flight as the player opens and closes: its place in the mini
/// player and its place in the player. `PlayerPresenter` asks for them each time.
@MainActor
final class PlayerMorph {
    /// The mini player exists twice: above the tab bar, and inside it once it is minimized.
    private weak var expandedCover: UIView?
    private weak var inlineCover: UIView?
    /// Where the player draws its cover.
    weak var playerCover: UIView?

    func setMiniCover(_ view: UIView, isInline: Bool) {
        if isInline { inlineCover = view } else { expandedCover = view }
    }

    /// The mini player's cover, out of the one of the two bars that is in sight. Sent to the
    /// other, the player shrank into the bottom corner of the screen.
    var miniCover: UIView? {
        [expandedCover, inlineCover].compactMap { $0 }.first(where: Self.isInSight) ?? expandedCover
    }

    /// The bars around it, not the cover itself: UIKit hides that one while it flies.
    private static func isInSight(_ cover: UIView) -> Bool {
        guard cover.window != nil, !cover.bounds.isEmpty else { return false }
        return sequence(first: cover, next: \.superview).dropFirst().allSatisfy { !$0.isHidden && $0.alpha > 0.01 }
    }

    /// The frame of the player's cover in the player's view; nil for a player that shows none.
    func playerCoverFrame(in player: UIViewController) -> CGRect? {
        // Asked for before the player was ever on screen, too.
        player.view.layoutIfNeeded()
        guard let playerCover, !playerCover.bounds.isEmpty, playerCover.isDescendant(of: player.view) else {
            return nil
        }
        return playerCover.convert(playerCover.bounds, to: player.view)
    }
}

/// `CoverArtView` as a view of its own, for UIKit to fly: what SwiftUI draws is not one.
struct MorphingCoverView: UIViewRepresentable {
    let audiobook: AudiobookModel?
    let size: CGFloat
    let cornerRadius: CGFloat
    let register: (UIView) -> Void

    private var configuration: any UIContentConfiguration {
        UIHostingConfiguration {
            // Minimized, the bar reaches into the bottom safe area, which would push the cover up.
            CoverArtView(audiobook: audiobook, size: size, cornerRadius: cornerRadius).ignoresSafeArea()
        }
        .margins(.all, 0)
        .minSize(width: 0, height: 0)
    }

    func makeUIView(context: Context) -> UIView {
        let view = configuration.makeContentView()
        view.backgroundColor = .clear
        view.layer.cornerRadius = cornerRadius
        view.layer.cornerCurve = .continuous
        return view
    }

    func updateUIView(_ view: UIView, context: Context) {
        (view as? any UIContentView)?.configuration = configuration
        register(view)
    }

    func sizeThatFits(_ proposal: ProposedViewSize, uiView: UIView, context: Context) -> CGSize? {
        CGSize(width: size, height: size)
    }
}

/// An empty view the size of what it is put behind, for UIKit to measure.
struct PlayerCoverMarker: UIViewRepresentable {
    let morph: PlayerMorph

    func makeUIView(context: Context) -> UIView {
        let view = UIView()
        view.isUserInteractionEnabled = false
        return view
    }

    func updateUIView(_ view: UIView, context: Context) { morph.playerCover = view }
}
