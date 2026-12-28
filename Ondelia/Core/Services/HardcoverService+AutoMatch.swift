import Foundation
import LibraryModels

// MARK: - Auto-match

extension HardcoverService {
    /// Links freshly imported books to their best search result, when auto-match is on.
    ///
    /// A batch that produces the same Hardcover book twice is left entirely unlinked. Multi-file
    /// rips search alike, and a wrong link is worse than no link: it would mark a book the
    /// reader has not touched as read.
    func autoMatch(_ audiobooks: [AudiobookModel]) async {
        guard isLinked, autoMatchEnabled, !audiobooks.isEmpty else { return }

        var candidates: [(book: AudiobookModel, link: HardcoverLink)] = []
        for audiobook in audiobooks where audiobook.hardcover == nil {
            do {
                guard let hit = try await search(searchQuery(for: audiobook), perPage: 1).first else { continue }
                candidates.append((audiobook, HardcoverLink(hit)))
            } catch {
                Log.hardcover.error("Auto-match search failed: \(error.localizedDescription)")
            }
        }

        while let candidate = candidates.first {
            candidates.removeFirst()
            guard !candidates.contains(where: { $0.link.id == candidate.link.id }) else {
                candidates.removeAll { $0.link.id == candidate.link.id }
                Log.hardcover.info("Skipped an ambiguous auto-match: several books matched one Hardcover id")
                continue
            }
            await link(candidate.link, to: candidate.book)
        }
    }
}
