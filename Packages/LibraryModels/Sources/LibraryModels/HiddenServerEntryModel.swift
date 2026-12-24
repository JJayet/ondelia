import Foundation
import SwiftData

/// A server audiobook, server series, server collection or author the listener chose not to see.
///
/// Synced, so hiding on one device hides on all. Two devices hiding the same entry make two
/// records; showing it again deletes every match. CloudKit-compatible: defaults on all.
@Model
public final class HiddenServerEntryModel {
    public enum Kind: String, CaseIterable, Sendable {
        case book, series, collection, author
    }

    public var serverID: String = ""
    /// A `Kind` raw value: SwiftData with CloudKit stores plain values best.
    public var kind: String = ""
    /// The AudiobookShelf id of the book, series, collection or author.
    public var entityID: String = ""
    /// Shown in Settings without fetching the server.
    public var name: String = ""
    public var hiddenAt: Date = Date()

    public init(serverID: String, kind: Kind, entityID: String, name: String) {
        self.serverID = serverID
        self.kind = kind.rawValue
        self.entityID = entityID
        self.name = name
    }
}
