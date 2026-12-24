import Foundation
import SwiftData

@Model
public final class ChapterTranscriptionModel {
    public var id: UUID = UUID()
    public var chapterIndex: Int16 = 0
    public var transcriptionText: String?
    public var language: String?
    public var transcriptionEngine: String?
    public var segmentsData: Data?
    public var dateCreated: Date?
    
    public var audiobook: AudiobookModel?
    
    public init(
        id: UUID = UUID(),
        chapterIndex: Int16 = 0,
        transcriptionText: String? = nil,
        language: String? = nil,
        transcriptionEngine: String? = nil,
        segmentsData: Data? = nil,
        dateCreated: Date? = nil
    ) {
        self.id = id
        self.chapterIndex = chapterIndex
        self.transcriptionText = transcriptionText
        self.language = language
        self.transcriptionEngine = transcriptionEngine
        self.segmentsData = segmentsData
        self.dateCreated = dateCreated
    }
}