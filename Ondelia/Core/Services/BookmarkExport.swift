import Foundation
import LibraryModels

/// Bookmarks as plain text, to keep in a note or send to someone.
enum BookmarkExport {
    static func text(for audiobook: AudiobookModel) -> String {
        let heading = [audiobook.title, audiobook.author].compactMap { $0?.isEmpty == false ? $0 : nil }
            .joined(separator: " – ")
        let entries = audiobook.bookmarks.sorted { $0.timestamp < $1.timestamp }.map { entry(for: $0) }
        return ([heading].filter { !$0.isEmpty } + entries).joined(separator: "\n\n")
    }

    /// One alone says which audiobook it is from.
    static func text(for bookmark: BookmarkModel) -> String {
        let source = [bookmark.audiobook?.title, bookmark.audiobook?.author].compactMap { $0?.isEmpty == false ? $0 : nil }
            .joined(separator: " – ")
        return [entry(for: bookmark), source].filter { !$0.isEmpty }.joined(separator: "\n\n")
    }

    private static func entry(for bookmark: BookmarkModel) -> String {
        // The default title already says when.
        let title = bookmark.title.flatMap { $0.isEmpty || $0 == BookmarkModel.defaultTitle(at: bookmark.timestamp) ? nil : $0 }
        let line = [bookmark.timestamp.clockFormatted, title].compactMap { $0 }.joined(separator: "  ")
        return [line, bookmark.note].compactMap { $0?.isEmpty == false ? $0 : nil }.joined(separator: "\n")
    }
}
