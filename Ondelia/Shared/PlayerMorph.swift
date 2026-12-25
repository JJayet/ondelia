import LibraryModels
import SwiftUI
import UIKit

/// What flies between the mini player and the player, and where it is on either side.
///
/// Both mark the places of their cover and of the audiobook's name. While `PlayerFlight` moves
/// copies of the two between them, the real ones are hidden.
@MainActor
@Observable
final class PlayerMorph {
    enum Part { case bar, cover, title }

    /// The mini player exists twice: above the tab bar, and inside it once it is minimized.
    enum Side {
        case expandedBar, inlineBar, player

        var coverCornerRadius: CGFloat {
            switch self {
            case .expandedBar: 8
            case .inlineBar: 7
            case .player: 20
            }
        }
    }

    private struct Place: Hashable {
        let part: Part
        let side: Side
    }

    private struct Marker { weak var view: UIView? }

    /// The real cover and name are hidden: their copies are on the way.
    private(set) var isFlying = false
    /// The player's controls, gone while it changes size.
    private(set) var showsControls = true

    /// The audiobook the player shows.
    @ObservationIgnored weak var book: AudiobookModel?
    @ObservationIgnored private var markers: [Place: Marker] = [:]

    func takeOff() {
        isFlying = true
        showsControls = false
    }

    func showControls() { showsControls = true }

    func land() {
        isFlying = false
        showsControls = true
    }

    func mark(_ part: Part, on side: Side, with view: UIView) {
        markers[Place(part: part, side: side)] = Marker(view: view)
    }

    /// Where a part is, in the coordinates of `view`; nil when it is not on screen.
    func frame(of part: Part, on side: Side, in view: UIView) -> CGRect? {
        guard let marker = markers[Place(part: part, side: side)]?.view,
              marker.window != nil, !marker.bounds.isEmpty else { return nil }
        return marker.convert(marker.bounds, to: view)
    }

    /// The mini player in sight. Sent to the other one, the player shrank into the bottom corner.
    var barInSight: Side? {
        [Side.expandedBar, .inlineBar].first { side in
            guard let bar = markers[Place(part: .bar, side: side)]?.view, bar.window != nil else { return false }
            return sequence(first: bar, next: \.superview).allSatisfy { !$0.isHidden && $0.alpha > 0.01 }
        }
    }
}

extension View {
    /// Marks where this is, for the player to fly from or to, and hides it meanwhile.
    func flies(
        _ part: PlayerMorph.Part, on side: PlayerMorph.Side,
        showing book: AudiobookModel? = nil, with morph: PlayerMorph?
    ) -> some View {
        modifier(FlyingPart(part: part, side: side, book: book, morph: morph))
    }

    /// The rest of the player, which fades rather than flies.
    func fadesInFlight(with morph: PlayerMorph?) -> some View { modifier(FlightFade(morph: morph)) }
}

private struct FlyingPart: ViewModifier {
    let part: PlayerMorph.Part
    let side: PlayerMorph.Side
    let book: AudiobookModel?
    let morph: PlayerMorph?

    func body(content: Content) -> some View {
        content
            .opacity(morph?.isFlying == true && part != .bar ? 0 : 1)
            .background {
                if let morph {
                    PlaceMarker(part: part, side: side, book: book, morph: morph).accessibilityHidden(true)
                }
            }
    }
}

private struct FlightFade: ViewModifier {
    let morph: PlayerMorph?

    func body(content: Content) -> some View {
        content.animation(.easeInOut(duration: 0.2)) { $0.opacity(morph?.showsControls == false ? 0 : 1) }
    }
}

/// An empty view the size of what it is put behind, for UIKit to measure.
private struct PlaceMarker: UIViewRepresentable {
    let part: PlayerMorph.Part
    let side: PlayerMorph.Side
    let book: AudiobookModel?
    let morph: PlayerMorph

    func makeUIView(context: Context) -> UIView {
        let view = UIView()
        view.isUserInteractionEnabled = false
        return view
    }

    func updateUIView(_ view: UIView, context: Context) {
        morph.mark(part, on: side, with: view)
        if let book { morph.book = book }
    }
}

/// The audiobook's name at the top of the player and in the mini player, and in flight.
struct PlayerTitle: View {
    let title: String?
    var isInMiniPlayer = false

    var body: some View {
        Group {
            if isInMiniPlayer {
                Text(title ?? AudiobookModel.unknownTitle).font(.subheadline).fontWeight(.medium)
            } else {
                Text(title ?? AudiobookModel.unknownTitle).scaledFont(14.5, weight: .semibold)
            }
        }
        .lineLimit(1)
        // "Dungeon Crawler Carl … Season 3": the volume is at the end.
        .truncationMode(.middle)
    }
}
