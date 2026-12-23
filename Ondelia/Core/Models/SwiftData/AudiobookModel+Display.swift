import Foundation
import LibraryModels

extension AudiobookModel {
    /// Fallback shown when an audiobook has no title.
    static let unknownTitle = NSLocalizedString("Unknown Title", comment: "Default audiobook title")
    /// Fallback shown when an audiobook has no author.
    static let unknownAuthor = NSLocalizedString("Unknown Author", comment: "Default audiobook author")

    /// Stored by imports up to 1.50 for a file without an author, in English for everyone. Read
    /// as no author, and cleared from the library when it is read (`AudiobookManager.readLibrary`).
    static let legacyUnknownAuthor = "Unknown Author"
}
