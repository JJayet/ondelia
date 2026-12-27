import SwiftUI

/// A few names side by side, the one shown on a pill that glides to the next: the Library's Books,
/// Collections and Want to Read, and what the player has to look through.
struct GlidingTabs<ID: Hashable>: View {
    struct Item: Identifiable {
        let id: ID
        let name: String
        var identifier: String?
    }

    let items: [Item]
    let shown: ID
    var pillFill = Color.calmFill
    let onPick: (ID) -> Void
    @Namespace private var pill
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        HStack(spacing: 0) {
            ForEach(items) { item in
                Button { withHapticFeedback { onPick(item.id) } } label: {
                    Text(item.name)
                        .scaledFont(14.5, weight: .semibold)
                        .foregroundStyle(item.id == shown ? .primary : .secondary)
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                        .padding(.horizontal, 13)
                        .frame(minHeight: 44)
                        .contentShape(Capsule())
                }
                .buttonStyle(.plain)
                .matchedGeometryEffect(id: item.id, in: pill)
                .accessibilityAddTraits(item.id == shown ? .isSelected : [])
                .accessibilityIdentifier(item.identifier ?? "")
            }
        }
        .background {
            Capsule().fill(pillFill).matchedGeometryEffect(id: shown, in: pill, isSource: false)
        }
        .animation(reduceMotion ? nil : .spring(response: 0.44, dampingFraction: 0.82), value: shown)
    }
}

/// The shelf's scroll view, and where each tab was left in it.
///
/// UIKit's, as the one way in that the grid and the list share.
@MainActor
final class ShelfScroll {
    /// Behind the tabs.
    fileprivate weak var marker: UIView?
    private var left: [LibraryView.ShelfSection: CGFloat] = [:]
    private var pickedSide: CGFloat = 1
    private(set) var pickedAt = Date.distantPast

    /// Where the tab shown comes from, right after it was picked: see `slidesIn(from:)`.
    var side: CGFloat? { Date.now.timeIntervalSince(pickedAt) < 0.4 ? pickedSide : nil }

    private var view: UIScrollView? {
        marker.flatMap { marker in
            sequence(first: marker, next: \.superview).lazy.compactMap { $0 as? UIScrollView }.first
        }
    }

    /// How far down what scrolls the tabs are when nothing holds them.
    private func tabsTop(in view: UIScrollView) -> CGFloat? {
        guard let marker else { return nil }
        guard let list = view as? UICollectionView else { return marker.convert(CGPoint.zero, to: view).y }
        // The list's are held at the top: right over the first row, they are where they would be.
        let last = list.numberOfSections - 1
        guard last >= 0, list.numberOfItems(inSection: last) > 0 else { return nil }
        return list.layoutAttributesForItem(at: IndexPath(item: 0, section: last)).map { $0.frame.minY - marker.bounds.height }
    }

    /// `change` shows the other tab. With the tabs still in the page nothing moves; once they stick to the
    /// top, the tab comes back where it was left.
    func pick(_ section: LibraryView.ShelfSection, from shown: LibraryView.ShelfSection, change: () -> Void) {
        (pickedSide, pickedAt) = (section.rawValue > shown.rawValue ? 1 : -1, .now)
        guard let view, let tabsTop = tabsTop(in: view) else { return change() }
        let top = tabsTop - view.adjustedContentInset.top
        left[shown] = view.contentOffset.y
        let isStuck = view.contentOffset.y >= top
        change()
        guard isStuck else { return }
        let target = max(top, left[section] ?? 0)
        // Once the tab is laid out: until then its height is the other one's.
        DispatchQueue.main.async {
            view.layoutIfNeeded()
            let bottom = view.contentSize.height + view.adjustedContentInset.bottom - view.bounds.height
            view.contentOffset.y = min(target, max(bottom, -view.adjustedContentInset.top))
        }
    }
}

/// Behind the tabs, to find the scroll view they are in.
struct ShelfScrollReader: UIViewRepresentable {
    let scroll: ShelfScroll

    func makeUIView(context: Context) -> UIView {
        let view = UIView()
        view.isUserInteractionEnabled = false
        return view
    }

    func updateUIView(_ view: UIView, context: Context) { scroll.marker = view }
}

extension AnyTransition {
    /// A cover or a collection that the shelf's filter lets in, or no longer.
    static var shelfCell: AnyTransition { .scale(scale: 0.86).combined(with: .opacity) }
}

extension View {
    /// `slidesIn(from:)` for a row of the list.
    func slidesInRow(_ scroll: ShelfScroll) -> some View {
        background { RowSlider(side: scroll.side, pickedAt: scroll.pickedAt).accessibilityHidden(true) }
    }

    /// Keeps the tabs in sight once they reach the top of the grid, what scrolls fading under them. The list's
    /// are a section header, which does it by itself.
    func sticksToTop(margin: CGFloat) -> some View {
        background {
            LinearGradient(
                stops: [.init(color: .page, location: 0), .init(color: .page, location: 0.72), .init(color: .page.opacity(0), location: 1)],
                startPoint: .top, endPoint: .bottom
            )
            .padding(.horizontal, -margin)
            .padding(.top, -8)
            .padding(.bottom, -14)
            .visualEffect { content, proxy in
                content.opacity(proxy.frame(in: .scrollView).minY < 4 ? 1 : 0)
            }
        }
        .visualEffect { content, proxy in
            content.offset(y: max(0, -proxy.frame(in: .scrollView).minY))
        }
        .zIndex(1)
    }
}
