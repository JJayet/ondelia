import SwiftUI

/// The way to the Librarian from the Library, where it has no tab of its own: its orb, beside the "+".
struct LibrarianButton: View {
    /// The tip points at it, and it swells for it.
    let isPointedAt: Bool
    @Environment(\.playerRouter) private var playerRouter
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        Button {
            PageFlights.shared.open(.librarian)
            withHapticFeedback { playerRouter?.openLibrarian() }
        } label: {
            LibrarianOrb(size: 25)
                .coverPlace(CoverSpot(spot: .orbButton, cover: CoverSpot.orb), cornerRadius: 0) { AnyView(LibrarianOrb.flying($0)) }
                .keyframeAnimator(initialValue: 1.0, trigger: isPointedAt) { orb, scale in
                    orb.scaleEffect(scale)
                } keyframes: { _ in
                    // As the tip comes, not as it goes.
                    LinearKeyframe(isPointedAt || reduceMotion ? 1 : 1.35, duration: 0.25, timingCurve: .easeInOut)
                    LinearKeyframe(1, duration: 0.45, timingCurve: .easeInOut)
                }
                .frame(width: 44, height: 44)
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(NSLocalizedString("The Librarian", comment: "Who recommends books, in a conversation"))
        .accessibilityIdentifier(AccessibilityIdentifiers.Library.librarianButton)
    }
}

/// "Looking for something to listen to?", once, under the orb. It waits for the Library to be still and
/// uncovered, and a scroll sends it away.
struct LibrarianTipModifier: ViewModifier {
    @Binding var isShown: Bool
    /// The orb, in the window.
    let orb: CGRect
    /// Something else asks for attention: the player, another page, news of a wanted book.
    let isBusy: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private static let width: CGFloat = 262

    func body(content: Content) -> some View {
        content
            .overlay {
                GeometryReader { geometry in
                    let frame = geometry.frame(in: .global)
                    let x = min(max(orb.midX - frame.minX - Self.width + 74, 12), frame.width - Self.width - 12)
                    if isShown, orb.width > 0 {
                        TipBubble(
                            title: NSLocalizedString("Looking for something to listen to?", comment: "Tip title: the Librarian's button"),
                            message: NSLocalizedString("Ask the Librarian.", comment: "Tip message: the Librarian's button"),
                            arrowEdge: .top,
                            arrowMiddle: orb.midX - frame.minX - x
                        ) { close() }
                        .offset(x: x, y: orb.maxY - frame.minY + 4)
                        .transition(reduceMotion ? .opacity : .scale(scale: 0.9, anchor: .topTrailing).combined(with: .opacity))
                    }
                }
            }
            .onScrollPhaseChange { _, phase in if phase == .interacting, isShown { close() } }
            .onChange(of: isBusy) { _, isBusy in if isBusy, isShown { close() } }
            .task(id: isBusy || orb.width == 0) {
                guard !isBusy, orb.width > 0, OneTimeTip.librarian.isDue else { return }
                try? await Task.sleep(for: .seconds(2.6))
                guard !Task.isCancelled else { return }
                OneTimeTip.librarian.markSeen()
                withAnimation(.spring(response: 0.36, dampingFraction: 0.72)) { isShown = true }
            }
    }

    private func close() { withAnimation(.easeOut(duration: 0.2)) { isShown = false } }
}
