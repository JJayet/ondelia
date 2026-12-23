import Foundation
import SwiftData

@Model
public final class BookmarkModel {
    public var id: UUID = UUID()
    public var title: String?
    public var note: String?
    public var timestamp: Double = 0
    public var dateCreated: Date?
    
    public var audiobook: AudiobookModel?
    
    public init(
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
}
