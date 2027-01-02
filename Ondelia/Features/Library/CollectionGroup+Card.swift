import AudiobookShelfClient
import Foundation
import LibraryModels

// MARK: - What is said of it
extension CollectionGroup {
    /// What a tile or a row shows. Its volumes are gone through once: they are matched by name with the server's.
    struct Card {
        /// The first three, in the collection's order, server books included.
        let covers: [CollectionCovers.Source]
        /// "3 volumes" or "3 of 6" for a series, "3 books" for a hand-made collection.
        let count: String
        /// "5 books · 55h 6m left", or its whole length once there is nothing left.
        let summary: String
    }

    @MainActor
    var card: Card {
        let held = volumes(showMissing: false)
        let count = countLabel(held)
        return Card(covers: Array(coverSources(of: held).prefix(3)), count: count, summary: summary(held, count: count))
    }

    /// What a tile says with VoiceOver: its line, and how far its progress bar goes.
    @MainActor
    func spoken(_ card: Card) -> String {
        guard progressFraction > 0 else { return card.summary }
        let heard = String(
            format: NSLocalizedString("%d%% listened", comment: "Percent of the book heard"), Int(progressFraction * 100)
        )
        return card.summary + ", " + heard
    }

    /// The page's line: how long the series is, when Hardcover also lists what goes around it.
    @MainActor
    var headline: String {
        let card = card
        guard let total = catalogueCount, !parts(showMissing: true).side.isEmpty else { return card.summary }
        let count = String(format: NSLocalizedString("%d main books", comment: "Collection page: a series' books, without the side stories"), total)
        return count + card.summary.dropFirst(card.count.count)
    }

    @MainActor
    private func countLabel(_ held: [Volume]) -> String {
        guard isSeries, serverSeries == nil else {
            // The server's count too: they play from there.
            return String(format: NSLocalizedString("%d books", comment: "Number of books in a collection"), held.count)
        }
        let main = held.filter(\.isMain).count
        guard let total = catalogueCount, total > (main > 0 ? main : held.count) else {
            return String(format: NSLocalizedString("%d volumes", comment: "Number of books in a series"), held.count)
        }
        return String(
            format: NSLocalizedString("%d of %d", comment: "Owned volumes out of the whole series"),
            main > 0 ? main : held.count,
            total
        )
    }

    @MainActor
    private func summary(_ held: [Volume], count: String) -> String {
        // Those a server has count too: they are as much to hear.
        let onServer = held.reduce(0) { sum, volume in
            guard case .server(let item, _) = volume, !AudiobookShelfService.shared.isFinished(item.id) else { return sum }
            return sum + (item.media.duration ?? 0)
        }
        let (left, whole) = (remaining + onServer, totalDuration + onServer)
        guard whole > 0 else { return count }
        return count + " · " + (left > 0 && isStarted ? left.timeLeftInline : whole.hoursMinutesFormatted)
    }

    @MainActor
    private var isStarted: Bool { books.contains { $0.isFinished || $0.latestPosition > 0 } }

    /// The author every book shares, or the first one's; nil when there is none.
    var author: String? {
        let authors = books.compactMap(\.author).filter { !$0.isEmpty }
        return authors.first
    }

    @MainActor var remaining: TimeInterval {
        books.reduce(0) { $0 + ($1.isFinished ? 0 : max($1.duration - $1.latestPosition, 0)) }
    }
}
