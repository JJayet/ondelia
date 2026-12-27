import Foundation
import SwiftData

/// A book the listener wants and does not have yet, and why they wanted it.
///
/// It leaves Want to Read by arriving: `arrivedBookID` or `arrivedItemID` then names what it became,
/// and the record stays until the listener has seen it, so every device presents the arrival or none
/// does. After that it stays, without `arrivedAt`, for as long as the book is on their Hardcover shelf.
/// Two devices can each make a record for one book; `WantedBooks` folds them.
/// CloudKit-compatible: defaults on all.
@Model
public final class WantedBookModel {
    /// Where the idea came from.
    public enum Source: String, CaseIterable, Sendable {
        case librarian, tidbits, hardcover
        /// A volume missing from a collection.
        case collection
    }

    public var id: UUID = UUID()
    public var title: String = ""
    public var author: String?
    /// In seconds; 0 when nobody said.
    public var duration: Double = 0
    public var coverURL: String?
    /// Why the listener wanted it, in the words they read then.
    public var reason: String?
    /// A `Source` raw value: SwiftData with CloudKit stores plain values best.
    public var source: String = ""
    public var addedAt: Date = Date()
    public var hardcoverID: Int?
    /// Its row on the listener's Hardcover shelf.
    public var hardcoverRowID: Int?

    /// The Library audiobook it arrived as.
    public var arrivedBookID: UUID?
    /// The server audiobook it arrived as, while that has not joined the Library.
    public var arrivedItemID: String?
    public var arrivedAt: Date?
    /// Whether it is the one. Otherwise the listener is asked, and it stays in Want to Read until then.
    public var isArrivalSure: Bool = false
    /// The audiobooks the listener said are not it, by Library id or server item id.
    public var declinedIDs: [String] = []

    public init(
        id: UUID = UUID(),
        title: String,
        author: String? = nil,
        duration: Double = 0,
        coverURL: String? = nil,
        reason: String? = nil,
        source: Source,
        addedAt: Date = Date(),
        hardcoverID: Int? = nil,
        hardcoverRowID: Int? = nil
    ) {
        self.id = id
        self.title = title
        self.author = author
        self.duration = duration
        self.coverURL = coverURL
        self.reason = reason
        self.source = source.rawValue
        self.addedAt = addedAt
        self.hardcoverID = hardcoverID
        self.hardcoverRowID = hardcoverRowID
    }
}
