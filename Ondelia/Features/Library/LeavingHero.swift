import LibraryModels
import SwiftUI

/// The listener started another audiobook: as the player closes on the Library, the one it took the place of
/// goes from there to Up Next, or back to its place on the shelf when it was barely begun.
struct LeavingHero: ViewModifier {
    let hero: AudiobookModel?
    @State private var left: (book: UUID, at: Date)?
    @Environment(\.playerRouter) private var playerRouter

    func body(content: Content) -> some View {
        let isPlayerOpen = playerRouter?.presented != nil
        content
            .onChange(of: hero?.id) { old, _ in left = old.map { ($0, .now) } }
            .onChange(of: isPlayerOpen) { _, isOpen in
                if isOpen {
                    // The audiobook changes right before the player comes, or under it.
                    if let left, left.at.timeIntervalSinceNow < -2 { self.left = nil }
                } else if let left, let hero {
                    self.left = nil
                    fly(left.book, from: hero)
                }
            }
    }

    private func fly(_ book: UUID, from hero: AudiobookModel) {
        let isNext = PlayQueue.shared.books(in: AudiobookManager.shared.audiobooks).contains { $0.id == book }
        CoverFlights.shared.fly(
            from: CoverSpot(spot: .hero, cover: hero.id.uuidString),
            to: CoverSpot(spot: isNext ? .upNext : .shelf, cover: book.uuidString),
            along: .init(
                spring: Spring(response: 0.46, dampingRatio: 0.92), delay: 0.29, arc: CGSize(width: 74, height: 0), lean: 7
            )
        )
    }
}
