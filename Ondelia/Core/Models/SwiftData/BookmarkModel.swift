import Foundation
import SwiftData

@Model
final class BookmarkModel {
    var id: UUID = UUID()
    var title: String?
    var note: String?
    var timestamp: Double = 0
    var dateCreated: Date?
    
    var audiobook: AudiobookModel?
    
    init(
        id: UUID = UUID(),
        title: String? = nil,
        note: String? = nil,
        timestamp: Double = 0.0,
        dateCreated: Date? = nil
    ) {
        self.id = id
        self.title = title
        self.note = note
        self.timestamp = timestamp
        self.dateCreated = dateCreated
    }

    var displayTitle: String {
        guard let title, !title.isEmpty else { return Self.defaultTitle(at: timestamp) }
        return title
    }

    /// "Bookmark at 1:02:03", for one the listener did not name.
    static func defaultTitle(at time: TimeInterval) -> String {
        String(format: NSLocalizedString("Bookmark at %@", comment: "Default bookmark title with time"), time.clockFormatted)
    }
}