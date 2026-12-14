import Foundation

extension Recommender {
    /// What the listener answered with a chip (design 16a). Each one reshapes the shortlist
    /// itself, so it holds without the model too; the model is also told, to pick and phrase.
    enum Mood: String, CaseIterable, Identifiable {
        case base, shorter, darker, sameWorld, surprise

        var id: String { rawValue }

        /// Moods only the model can judge, from the blurbs: hidden without it.
        var needsModel: Bool { self == .darker || self == .surprise }

        /// Shorter than this is an evening or two.
        static let shortLimit: TimeInterval = 4 * 3600

        var label: String {
            switch self {
            case .base: ""
            case .shorter: NSLocalizedString("Shorter", comment: "Recommendations: reply chip, a shorter book")
            case .darker: NSLocalizedString("Darker", comment: "Recommendations: reply chip, a darker book")
            case .sameWorld: NSLocalizedString("Same World", comment: "Recommendations: reply chip, same authors or series")
            case .surprise: NSLocalizedString("Surprise Me", comment: "Recommendations: reply chip, something unexpected")
            }
        }

        /// For the model, in English like its instructions.
        var request: String? {
            switch self {
            case .base: nil
            case .shorter: "Something shorter: under four hours."
            case .darker: "Something darker."
            case .sameWorld: "More of the same world: the same authors or series."
            case .surprise: "Surprise me: nothing like what I usually play."
            }
        }

        /// Over a pick the model did not tag.
        var tag: String {
            switch self {
            case .base: NSLocalizedString("Something Different", comment: "Recommendations: the model's pick away from the usual")
            case .shorter: NSLocalizedString("An Evening or Two", comment: "Recommendations: tag over a short book")
            case .darker: NSLocalizedString("Darker", comment: "Recommendations: reply chip, a darker book")
            case .sameWorld: NSLocalizedString("Same World", comment: "Recommendations: reply chip, same authors or series")
            case .surprise: NSLocalizedString("Off Your Path", comment: "Recommendations: tag over an unexpected book")
            }
        }
    }

    /// The books a mood picks from: away from the listener's habits, except `sameWorld`, which
    /// stays in them; `shorter` keeps what fits an evening or two, `surprise` the least alike.
    /// An answer the model suggested searches the whole library for its keywords instead.
    static func shortlist(
        for mood: Mood,
        ask: Suggestion? = nil,
        books: [AudiobookModel],
        collections: [CollectionModel],
        server: [AudiobookShelfAPI.Item],
        excluding excluded: Set<String>,
        shown: Set<String> = [],
        atLeast: Int
    ) -> [Candidate] {
        if let ask, !ask.keywords.isEmpty {
            return askShortlist(ask, books: books, collections: collections, server: server, excluding: excluded, shown: shown, atLeast: atLeast)
        }
        func all() -> [Candidate] {
            differentShortlist(books: books, collections: collections, server: server, excluding: excluded, shown: shown, atLeast: atLeast, limit: .max)
        }
        switch mood {
        case .base, .darker:
            return differentShortlist(books: books, collections: collections, server: server, excluding: excluded, shown: shown, atLeast: atLeast)
        case .shorter:
            let short = all().filter { ($0.duration ?? .infinity) <= Mood.shortLimit }
            let list = short.count >= atLeast ? short : all().sorted { ($0.duration ?? .infinity) < ($1.duration ?? .infinity) }
            return Array(list.prefix(shortlistSize))
        case .surprise:
            // Ranked most alike first: the end of the list is the furthest from the history.
            return Array(all().reversed().prefix(shortlistSize))
        case .sameWorld:
            return sameWorldShortlist(books: books, collections: collections, server: server, excluding: excluded)
        }
    }

    /// Books whose genres, title, series or blurb hold the answer's keywords, the most matched
    /// first, with the history's genres as a tie-break: "cosier" finds cosy LitRPG for a LitRPG
    /// listener. The listener's own authors are welcome here. Too few, and the usual picks follow.
    static func askShortlist(
        _ ask: Suggestion,
        books: [AudiobookModel],
        collections: [CollectionModel],
        server: [AudiobookShelfAPI.Item],
        excluding excluded: Set<String>,
        shown: Set<String>,
        atLeast: Int
    ) -> [Candidate] {
        let pool = pool(books: books, collections: collections, server: server, excluding: excluded)
        let keywords = Set(ask.keywords.map(folded).filter { $0.count > 2 })
        func hits(_ candidate: Candidate) -> Int {
            let text = folded(([candidate.title, candidate.series ?? "", candidate.blurb] + candidate.genres).joined(separator: " "))
            return keywords.filter(text.contains).count
        }
        let matching = pool.candidates.filter { hits($0) > 0 }
        let found = ranked(matching, score: { Double(hits($0) * 3 + pool.shared($0)) }, shown: shown)
        guard found.count < atLeast else { return Array(found.prefix(shortlistSize)) }
        let taken = excluded.union(found.map(\.id))
        let rest = differentShortlist(books: books, collections: collections, server: server, excluding: taken, shown: shown, atLeast: atLeast)
        return Array((found + rest).prefix(shortlistSize))
    }

    private static func folded(_ text: String) -> String {
        text.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: nil)
    }

    /// Unstarted books by the history's authors or in its series, earliest volume first.
    static func sameWorldShortlist(
        books: [AudiobookModel],
        collections: [CollectionModel],
        server: [AudiobookShelfAPI.Item],
        excluding excluded: Set<String>
    ) -> [Candidate] {
        let history = history(books)
        let authors = Set(history.compactMap { $0.author?.lowercased() })
        let started = books.filter(isStarted)
        let titles = Set(started.compactMap { $0.title.map(normalizedTitle) })
        let startedIDs = Set(started.map(\.id))
        let series = seriesCollections(collections)
        let listened = Set(series.filter { $0.bookIDs.contains(where: startedIDs.contains) }.map { $0.name.lowercased() })
        let seriesOf = Dictionary(series.flatMap { collection in collection.bookIDs.map { ($0, collection.name) } }) { first, _ in first }

        let candidates = books.filter { !isStarted($0) }.map { Candidate($0, series: seriesOf[$0.id]) } + server.map(Candidate.init)
        let kin = candidates.filter { candidate in
            let names = candidate.series.map(seriesNames) ?? []
            return !excluded.contains(candidate.id)
                && !titles.contains(normalizedTitle(candidate.title))
                && (authors.contains(candidate.author?.lowercased() ?? "") || !listened.isDisjoint(with: names))
        }
        return Array(kin.sorted { ($0.position ?? .infinity) < ($1.position ?? .infinity) }.prefix(shortlistSize))
    }
}
