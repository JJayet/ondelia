import AudiobookShelfClient
import Foundation
import LibraryModels

/// A book of Want to Read, as the screens show it: a value, so a record deleted on another device
/// never takes a row with it.
struct WantedBook: Identifiable, Hashable {
    typealias Source = WantedBookModel.Source

    var id = UUID()
    var title: String
    var author: String?
    /// In seconds; 0 when unknown.
    var duration: TimeInterval = 0
    var coverURL: URL?
    var reason: String?
    var source: Source
    var addedAt = Date()
    var hardcoverID: Int?
    /// See `WantedBookModel`: carried for a record taken out to come back whole.
    var hardcoverRowID: Int?
    var declinedIDs: [String] = []

    var identity: BookIdentity {
        BookIdentity(title: title, author: author, duration: duration, hardcoverID: hardcoverID)
    }

    /// "3h 15m". The Librarian's own idea of it is a guess, and says so. Nil when unknown.
    var length: String? {
        guard duration > 0 else { return nil }
        guard source == .librarian else { return duration.hoursMinutesFormatted }
        return String(
            format: NSLocalizedString("about %@", comment: "The length of an audiobook, guessed: \"about 3h\""), duration.hoursMinutesFormatted
        )
    }

    /// "Suggested by the Librarian, on December 12".
    var origin: String {
        let day = addedAt.formatted(.dateTime.day().month(.wide))
        let format = switch source {
        case .librarian: NSLocalizedString("Suggested by the Librarian, %@", comment: "Want to Read: where the idea came from; the argument is a day, as in \"December 12\"")
        case .tidbits: NSLocalizedString("Seen in “About the Book”, %@", comment: "Want to Read: where the idea came from; the argument is a day, as in \"December 12\"")
        case .hardcover: NSLocalizedString("Added on Hardcover, %@", comment: "Want to Read: where the idea came from; the argument is a day, as in \"December 12\"")
        case .collection: NSLocalizedString("Added from a collection, %@", comment: "Want to Read: where the idea came from; the argument is a day, as in \"December 12\"")
        }
        return String(format: format, day)
    }
}

extension WantedBook {
    init(_ record: WantedBookModel) {
        id = record.id
        title = record.title
        author = record.author
        duration = record.duration
        coverURL = record.coverURL.flatMap(URL.init(string:))
        reason = record.reason
        source = Source(rawValue: record.source) ?? .hardcover
        addedAt = record.addedAt
        hardcoverID = record.hardcoverID
        hardcoverRowID = record.hardcoverRowID
        declinedIDs = record.declinedIDs
    }
}

extension WantedBookModel {
    convenience init(_ book: WantedBook) {
        self.init(
            id: book.id, title: book.title, author: book.author, duration: book.duration,
            coverURL: book.coverURL?.absoluteString, reason: book.reason, source: book.source,
            addedAt: book.addedAt, hardcoverID: book.hardcoverID, hardcoverRowID: book.hardcoverRowID
        )
        declinedIDs = book.declinedIDs
    }
}

/// A wanted book that came.
struct WantedArrival: Identifiable, Equatable {
    enum Place: Equatable {
        case library(UUID)
        case server(String)
    }

    let wanted: WantedBook
    let place: Place
    /// Off, the listener is asked, and the book stays in Want to Read until they answer.
    let isSure: Bool
    var id: UUID { wanted.id }
}

extension BookIdentity {
    init(_ audiobook: AudiobookModel) {
        self.init(
            title: audiobook.title ?? "", author: audiobook.author,
            duration: audiobook.duration, hardcoverID: audiobook.hardcover?.id
        )
    }

    init(_ item: AudiobookShelfAPI.Item) {
        self.init(title: item.title, author: item.author, duration: item.media.duration ?? 0)
    }
}
