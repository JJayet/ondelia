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
    /// On each side of a name.
    var gap: CGFloat = 13
    let onPick: (ID) -> Void
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        // Closer together before they scroll: a name never loses its end.
        ViewThatFits(in: .horizontal) {
            GlidingRow(tabs: self, gap: gap)
            GlidingRow(tabs: self, gap: 7)
            ScrollViewReader { proxy in
                ScrollView(.horizontal) { GlidingRow(tabs: self, gap: gap) }
                    .scrollIndicators(.hidden)
                    .scrollClipDisabled()
                    .onChange(of: shown, initial: true) { _, shown in
                        withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.25)) {
                            proxy.scrollTo(shown, anchor: .center)
                        }
                    }
            }
        }
    }
}

private struct GlidingRow<ID: Hashable>: View {
    let tabs: GlidingTabs<ID>
    let gap: CGFloat
    @Namespace private var pill
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var shown: ID { tabs.shown }

    var body: some View {
        HStack(spacing: 0) {
            ForEach(tabs.items) { item in
                Button { withHapticFeedback { tabs.onPick(item.id) } } label: {
                    Text(item.name)
                        .scaledFont(14.5, weight: .semibold)
                        .foregroundStyle(item.id == shown ? Color.primary : Color.quietText)
                        .lineLimit(1)
                        .padding(.horizontal, gap)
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
            Capsule().fill(tabs.pillFill).matchedGeometryEffect(id: shown, in: pill, isSource: false)
        }
        .animation(reduceMotion ? nil : .spring(response: 0.44, dampingFraction: 0.82), value: shown)
    }
}

/// The way the last tab picked came in.
@MainActor
final class ShelfSlide {
    private var pickedSide: CGFloat = 1
    private(set) var pickedAt = Date.distantPast

    /// Where the tab shown comes from, right after it was picked: see `slidesIn(from:)`.
    var side: CGFloat? { Date.now.timeIntervalSince(pickedAt) < 0.4 ? pickedSide : nil }

    func pick(_ section: LibraryView.ShelfSection, from shown: LibraryView.ShelfSection) {
        (pickedSide, pickedAt) = (section.rawValue > shown.rawValue ? 1 : -1, .now)
    }
}

extension AnyTransition {
    /// A cover or a collection that the shelf's filter lets in, or no longer.
    static var shelfCell: AnyTransition { .scale(scale: 0.86).combined(with: .opacity) }
}

extension View {
    /// `slidesIn(from:)` for a row of the list.
    func slidesInRow(_ scroll: ShelfSlide) -> some View {
        background { RowSlider(side: scroll.side, pickedAt: scroll.pickedAt).accessibilityHidden(true) }
    }
}
