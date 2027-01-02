import AudiobookShelfClient
import Foundation
import LibraryModels

/// An audiobook the Librarian knows of: in the Library, or on a shown server. A value, so what answers can
/// read it away from the main thread.
struct ShelfBook: Identifiable, Hashable, Sendable {
    enum Progress: Hashable, Sendable { case notStarted, underway(Double), finished }

    /// The audiobook's, or the server's for one that has not joined the Library.
    let id: String
    var title: String
    var author: String?
    var duration: TimeInterval = 0
    /// Lowercased names, "the expanse": a server lists several for one book.
    var series: [String] = []
    var position: Double?
    var genres: [String] = []
    var blurb = ""
    var progress = Progress.notStarted
    /// Less than half an hour of it says nothing about taste.
    var isListened = false
    var lastPlayed = Date.distantPast
}

/// Every audiobook the listener has, and which of them the Librarian may offer.
struct LibrarianShelf: Sendable {
    var books: [ShelfBook]
    /// In the player.
    var currentID: String?
    /// Finished, then deleted. Apart from `books`, which ChatGPT is told of: the yes it was given is for the
    /// audiobooks the listener has.
    var gone: [BookIdentity] = []
    /// The titles in Up Next, in order.
    var upNext: [String] = []
    /// The servers' series and collections.
    var collections: [ShelfCollection] = []

    /// How many the on-device model reads: they share its 4,000 tokens with the conversation.
    static let shortlistSize = 16

    subscript(id: String) -> ShelfBook? { books.first { $0.id == id } }

    private var inPlayer: ShelfBook? { currentID.flatMap { self[$0] } }
    /// The one in the player, unless it is finished: there is nothing to listen to another one after then.
    var playing: ShelfBook? { inPlayer.flatMap { $0.progress == .finished ? nil : $0 } }
    var justFinished: ShelfBook? { inPlayer.flatMap { $0.progress == .finished ? $0 : nil } }

    /// Heard for real, the last one first.
    var history: [ShelfBook] { books.filter(\.isListened).sorted { $0.lastPlayed > $1.lastPlayed } }

    /// What can be offered: not the one playing, nothing finished, nothing in `offered`, no other edition
    /// of any of those, and a series only where the listener is in it.
    func eligible(offered: Set<String>) -> [ShelfBook] {
        let closed = books.filter { isDone($0, offered: offered) }
        let closedIDs = Set(closed.map(\.id))
        let closedTitles = Dictionary(grouping: closed.map(\.identity) + gone, by: { TitleKey.of($0.title).words })
        let bySeries = Dictionary(grouping: books.flatMap { book in book.series.map { ($0, book) } }, by: \.0)
            .mapValues { $0.map(\.1) }
        return books.filter { book in
            guard !closedIDs.contains(book.id), !book.title.isEmpty else { return false }
            let twins = closedTitles[TitleKey.of(book.title).words] ?? []
            guard !twins.contains(where: { Self.isNamed(book.identity, $0) }) else { return false }
            return isWithinReach(book, in: book.series.flatMap { bySeries[$0] ?? [] })
        }
    }

    /// Whether `book`, or another edition of it, is playing, finished or in `offered`: whoever answers, it is not
    /// offered.
    func isClosed(_ book: ShelfBook, offered: Set<String>) -> Bool {
        isDone(book, offered: offered) || isClosed(book.identity, offered: offered)
    }

    func isClosed(_ book: BookIdentity, offered: Set<String>) -> Bool {
        gone.contains { Self.isNamed(book, $0) }
            || books.contains { isDone($0, offered: offered) && Self.isNamed(book, $0.identity) }
    }

    /// Whether `book` is `done`, or only leaves out what `done` says: its volume, its subtitle or its author. One that
    /// says more is another: "Mistborn, Book 2" after "Mistborn".
    private static func isNamed(_ book: BookIdentity, _ done: BookIdentity) -> Bool {
        switch BookLikeness(done, book) {
        case .same: return true
        case .different: return false
        case .maybe:
            let title = TitleKey.of(book.title)
            return title.words == TitleKey.of(done.title).words && title.volume == nil && title.subtitle.isEmpty
        }
    }

    private func isDone(_ book: ShelfBook, offered: Set<String>) -> Bool {
        book.id == currentID || book.progress == .finished || offered.contains(book.id)
    }

    /// Begun, its series' first, or the one after a volume the listener finished. An unknown place in a
    /// series counts as midway.
    private func isWithinReach(_ book: ShelfBook, in series: [ShelfBook]) -> Bool {
        if book.series.isEmpty { return true }
        if case .underway = book.progress { return true }
        guard let position = book.position else { return false }
        if position <= 1 { return true }
        let before = series.compactMap { volume in volume.position.map { (volume, $0) } }.filter { $0.1 < position }
        guard let last = before.map(\.1).max(), position - last <= 1 else { return false }
        return before.contains { $0.1 == last && $0.0.progress == .finished }
    }

    /// The best of what can be offered: those that hold the most of `keywords`, then those that share the
    /// genres of what was heard. A random nudge as big as two genres, or the same few would always lead a
    /// large library.
    func shortlist(
        matching keywords: [String], offered: Set<String>, limit: Int = shortlistSize,
        nudge: () -> Double = { .random(in: 0..<2) }
    ) -> [ShelfBook] {
        let words = Set(keywords.map(Self.folded).filter { $0.count > 2 })
        let liked = Set(history.flatMap(\.genres).map(Self.folded))
        let finishedAuthors = Set(books.filter { $0.progress == .finished }.compactMap { $0.author?.lowercased() })
        let scored = eligible(offered: offered).map { book -> (book: ShelfBook, score: Double) in
            let text = Self.folded(([book.title, book.blurb] + book.series + book.genres).joined(separator: " "))
            let hits = words.filter(text.contains).count
            let shared = book.genres.filter { liked.contains(Self.folded($0)) }.count
            let known = finishedAuthors.contains(book.author?.lowercased() ?? "") ? 1 : 0
            return (book, Double(hits * 3 + shared + known) + nudge())
        }
        return scored.sorted { $0.score > $1.score }.prefix(limit).map(\.book)
    }

    private static func folded(_ text: String) -> String {
        text.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: nil)
    }
}

extension ShelfBook {
    var identity: BookIdentity { BookIdentity(title: title, author: author, duration: duration) }

    /// "the expanse, 2". The place is the first series'; alone, it would be nothing.
    var placeInSeries: String? {
        guard let name = series.first else { return nil }
        guard let position else { return name }
        return "\(name), \(position.formatted(.number.locale(Locale(identifier: "en_US_POSIX")).grouping(.never)))"
    }

    /// `series`: the name of the series Collection that holds it. `isFinished`: its server says so, which the Library
    /// only hears of when the audiobook is opened.
    init(_ audiobook: AudiobookModel, series: String?, isFinished: Bool = false) {
        id = audiobook.id.uuidString
        title = audiobook.title ?? ""
        author = audiobook.author
        duration = audiobook.duration
        let link = audiobook.hardcover
        // The one the place is about first: a server's Collection may be of another.
        let placed = link?.seriesPosition == nil ? nil : link?.seriesName
        let names = [placed, series ?? link?.seriesName].compactMap { $0?.lowercased() }
        self.series = names.first == names.last ? Array(names.prefix(1)) : names
        position = link?.seriesPosition
        genres = audiobook.hardcover?.genres ?? []
        blurb = audiobook.hardcover?.summary ?? ""
        let left = audiobook.duration - audiobook.currentPosition
        // Stopped in the closing credits, it is not marked finished, and is no next audiobook either.
        let isHeard = audiobook.currentPosition > 0 && audiobook.duration > 0 && left <= min(300, audiobook.duration / 10)
        progress = if isFinished || audiobook.isFinished || isHeard {
            .finished
        } else if audiobook.currentPosition > 0 {
            .underway(audiobook.currentPosition / max(audiobook.duration, 1))
        } else {
            .notStarted
        }
        isListened = isFinished || audiobook.isFinished || audiobook.currentPosition >= 30 * 60
        lastPlayed = audiobook.lastPlayed
    }

    init(_ item: AudiobookShelfAPI.Item, isFinished: Bool = false) {
        let metadata = item.media.metadata
        let names = Self.placedFirst(metadata.seriesName ?? metadata.series?.name ?? "")
        id = item.id
        title = item.title
        author = item.author
        duration = item.media.duration ?? 0
        // Fetched through one of its series, it says its place in that one apart.
        if let name = metadata.series?.name?.lowercased(), let place = metadata.series?.sequence.flatMap(Double.init) {
            series = [name] + Self.seriesNames(names).filter { $0 != name }
            position = place
        } else {
            series = Self.seriesNames(names)
            position = Self.firstPosition(names)
        }
        genres = metadata.genres ?? []
        blurb = metadata.description ?? ""
        if isFinished { (progress, isListened) = (.finished, true) }
    }

    /// "The Expanse #2, Other #5": "the expanse" and "other".
    static func seriesNames(_ list: String) -> [String] {
        list.split(separator: ",").compactMap {
            let name = $0.replacing(/\s*#[\d.]+\s*$/, with: "").trimmingCharacters(in: .whitespaces).lowercased()
            return name.isEmpty ? nil : name
        }
    }

    /// "Universe, The Expanse #2": the series that says the place first, since `position` is about it.
    static func placedFirst(_ list: String) -> String {
        let parts = list.split(separator: ",")
        guard let index = parts.firstIndex(where: { firstPosition(String($0)) != nil }), index > 0 else { return list }
        return ([parts[index]] + parts[..<index] + parts[(index + 1)...]).joined(separator: ",")
    }

    /// "The Expanse #2, Other #5": 2.
    static func firstPosition(_ list: String) -> Double? {
        list.firstMatch(of: /#(?<number>\d+(?:\.\d+)?)/).flatMap { Double($0.output.number) }
    }
}

extension LibrarianShelf {
    /// As things are now: what can be played from here, on this device or from a shown server.
    @MainActor
    static func current() -> LibrarianShelf {
        let library = AudiobookManager.shared
        let service = AudiobookShelfService.shared
        let catalog = AudiobookShelfCatalog.shared
        let series = library.collections.filter { $0.isSeries || catalog.seriesByCollection[$0.id] != nil }
        let seriesOf = Dictionary(series.flatMap { collection in collection.bookIDs.map { ($0, collection.name) } }) { first, _ in first }
        let books = library.audiobooks
            // One heard says something about the listener wherever its audio is.
            .filter { $0.currentPosition > 0 || $0.isFinished || library.isOnDevice($0) || service.canStream($0) }
            .map { book in
                let isFinished = service.itemID(for: book).map(service.isFinished) ?? false
                return ShelfBook(book, series: seriesOf[book.id], isFinished: isFinished)
            }
        let items = catalog.unjoined(linked: service.libraryBooks)
            .map { ShelfBook($0, isFinished: service.isFinished($0.id)) }
        let current = GlobalAudioManager.shared.currentAudiobook
        return LibrarianShelf(
            books: books + items, currentID: current?.id.uuidString,
            gone: gone(from: ReadingStatistics.shared.sessions, library: Set(library.audiobooks.map(\.id))),
            upNext: PlayQueue.shared.books(in: library.audiobooks, after: current).compactMap(\.title),
            collections: currentCollections()
        )
    }

    /// The listening log keeps a Finish after its audiobook is deleted.
    static func gone(from log: [ListeningSessionModel], library: Set<UUID>) -> [BookIdentity] {
        log.filter { $0.finishedBook && !library.contains($0.bookID) }
            .map { BookIdentity(title: $0.title, author: $0.author) }
    }
}
