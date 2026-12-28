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

    /// The mini player exists twice: above the tab bar, and inside it once it is minimized. Around
    /// iPhone Duo's fold it is a row of the left half.
    enum Side {
        case expandedBar, inlineBar, dockedBar, player

        var coverCornerRadius: CGFloat {
            switch self {
            case .expandedBar: 8
            case .inlineBar: 7
            case .dockedBar: 21
            case .player: 20
            }
        }
    }

    private struct Marker {
        weak var view: UIView?
        let part: Part
        let side: Side
    }

    /// The real cover and name are hidden: their copies are on the way.
    private(set) var isFlying = false
    /// The player's controls, gone while it changes size.
    private(set) var showsControls = true

    /// The audiobook the player shows.
    @ObservationIgnored weak var book: AudiobookModel?
    /// Several may claim one place: the system makes two copies of the mini player, and the one for
    /// the minimized tab bar can start out as the other, before it is told where it goes.
    @ObservationIgnored private var markers: [Marker] = []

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
        markers.removeAll { $0.view == nil || $0.view === view }
        markers.append(Marker(view: view, part: part, side: side))
    }

    /// Where a part is, in the coordinates of `view`; nil when it is not on screen.
    func frame(of part: Part, on side: Side, in view: UIView) -> CGRect? {
        let marks = views(of: part, on: side)
        // The player's own are out of sight while it fades.
        guard let mark = marks.last(where: Self.isInSight) ?? marks.last else { return nil }
        return mark.convert(mark.bounds, to: view)
    }

    /// The mini player in sight. Sent to the other one, the player shrank into the bottom corner.
    var barInSight: Side? {
        [Side.expandedBar, .inlineBar, .dockedBar].first { views(of: .bar, on: $0).contains(where: Self.isInSight) }
    }

    private func views(of part: Part, on side: Side) -> [UIView] {
        markers.filter { $0.part == part && $0.side == side }.compactMap(\.view)
            .filter { $0.window != nil && !$0.bounds.isEmpty }
    }

    private static func isInSight(_ view: UIView) -> Bool {
        sequence(first: view, next: \.superview).allSatisfy { !$0.isHidden && $0.alpha > 0.01 }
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

    /// The rest of the player, which fades rather than flies. With an `order`, it then comes back up into
    /// place that many steps after the first.
    func fadesInFlight(_ order: Int? = nil, with morph: PlayerMorph?) -> some View {
        modifier(FlightFade(order: order, morph: morph))
    }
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
    let order: Int?
    let morph: PlayerMorph?

    func body(content: Content) -> some View {
        let shows = morph?.showsControls != false
        let delay = Double(order ?? 0) * 0.045
        content
            .animation(shows ? .spring(response: 0.36, dampingFraction: 0.56).delay(delay) : .easeInOut(duration: 0.2)) {
                $0.offset(y: shows || order == nil ? 0 : 26).scaleEffect(shows || order == nil ? 1 : 0.94)
            }
            .animation(.easeInOut(duration: 0.2).delay(shows ? delay : 0)) { $0.opacity(shows ? 1 : 0) }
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
