import AudiobookShelfClient
import Foundation
import LibraryModels
import Observation
import SwiftData

/// Want to Read: the books the listener wants and does not have, and those that just came.
///
/// The records are `WantedBookModel`; nothing outside this type touches them.
@MainActor
@Observable
final class WantedBooks {
    static let shared = WantedBooks()

    /// Newest first. One that may have come stays until the listener says so, and so does one that came to a server
    /// and is not there any more, or not for now: there is nothing to present.
    var books: [WantedBook] {
        let lost = (arrivals + seen).filter { $0.isSure && !isHere($0.place) }.map(\.wanted)
        return lost.isEmpty ? waiting : (waiting + lost).sorted { $0.addedAt > $1.addedAt }
    }

    private var waiting: [WantedBook] = []
    /// What came and has not been seen, oldest first.
    private(set) var arrivals: [WantedArrival] = []
    /// See `WantedBookModel.isSeen`.
    private var seen: [WantedArrival] = []

    @ObservationIgnored let store: SwiftDataController
    @ObservationIgnored let defaults: UserDefaults
    /// Whether what came can be shown.
    @ObservationIgnored var isHere: @MainActor (WantedArrival.Place) -> Bool = { place in
        // iCloud can bring the news before the audiobook, and a server's audiobooks take a moment at launch.
        guard case .server(let id) = place, !AudiobookShelfCatalog.shared.isStarting else { return true }
        return AudiobookShelfService.shared.libraryBooks[id] != nil || AudiobookShelfCatalog.shared.has(item: id)
    }
    /// Hardcover was asked about these since the app opened; see `+Hardcover`.
    @ObservationIgnored var asked: Set<UUID> = []
    @ObservationIgnored var syncing: Task<Void, Never>?
    /// When the list was last brought in line with Hardcover's; nil until it has been.
    var lastSync: Date?

    init(store: SwiftDataController = .shared, defaults: UserDefaults = .standard) {
        self.store = store
        self.defaults = defaults
    }

    var context: ModelContext? { store.isLoaded ? store.context : nil }

    func records() -> [WantedBookModel] {
        (try? context?.fetch(FetchDescriptor<WantedBookModel>(sortBy: [SortDescriptor(\.addedAt, order: .reverse)]))) ?? []
    }

    func record(_ id: UUID) -> WantedBookModel? {
        var descriptor = FetchDescriptor<WantedBookModel>(predicate: #Predicate { $0.id == id })
        descriptor.fetchLimit = 1
        return try? context?.fetch(descriptor).first
    }

    // MARK: - Reading

    /// Reads the records again: after each library fetch, and after another device's changes.
    func reload() {
        guard context != nil else { return }
        fold()
        publish()
    }

    /// Two devices can each make a record of one book. Every device keeps the same one, the oldest.
    private func fold() {
        var kept = BookIndex<WantedBookModel>()
        var isChanged = false
        for record in records().sorted(by: { ($0.addedAt, $0.id.uuidString) < ($1.addedAt, $1.id.uuidString) }) {
            let identity = WantedBook(record).identity
            guard let twin = kept.near(identity).first(where: { BookLikeness(WantedBook($0).identity, identity) == .same })
            else {
                kept.insert(record, as: identity)
                continue
            }
            twin.reason = twin.reason ?? record.reason
            twin.coverURL = twin.coverURL ?? record.coverURL
            twin.hardcoverID = twin.hardcoverID ?? record.hardcoverID
            twin.hardcoverRowID = twin.hardcoverRowID ?? record.hardcoverRowID
            // What the listener answered on either device holds.
            twin.declinedIDs += record.declinedIDs.filter { !twin.declinedIDs.contains($0) }
            if record.isArrivalSure, !twin.isArrivalSure || (record.isSeen && !twin.isSeen) {
                (twin.arrivedBookID, twin.arrivedItemID) = (record.arrivedBookID, record.arrivedItemID)
                (twin.arrivedAt, twin.isArrivalSure) = (record.arrivedAt, true)
            }
            // Again, for the Hardcover id it may just have got.
            kept.insert(twin, as: WantedBook(twin).identity)
            context?.delete(record)
            isChanged = true
        }
        if isChanged { store.save() }
    }

    func publish() {
        let records = records()
        let next = records.filter { !$0.isArrivalSure }.map(WantedBook.init)
        if next != waiting { waiting = next }
        let came = records
            .filter { $0.arrivedAt != nil }
            .sorted { ($0.arrivedAt ?? .distantPast) < ($1.arrivedAt ?? .distantPast) }
            .compactMap(Self.arrival)
        if came != arrivals { arrivals = came }
        let known = records.filter(\.isSeen).compactMap(Self.arrival)
        if known != seen { seen = known }
    }

    private static func arrival(_ record: WantedBookModel) -> WantedArrival? {
        let place: WantedArrival.Place
        if let id = record.arrivedBookID {
            place = .library(id)
        } else if let id = record.arrivedItemID {
            place = .server(id)
        } else {
            return nil
        }
        return WantedArrival(wanted: WantedBook(record), place: place, isSure: record.isArrivalSure)
    }

    /// The one of the list that is this book.
    func wanted(_ book: BookIdentity) -> WantedBook? {
        books.first { BookLikeness($0.identity, book) == .same }
    }

    // MARK: - Writing

    /// Adds a book, unless it is already there. Returns the one on the list.
    @discardableResult
    func add(_ book: WantedBook) -> WantedBook {
        if let present = wanted(book.identity) { return present }
        guard let context else { return book }
        // One that came and was seen is wanted anew.
        for record in records() where record.isSeen && BookLikeness(WantedBook(record).identity, book.identity) == .same {
            context.delete(record)
        }
        context.insert(WantedBookModel(book))
        store.save()
        publish()
        Task { await shelve(book.id) }
        return book
    }

    /// The listener no longer wants it. It goes from Hardcover's shelf too, or it would come back.
    func remove(_ id: UUID) {
        guard let record = record(id) else { return }
        if let row = record.hardcoverRowID, let book = record.hardcoverID {
            Self.leaving[String(book)] = row
            Task { await leaveShelf() }
        }
        delete(record)
    }

    func delete(_ record: WantedBookModel) {
        context?.delete(record)
        store.save()
        publish()
    }

    // MARK: - Arrivals

    /// Looks for each wanted book in the Library and on the shown servers.
    ///
    /// Only what came after the listener wanted the book is news. One that was there already leaves the
    /// list without a word, and one that merely looks like it is not asked about.
    func look(in library: [AudiobookModel], on server: [AudiobookShelfAPI.Item]) {
        // One that came to a server and left it is looked for again: it may be in the Library by now.
        let waiting = records().filter { record in Self.arrival(record).map { !isHere($0.place) } ?? true }
        guard !waiting.isEmpty else { return }
        // The Library first: an audiobook that is in both plays from here.
        let candidates = BookIndex(library.map(Candidate.init) + server.map(Candidate.init), by: \.identity)
        var isChanged = false
        for record in waiting {
            let wanted = WantedBook(record)
            guard let (candidate, isSure) = Self.find(
                wanted, declined: record.declinedIDs, among: candidates.near(wanted.identity)
            ) else { continue }
            if candidate.isNews(for: wanted) {
                settle(record, at: candidate.place, isSure: isSure)
            } else {
                if let audiobook = candidate.audiobook { link(audiobook, from: record) }
                context?.delete(record)
            }
            isChanged = true
        }
        guard isChanged else { return }
        store.save()
        publish()
    }

    /// Something that could be a wanted book.
    struct Candidate {
        let place: WantedArrival.Place
        let identity: BookIdentity
        let addedAt: Date
        var audiobook: AudiobookModel?

        init(_ audiobook: AudiobookModel) {
            place = .library(audiobook.id)
            identity = BookIdentity(audiobook)
            addedAt = audiobook.dateAdded
            self.audiobook = audiobook
        }

        init(_ item: AudiobookShelfAPI.Item) {
            place = .server(item.id)
            identity = BookIdentity(item)
            addedAt = item.dateAdded
        }

        /// Hardcover says the day only, and linking an audiobook puts it on the shelf that same day.
        func isNews(for wanted: WantedBook) -> Bool {
            addedAt > wanted.addedAt.addingTimeInterval(wanted.source == .hardcover ? 24 * 3600 : 0)
        }
    }

    /// The one itself wherever it is, else the first that could be it.
    static func find(
        _ wanted: WantedBook, declined: [String], among candidates: [Candidate]
    ) -> (candidate: Candidate, isSure: Bool)? {
        var doubt: Candidate?
        for candidate in candidates where !declined.contains(candidate.place.id) {
            switch BookLikeness(wanted.identity, candidate.identity) {
            case .same: return (candidate, true)
            case .maybe: if doubt == nil, candidate.isNews(for: wanted) { doubt = candidate }
            case .different: break
            }
        }
        return doubt.map { ($0, false) }
    }

    private func settle(_ record: WantedBookModel, at place: WantedArrival.Place, isSure: Bool) {
        switch place {
        case .library(let id):
            record.arrivedBookID = id
            record.arrivedItemID = nil
        case .server(let id):
            record.arrivedBookID = nil
            record.arrivedItemID = id
        }
        record.arrivedAt = Date()
        record.isArrivalSure = isSure
    }

    private func unsettle(_ record: WantedBookModel) {
        record.arrivedBookID = nil
        record.arrivedItemID = nil
        record.arrivedAt = nil
        record.isArrivalSure = false
    }

    /// The listener imported files for this very book: nothing to ask, unless they picked several books
    /// and none of them looks like it.
    func arrived(_ id: UUID, among audiobooks: [AudiobookModel]) {
        guard let record = record(id) else { return }
        let match = Self.find(WantedBook(record), declined: [], among: audiobooks.map(Candidate.init))?.candidate.audiobook
        guard let audiobook = match ?? (audiobooks.count == 1 ? audiobooks[0] : nil) else { return }
        settle(record, at: .library(audiobook.id), isSure: true)
        store.save()
        publish()
    }

    /// "Yes, that's it".
    func confirm(_ arrival: WantedArrival) {
        guard let record = record(arrival.id) else { return }
        record.isArrivalSure = true
        store.save()
        publish()
    }

    /// "No, another one": the book stays wanted, and this audiobook is never proposed for it again.
    func decline(_ arrival: WantedArrival) {
        guard let record = record(arrival.id) else { return }
        record.declinedIDs.append(arrival.place.id)
        unsettle(record)
        store.save()
        publish()
    }

    func undoDecline(_ arrival: WantedArrival) {
        guard let record = record(arrival.id) else { return }
        record.declinedIDs.removeAll { $0 == arrival.place.id }
        settle(record, at: arrival.place, isSure: false)
        store.save()
        publish()
    }

    /// Seen. The audiobook takes over what Hardcover knew of the wanted book.
    func dismiss(_ arrival: WantedArrival, as audiobook: AudiobookModel?) {
        guard let record = record(arrival.id) else { return }
        if let audiobook { link(audiobook, from: record) }
        // Hardcover's shelf still has it: without the record, the next sync would bring the book back,
        // to be asked about again.
        guard record.hardcoverRowID != nil else { return delete(record) }
        record.arrivedAt = nil
        record.isArrivalSure = true
        store.save()
        publish()
    }

    /// Takes a dismissal back.
    func restore(_ arrival: WantedArrival) {
        guard let context else { return }
        let kept = record(arrival.id)
        let record = kept ?? WantedBookModel(arrival.wanted)
        if kept == nil { context.insert(record) }
        settle(record, at: arrival.place, isSure: arrival.isSure)
        store.save()
        publish()
    }

    // MARK: - Library changes

    /// The audiobook is gone: so is the news of its arrival, while a book it only might have been is still
    /// wanted. The caller saves.
    func forgetArrival(as audiobookID: UUID) {
        for record in records() where record.arrivedBookID == audiobookID {
            if record.isArrivalSure { context?.delete(record) } else { unsettle(record) }
        }
    }

    /// Merged into another audiobook, which is the one to present. The caller saves.
    func moveArrivals(from sources: Set<UUID>, to merged: UUID) {
        for record in records() {
            if let id = record.arrivedBookID, sources.contains(id) { record.arrivedBookID = merged }
        }
    }
}

extension WantedBookModel {
    /// It came and the listener knows, so it shows nowhere. The record stays while the book is on Hardcover's
    /// shelf, and goes when a sync finds it gone from there. Told by what arrived having no date: a field of its
    /// own would be one more to give iCloud.
    var isSeen: Bool { isArrivalSure && arrivedAt == nil }
}

extension WantedArrival.Place {
    /// As `WantedBookModel.declinedIDs` holds it.
    var id: String {
        switch self {
        case .library(let id): id.uuidString
        case .server(let id): id
        }
    }
}
