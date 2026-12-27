import AudiobookShelfClient
import Foundation
import LibraryModels

/// One collection as the shelf shows it: the stored collection plus the books it resolves to,
/// in the collection's order.
struct CollectionGroup: Identifiable {
    /// Settings key: whether a series card lists the volumes Hardcover knows that the shelf lacks.
    static let showMissingKey = "library.showMissingSeriesBooks"

    let collection: CollectionModel
    let books: [AudiobookModel]

    var id: UUID { collection.id }
    var name: String { collection.name }
    var seriesID: Int? { collection.hardcoverSeriesID }
    var isSeries: Bool { collection.isSeries }

    var totalDuration: TimeInterval {
        books.reduce(0) { $0 + $1.duration }
    }

    /// Progress across the whole collection, weighted by length — so a finished short volume
    /// does not read as more progress than half of a long one.
    var progressFraction: Double {
        let total = totalDuration
        guard total > 0 else { return 0 }
        return books.reduce(0) { $0 + Self.listened($1) } / total
    }

    /// A finished book counts in full: auto-finish fires short of the end, and a book finished
    /// on the server can sit at position 0.
    static func listened(_ book: AudiobookModel) -> TimeInterval {
        book.isFinished ? book.duration : book.currentPosition
    }

    /// Started and not finished: the strip and the "Recent" sort put these first.
    var isInProgress: Bool { progressFraction > 0 && progressFraction < 1 }

    /// When any of its books was last played.
    var lastPlayed: Date { books.map(\.lastPlayed).max() ?? .distantPast }

    /// The book being listened to, if any: the first unfinished book with progress, else the
    /// first unfinished one.
    var currentBook: AudiobookModel? {
        books.first { $0.currentPosition > 0 && !$0.isFinished } ?? books.first { !$0.isFinished }
    }

    /// One entry in the card.
    enum Volume: Identifiable {
        /// With its place in the Hardcover series when only its name says that it is that volume.
        case owned(AudiobookModel, SeriesVolume? = nil)
        /// A volume Hardcover lists that the library does not hold.
        case missing(SeriesVolume)
        /// A server's book that is not in the collection yet; it plays from the server. With its place in the
        /// Hardcover series, when that is what the collection follows.
        case server(AudiobookShelfAPI.Item, SeriesVolume? = nil)

        var id: String {
            switch self {
            case .owned(let book, _): return book.id.uuidString
            case .missing(let volume): return "hardcover-\(volume.bookID)"
            case .server(let item, _): return "server-\(item.id)"
            }
        }

        /// Whether there is nothing to listen to.
        var isMissing: Bool { if case .missing = self { true } else { false } }

        var isMain: Bool {
            switch self {
            case .owned(let book, let volume): SeriesVolume.isMain(volume?.position ?? book.hardcover?.seriesPosition)
            case .missing(let volume): SeriesVolume.isMain(volume.position)
            case .server(_, let volume): volume.map { SeriesVolume.isMain($0.position) } ?? true
            }
        }

        var sortKey: Double {
            switch self {
            case .owned(let book, let volume):
                return volume?.position ?? book.hardcover?.seriesPosition ?? .greatestFiniteMagnitude
            case .missing(let volume): return volume.position ?? .greatestFiniteMagnitude
            case .server(_, let volume): return volume?.position ?? .greatestFiniteMagnitude
            }
        }
    }

    /// The server series this Collection stands for, while the server's audiobooks are shown.
    @MainActor
    var serverSeries: AudiobookShelfAPI.Series? {
        AudiobookShelfCatalog.shared.seriesByCollection[collection.id]
    }

    /// The card's rows. A server series lists every book the server has in it, in series
    /// order, those in the Library resolved to the books themselves. A Hardcover series lists the same way
    /// those `server` has, by their names, and with `showMissing` on all the others Hardcover knows; otherwise
    /// just the books, in order.
    @MainActor
    func volumes(
        showMissing: Bool, server: AudiobookShelfCatalog.Sorted = AudiobookShelfCatalog.shared.sorted,
        linked: [String: AudiobookModel] = AudiobookShelfService.shared.libraryBooks
    ) -> [Volume] {
        let shown = Dictionary(books.map { ($0.id, $0) }) { first, _ in first }
        if let serverSeries {
            let members = (serverSeries.books ?? []).compactMap { item -> Volume? in
                guard let book = linked[item.id] else { return .server(item) }
                return shown[book.id].map { .owned($0) }
            }
            // A Library book the listener added by hand that the server does not list.
            let listed = Set(members.compactMap { volume -> UUID? in
                if case .owned(let book, _) = volume { book.id } else { nil }
            })
            return members + books.filter { !listed.contains($0.id) }.map { .owned($0) }
        }
        guard let seriesID else { return books.map { .owned($0) } }
        let catalogue = SeriesCatalog.volumes(for: seriesID)
        guard !catalogue.isEmpty else { return books.map { .owned($0) } }

        let ownedByBookID = Dictionary(
            books.compactMap { book in book.hardcover.map { ($0.id, book) } },
            uniquingKeysWith: { first, _ in first }
        )
        let author = author
        var (placed, matched) = (Set(catalogue.compactMap { ownedByBookID[$0.bookID]?.id }), Set<String>())
        var entries = catalogue.compactMap { volume -> Volume? in
            if let book = ownedByBookID[volume.bookID] { return .owned(book) }
            // Two volumes can go by the same name: a server's book is only one of them.
            if let item = server.item(like: BookIdentity(title: volume.title, author: author)),
               matched.insert(item.id).inserted {
                guard let book = linked[item.id].flatMap({ shown[$0.id] }) else { return .server(item, volume) }
                // One of these books, played from there.
                if placed.insert(book.id).inserted { return .owned(book, volume) }
            }
            return showMissing ? .missing(volume) : nil
        }
        // With nothing but these books to list, they keep the order the listener gave them.
        guard showMissing || entries.contains(where: { if case .server = $0 { true } else { false } }) else {
            return books.map { .owned($0) }
        }
        // A shelf can hold a volume the catalogue does not list — a different edition, say.
        entries += books.filter { !placed.contains($0.id) }.map { .owned($0) }
        return entries.sorted { $0.sortKey < $1.sortKey }
    }

    /// How many main volumes Hardcover lists, when it lists any.
    @MainActor
    var catalogueCount: Int? {
        guard let seriesID else { return nil }
        let volumes = SeriesCatalog.volumes(for: seriesID)
        let main = volumes.filter { SeriesVolume.isMain($0.position) }.count
        return volumes.isEmpty ? nil : main > 0 ? main : volumes.count
    }

    /// The rows in two: the series itself, then the novellas, prequels and guides around it. All in the
    /// first when it is not a Hardcover series, or when nothing in it has a number.
    @MainActor
    func parts(showMissing: Bool) -> (main: [Volume], side: [Volume]) {
        let volumes = volumes(showMissing: showMissing)
        guard isSeries, serverSeries == nil else { return (volumes, []) }
        let main = volumes.filter(\.isMain)
        return main.isEmpty ? (volumes, []) : (main, volumes.filter { !$0.isMain })
    }

    /// Resolves every collection against the library. The shelf itself keeps every book: a
    /// collection is another way in, not a place a book moves to.
    ///
    /// The library's filter picks the collections, those holding one of the books `matching` it,
    /// and leaves each one whole: its count, length and progress are those of its own screen.
    /// Collections with no match are dropped unless nothing is filtered, so an empty hand-made
    /// collection still has somewhere to be seen.
    static func build(
        collections: [CollectionModel],
        audiobooks: [AudiobookModel],
        matching: [AudiobookModel]? = nil,
        keepEmpty: Bool
    ) -> [CollectionGroup] {
        let byID = Dictionary(audiobooks.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        let matches = Set((matching ?? audiobooks).map(\.id))
        var groups: [CollectionGroup] = []
        for collection in collections {
            let books = sorted(collection.bookIDs.compactMap { byID[$0] }, by: collection.sort)
            if keepEmpty || books.contains(where: { matches.contains($0.id) }) {
                groups.append(CollectionGroup(collection: collection, books: books))
            }
        }
        // Collections with something in progress first, then alphabetically, so the shelf opens
        // on what is actually being listened to.
        groups.sort { lhs, rhs in
            guard lhs.isInProgress == rhs.isInProgress else { return lhs.isInProgress }
            return lhs.name.localizedStandardCompare(rhs.name) == .orderedAscending
        }
        return groups
    }

    /// In progress first, then most recently played: the Library's Collections strip and the
    /// Collections screen's "Recent" sort.
    static func byRecent(_ lhs: CollectionGroup, _ rhs: CollectionGroup) -> Bool {
        guard lhs.isInProgress == rhs.isInProgress else { return lhs.isInProgress }
        guard lhs.lastPlayed == rhs.lastPlayed else { return lhs.lastPlayed > rhs.lastPlayed }
        return lhs.name.localizedStandardCompare(rhs.name) == .orderedAscending
    }

    /// `bookIDs` order for manual; otherwise the chosen key, ties broken by title.
    static func sorted(_ books: [AudiobookModel], by sort: CollectionSort) -> [AudiobookModel] {
        switch sort {
        case .manual:
            return books
        case .seriesPosition:
            return books.sorted(by: inReadingOrder)
        case .title:
            return books.sorted(by: byTitle)
        case .author:
            return books.sorted { lhs, rhs in
                let names = (lhs.author ?? "").localizedStandardCompare(rhs.author ?? "")
                return names == .orderedSame ? byTitle(lhs, rhs) : names == .orderedAscending
            }
        case .dateAdded:
            return books.sorted { lhs, rhs in
                lhs.dateAdded == rhs.dateAdded ? byTitle(lhs, rhs) : lhs.dateAdded < rhs.dateAdded
            }
        case .releaseDate:
            // Oldest first; books Hardcover has no date for go last, by title.
            return books.sorted { lhs, rhs in
                switch (lhs.hardcover?.releaseDate, rhs.hardcover?.releaseDate) {
                case let (left?, right?) where left != right: return left < right
                case (nil, .some): return false
                case (.some, nil): return true
                default: return byTitle(lhs, rhs)
                }
            }
        }
    }

    private static func byTitle(_ lhs: AudiobookModel, _ rhs: AudiobookModel) -> Bool {
        (lhs.title ?? "").localizedStandardCompare(rhs.title ?? "") == .orderedAscending
    }

    /// Volume order, falling back to title for the books Hardcover has no position for.
    static func inReadingOrder(_ lhs: AudiobookModel, _ rhs: AudiobookModel) -> Bool {
        switch (lhs.hardcover?.seriesPosition, rhs.hardcover?.seriesPosition) {
        case let (left?, right?) where left != right:
            return left < right
        case (nil, .some):
            return false
        case (.some, nil):
            return true
        default:
            return (lhs.title ?? "").localizedStandardCompare(rhs.title ?? "") == .orderedAscending
        }
    }
}
