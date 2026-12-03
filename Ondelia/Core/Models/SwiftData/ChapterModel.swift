import Foundation
import SwiftData

@Model
final class ChapterModel {
    var id: UUID = UUID()
    var title: String?
    var chapterNumber: Int16 = 0
    var startTime: Double = 0
    var endTime: Double = 0
    
    var audiobook: AudiobookModel?
    
    init(
        id: UUID = UUID(),
        title: String? = nil,
        chapterNumber: Int16 = 0,
        startTime: Double = 0.0,
        endTime: Double = 0.0
    ) {
        self.id = id
        self.title = title
        self.chapterNumber = chapterNumber
        self.startTime = startTime
        self.endTime = endTime
    }
}

extension [ChapterModel] {
    /// The span of the chapter around `time` (the first one before it starts), or nil when
    /// there is none with a length. Expects the chapters sorted by start time.
    func span(at time: TimeInterval) -> ClosedRange<TimeInterval>? {
        guard let chapter = last(where: { $0.startTime <= time }) ?? first,
              chapter.endTime > chapter.startTime
        else { return nil }
        return chapter.startTime...chapter.endTime
    }
}