import Foundation

extension Recommender {
    /// A book that can be picked: one in the Library, or a server book it has not joined.
    struct Candidate: Identifiable {
        enum Source {
            case book(AudiobookModel)
            case server(AudiobookShelfAPI.Item)
        }

        let source: Source
        let title: String
        let author: String?
        /// "The Expanse #2", or the series' name alone.
        let series: String?
        /// The volume's place in its series, when known.
        let position: Double?
        let genres: [String]
        let blurb: String
        let duration: TimeInterval?

        var id: String {
            switch source {
            case .book(let book): book.id.uuidString
            case .server(let item): item.id
            }
        }

        init(_ item: AudiobookShelfAPI.Item) {
            source = .server(item)
            title = item.title
            author = item.author
            let metadata = item.media.metadata
            series = [metadata.seriesName, metadata.series?.name].compactMap { $0 }.first { !$0.isEmpty }
            position = metadata.series?.sequence.flatMap(Double.init) ?? series.flatMap(Recommender.firstPosition)
            genres = item.media.metadata.genres ?? []
            blurb = item.media.metadata.description ?? ""
            duration = item.media.duration
        }

        /// `series`: the name of the series Collection holding it, when there is one.
        init(_ book: AudiobookModel, series: String? = nil) {
            source = .book(book)
            title = book.title ?? ""
            author = book.author
            self.series = series ?? book.hardcover?.seriesName
            position = book.hardcover?.seriesPosition
            genres = book.hardcover?.genres ?? []
            blurb = book.hardcover?.summary ?? ""
            duration = book.duration > 0 ? book.duration : nil
        }
    }

    enum Failure: LocalizedError {
        case noHistory

        var errorDescription: String? {
            switch self {
            case .noHistory:
                NSLocalizedString("Listen to a book or two first: picks are based on what you played.", comment: "Recommendations: no listening history yet")
            }
        }
    }

    /// Less than this and a book was only sampled: it says nothing about taste.
    static let sampleThreshold: TimeInterval = 30 * 60

    static func isListened(_ book: AudiobookModel) -> Bool {
        book.isFinished || book.currentPosition >= sampleThreshold
    }

    /// Books listened to for real, most recently played first.
    static func history(_ books: [AudiobookModel]) -> [AudiobookModel] {
        books.filter(isListened).sorted { $0.lastPlayed > $1.lastPlayed }
    }

    static func isStarted(_ book: AudiobookModel) -> Bool { book.currentPosition > 0 || book.isFinished }

    /// Whether the picks would hold a book: something listened to, and a book to continue or
    /// one not started yet, in the Library or on the server. The Library redraws it often, so
    /// it sorts nothing, and `hasServerBooks`, which reads the whole catalogue, comes last.
    static func hasPicks(books: [AudiobookModel], hasServerBooks: () -> Bool) -> Bool {
        guard books.contains(where: isListened) else { return false }
        return books.contains { isListened($0) && !$0.isFinished } || books.contains { !isStarted($0) } || hasServerBooks()
    }

    /// The series Collections: Hardcover's and the server's.
    static func seriesCollections(_ collections: [CollectionModel]) -> [CollectionModel] {
        collections.filter { $0.isSeries || AudiobookShelfCatalog.shared.seriesByCollection[$0.id] != nil }
    }

    /// "The Expanse #2, Other #5": "the expanse" and "other".
    nonisolated static func seriesNames(_ series: String) -> [String] {
        series.split(separator: ",").map {
            $0.replacingOccurrences(of: #"\s*#[\d.]+\s*$"#, with: "", options: .regularExpression)
                .trimmingCharacters(in: .whitespaces)
                .lowercased()
        }
    }

    /// "The Expanse #2, Other #5": 2.
    nonisolated static func firstPosition(_ series: String) -> Double? {
        series.range(of: #"#[\d.]+"#, options: .regularExpression).flatMap { Double(series[$0].dropFirst()) }
    }

    /// "The Final Empire [Abridged]" and "The Final Empire (Unabridged)" are the same book.
    static func normalizedTitle(_ title: String) -> String {
        title.replacingOccurrences(of: #"\s*[\[(][^\])]*[\])]"#, with: "", options: .regularExpression)
            .trimmingCharacters(in: .whitespaces)
            .lowercased()
    }
}
