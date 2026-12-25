import Foundation
import LibraryModels

// MARK: - In step with the shelf of the same name on Hardcover
extension WantedBooks {
    /// The rows of books removed here that Hardcover has not taken off its shelf yet, by its book id:
    /// without them, a removal made offline would come back with the next sync.
    static var leaving: [String: Int] {
        get { UserDefaults.standard.dictionary(forKey: "wantToRead.leaving") as? [String: Int] ?? [:] }
        set { UserDefaults.standard.set(newValue, forKey: "wantToRead.leaving") }
    }

    /// How long the shelf stays good.
    private static let maxAge: TimeInterval = 15 * 60

    /// Brings the list and the shelf in line, once the Library is read: what it holds is not wanted.
    /// Does nothing without a Hardcover account, nor when it was done lately, unless `force`.
    func syncHardcover(force: Bool = false) async {
        if let syncing { return await syncing.value }
        guard context != nil, HardcoverService.shared.isLinked else { return }
        if !force, let lastSync, Date().timeIntervalSince(lastSync) < Self.maxAge { return }
        let task = Task { await sync() }
        syncing = task
        await task.value
        syncing = nil
    }

    private func sync() async {
        await leaveShelf()
        guard let token = await HardcoverService.shared.validToken() else { return }
        let shelf: [HardcoverAPI.WantedRow]
        do {
            shelf = try await HardcoverAPI.wantToRead(token: token)
        } catch {
            // Nothing changes on a shelf half read.
            Log.hardcover.error("Failed to read the Want to Read shelf: \(error.localizedDescription)")
            return
        }
        lastSync = Date()

        let held = records()
        let library = AudiobookManager.shared.audiobooks.map(BookIdentity.init)
        let server = AudiobookShelfCatalog.shared.unjoined(linked: AudiobookShelfService.shared.libraryBooks)
        let changes = Self.changes(
            shelf: shelf.filter { Self.leaving[String($0.bookID)] == nil },
            held: held.map { Held(id: $0.id, identity: WantedBook($0).identity, row: $0.hardcoverRowID, hasArrived: $0.arrivedAt != nil) },
            library: library + server.map(BookIdentity.init)
        )
        for row in changes.added {
            context?.insert(WantedBookModel(
                title: row.title, author: row.author, coverURL: row.coverURL, source: .hardcover,
                addedAt: row.addedAt ?? Date(), hardcoverID: row.bookID, hardcoverRowID: row.id
            ))
        }
        for record in held {
            if let row = changes.matched[record.id] {
                record.hardcoverID = row.bookID
                record.hardcoverRowID = row.id
                record.coverURL = record.coverURL ?? row.coverURL
            } else if changes.removed.contains(record.id) {
                context?.delete(record)
            }
        }
        store.save()
        publish()
        let unshelved = records().filter { $0.hardcoverRowID == nil && $0.arrivedAt == nil }.map(\.id)
        for id in unshelved { await shelve(id) }
    }

    // MARK: - What a sync changes

    struct Held {
        let id: UUID
        let identity: BookIdentity
        let row: Int?
        let hasArrived: Bool
    }

    struct Changes: Equatable {
        var added: [HardcoverAPI.WantedRow] = []
        /// The row of each book held here that is on the shelf.
        var matched: [UUID: HardcoverAPI.WantedRow] = [:]
        /// Taken off the shelf on Hardcover, or being read.
        var removed: Set<UUID> = []
    }

    /// Pure. A book of the shelf that is in the Library or on a shown server is not wanted any more:
    /// linking an audiobook puts it on that shelf by itself.
    nonisolated static func changes(shelf: [HardcoverAPI.WantedRow], held: [Held], library: [BookIdentity]) -> Changes {
        var changes = Changes()
        for row in shelf {
            let identity = BookIdentity(title: row.title, author: row.author, hardcoverID: row.bookID)
            if let book = held.first(where: { BookLikeness($0.identity, identity) == .same }) {
                changes.matched[book.id] = row
            } else if !library.contains(where: { BookLikeness(identity, $0) == .same }) {
                changes.added.append(row)
            }
        }
        for book in held where book.row != nil && changes.matched[book.id] == nil && !book.hasArrived {
            changes.removed.insert(book.id)
        }
        return changes
    }

    // MARK: - One book

    /// Puts a book added here on the shelf, when Hardcover has it without a doubt. Asked once per launch.
    func shelve(_ id: UUID) async {
        guard !asked.contains(id), let token = await HardcoverService.shared.validToken(),
              let wanted = record(id).map(WantedBook.init) else { return }
        asked.insert(id)
        do {
            var bookID = wanted.hardcoverID
            var cover: URL?
            if bookID == nil {
                let query = [wanted.title, wanted.author].compactMap { $0 }.joined(separator: ", ")
                let hit = try await HardcoverAPI.search(query, perPage: 5, token: token).first {
                    BookLikeness(wanted.identity, BookIdentity(title: $0.title, author: $0.authorNames.joined(separator: ", "))) == .same
                }
                bookID = hit?.id
                cover = hit?.artworkURL
            }
            guard let bookID else { return }
            let shelved = try await HardcoverAPI.shelvedBook(bookID: bookID, token: token)
            var row: Int?
            if let shelved {
                // Read, being read or given up: the reader's own status stays, and there is no row of
                // that shelf to follow.
                row = shelved.isWanted ? shelved.id : nil
            } else {
                row = try await HardcoverAPI.setStatus(bookID: bookID, status: .wantToRead, token: token)
            }
            guard let record = record(id) else {
                // Removed while the request was out.
                if shelved == nil, let row {
                    Self.leaving[String(bookID)] = row
                    await leaveShelf()
                }
                return
            }
            record.hardcoverID = bookID
            record.hardcoverRowID = row
            record.coverURL = record.coverURL ?? cover?.absoluteString
            store.save()
            publish()
        } catch {
            asked.remove(id)
            Log.hardcover.error("Failed to shelve a wanted book: \(error.localizedDescription)")
        }
    }

    /// Takes off the shelf what the listener removed here, unless they have started it since.
    func leaveShelf() async {
        guard !Self.leaving.isEmpty, let token = await HardcoverService.shared.validToken() else { return }
        for (key, row) in Self.leaving {
            guard let bookID = Int(key) else {
                Self.leaving[key] = nil
                continue
            }
            do {
                if let shelved = try await HardcoverAPI.shelvedBook(bookID: bookID, token: token),
                   shelved.id == row, shelved.isWanted {
                    try await HardcoverAPI.removeFromShelf(userBookID: row, token: token)
                }
                Self.leaving[key] = nil
            } catch {
                Log.hardcover.error("Failed to take a book off Want to Read: \(error.localizedDescription)")
            }
        }
    }

    /// The audiobook a wanted book became is the same Hardcover book, unless it has a link of its own.
    func link(_ audiobook: AudiobookModel, from record: WantedBookModel) {
        guard audiobook.hardcover == nil, let id = record.hardcoverID else { return }
        let link = HardcoverLink(
            id: id, title: record.title, author: record.author ?? "",
            artworkURL: record.coverURL.flatMap(URL.init(string:)),
            status: record.hardcoverRowID == nil ? .local : .wantToRead, userBookID: record.hardcoverRowID
        )
        Task { await HardcoverService.shared.link(link, to: audiobook) }
    }
}

// MARK: - Requests
extension HardcoverAPI {
    /// One row of the reader's Want to Read shelf.
    struct WantedRow: Equatable, Sendable {
        let id: Int
        let bookID: Int
        let title: String
        var author: String?
        var coverURL: String?
        var addedAt: Date?
    }

    private struct WantToReadResponse: Decodable {
        let me: [Reader]

        struct Reader: Decodable {
            let userBooks: [Row]
            enum CodingKeys: String, CodingKey { case userBooks = "user_books" }
        }
        struct Row: Decodable {
            let id: Int
            let dateAdded: String?
            let book: Book
            enum CodingKeys: String, CodingKey {
                case id, book
                case dateAdded = "date_added"
            }
        }
        struct Book: Decodable {
            let id: Int
            let title: String
            let image: SearchHit.Artwork?
            let contributions: [Contribution]?
        }
        struct Contribution: Decodable { let author: Author? }
        struct Author: Decodable { let name: String }
    }

    /// The whole shelf, or an error: with a page missing, its books would look removed.
    static func wantToRead(token: String) async throws -> [WantedRow] {
        let pageSize = 100
        var rows: [WantedRow] = []
        while true {
            let response = try await execute(
                query: wantToReadQuery, variables: ["limit": pageSize, "offset": rows.count],
                token: token, as: WantToReadResponse.self
            )
            guard let page = response.me.first?.userBooks else { throw Failure.noData }
            rows += page.map { row in
                WantedRow(
                    id: row.id, bookID: row.book.id, title: row.book.title,
                    author: row.book.contributions?.compactMap(\.author?.name).first,
                    coverURL: row.book.image?.url, addedAt: row.dateAdded.flatMap { releaseDate(from: String($0.prefix(10))) }
                )
            }
            if page.count < pageSize { return rows }
        }
    }
}
