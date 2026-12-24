import Foundation
import SwiftData

/// One stretch of listening: what played, when it started, and how many wall-clock seconds
/// were spent. Speed is already accounted for — a 12 h book at 2× is six hours of sessions.
///
/// Everything the statistics screen shows is derived from these rows, so the row carries a
/// copy of the book's title, author, narrator and genres rather than a relationship: deleting
/// the book must not delete the hours that went into it. CloudKit-compatible: defaults on all.
@Model
public final class ListeningSessionModel {
    #Index<ListeningSessionModel>([\.bookID], [\.startedAt])

    public var id: UUID = UUID()
    public var bookID: UUID = UUID()
    public var title: String = ""
    public var author: String?
    public var narrator: String?
    public var genres: [String] = []
    public var startedAt: Date = Date()
    public var seconds: Double = 0
    /// The session during which the book was finished. A book marked finished by hand gets a
    /// zero-second session with this set, so completions survive the book's deletion too.
    public var finishedBook: Bool = false
    /// Where in the audiobook the session began, and how far it got. Nil for sessions logged
    /// before this was kept, or by a device on an earlier version.
    public var startPosition: Double?
    public var endPosition: Double?

    public init(book: AudiobookModel, startedAt: Date = Date(), seconds: Double = 0, finishedBook: Bool = false) {
        self.bookID = book.id
        self.title = book.title ?? ""
        self.author = book.author
        self.narrator = book.narrator
        self.genres = book.hardcover?.genres ?? []
        self.startedAt = startedAt
        self.seconds = seconds
        self.finishedBook = finishedBook
    }
}
