import Foundation
import LibraryModels

extension BookmarkModel {
    var displayTitle: String {
        guard let title, !title.isEmpty else { return Self.defaultTitle(at: timestamp) }
        return title
    }

    /// "Bookmark at 1:02:03", for one the listener did not name.
    static func defaultTitle(at time: TimeInterval) -> String {
        String(format: NSLocalizedString("Bookmark at %@", comment: "Default bookmark title with time"), time.clockFormatted)
    }
}
