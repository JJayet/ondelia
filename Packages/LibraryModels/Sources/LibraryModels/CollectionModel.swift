import Foundation
import SwiftData

/// A named shelf of books. Hardcover series become one automatically (`hardcoverSeriesID` set);
/// the rest are made by hand. A book can sit in any number of them.
///
/// Membership is an ordered list of book ids rather than a relationship: the order is the
/// collection's own (reading order for a series, and later whatever the listener drags it to),
/// and a deleted book simply stops resolving. CloudKit-compatible: defaults on everything.
@Model
public final class CollectionModel {
    public var id: UUID = UUID()
    public var name: String = ""
    public var hardcoverSeriesID: Int?
    public var bookIDs: [UUID] = []
    public var dateCreated: Date = Date()
    /// `CollectionSort` raw value. Manual means `bookIDs` order, which the listener can drag.
    public var sortRaw: Int = 0
    /// When a book in this collection plays to its end, the next unfinished one starts.
    public var autoContinue: Bool = false

    public init(
        id: UUID = UUID(),
        name: String,
        hardcoverSeriesID: Int? = nil,
        bookIDs: [UUID] = [],
        dateCreated: Date = Date(),
        sort: CollectionSort = .manual
    ) {
        self.id = id
        self.name = name
        self.hardcoverSeriesID = hardcoverSeriesID
        self.bookIDs = bookIDs
        self.dateCreated = dateCreated
        self.sortRaw = sort.rawValue
    }

    public var isSeries: Bool { hardcoverSeriesID != nil }

    public var sort: CollectionSort {
        get { CollectionSort(rawValue: sortRaw) ?? .manual }
        set { sortRaw = newValue.rawValue }
    }
}

/// How a collection orders its books. Stored as an Int so adding a case never touches the store.
public enum CollectionSort: Int, CaseIterable, Sendable {
    case manual = 0
    case seriesPosition = 1
    case title = 2
    case author = 3
    case dateAdded = 4
    case releaseDate = 5
}
