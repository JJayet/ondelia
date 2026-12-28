import Foundation
import LibraryModels

/// An import waiting for its turn.
struct ImportRequest: Sendable {
    typealias ImportedHandler = @MainActor ([AudiobookModel]) -> Void
    /// Told the inputs that did not import, or not whole, so a caller holding the only copy of
    /// one can keep it.
    typealias Completion = @Sendable (_ failed: [FailedImport]) -> Void

    let urls: [URL]
    /// The import is one book, as a server download is: its parts are merged without offering to.
    var mergesWithoutAsking = false
    /// Called once the files are in the library or refused, before any merge offer.
    var completion: Completion?
    /// Called with the books the import ended with, once its merge offer has been answered.
    var onImported: ImportedHandler?
}

/// What the running import has come to. The next one starts with a fresh one.
struct ImportRun {
    /// Every audiobook it ended with, made or found: what a merge would merge.
    var books: [AudiobookModel] = []
    /// Those of `books` the library did not have before.
    var added: Set<UUID> = []
    /// What went wrong with the input being imported.
    var failures: [ImportError] = []
    /// Name to suggest for the merge, set when the books clearly came from one folder.
    var mergeTitle: String?
}

/// How far an import or a merge is, for the Library to show.
struct ImportProgress: Equatable {
    var fileName: String?
    var completed = 0
    var total: Int
    /// The share of the current file copied; nil outside the copy, which is the only step long
    /// enough to measure.
    var copied: Double?
}

/// Offers to merge the audiobooks a single import produced into one book with chapters.
/// Raised *after* everything is imported, so ignoring it costs nothing: the books are already
/// in the library and `mergeAudiobooks` stays available from the library itself.
struct MergePrompt: Identifiable {
    let id: UUID
    let suggestedTitle: String
    let bookCount: Int
    /// `true` merges the batch into one audiobook, `false` leaves the books separate.
    let respond: @MainActor (Bool) -> Void

    var message: String {
        String(
            format: NSLocalizedString(
                "Imported %d audio files from '%@'. Merge them into one audiobook with chapters?",
                comment: "Merge offer alert message"
            ),
            bookCount,
            suggestedTitle
        )
    }
}
