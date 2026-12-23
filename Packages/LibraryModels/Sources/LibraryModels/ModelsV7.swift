import Foundation
import SwiftData

/// The model classes exactly as schema versions 1 to 7 wrote them to disk.
///
/// Frozen: a store on a listener's device is recognised by the hash of these properties, so any
/// change here leaves the libraries of released versions unreadable. `SchemaMigrationTests` holds
/// the hashes. The classes the app uses are the top-level ones, which are free to change: freeze
/// a copy like this one of whatever the last release shipped, then add a version.
public enum ModelsV7 {
    @Model
    public final class AudiobookModel {
        public var id: UUID = UUID()
        public var title: String?
        public var author: String?
        public var narrator: String?
        public var fileURL: String?
        public var duration: Double = 0
        public var currentPosition: Double = 0
        public var isFinished: Bool = false
        @Attribute(.externalStorage) public var coverImageData: Data?
        public var dateAdded: Date = Date()
        public var lastPlayed: Date = Date.distantPast
        public var playbackSpeed: Double?
        public var positionUpdatedAt: Date?
        public var hardcover: HardcoverLink?
        @Relationship(deleteRule: .cascade, originalName: "bookmarks", inverse: \BookmarkModel.audiobook)
        public var storedBookmarks: [BookmarkModel]? = []
        @Relationship(deleteRule: .cascade, originalName: "chapters", inverse: \ChapterModel.audiobook)
        public var storedChapters: [ChapterModel]? = []
        @Relationship(deleteRule: .cascade, originalName: "transcriptions", inverse: \ChapterTranscriptionModel.audiobook)
        public var storedTranscriptions: [ChapterTranscriptionModel]? = []

        public init() {}
    }

    @Model
    public final class BookmarkModel {
        public var id: UUID = UUID()
        public var title: String?
        public var note: String?
        public var timestamp: Double = 0
        public var dateCreated: Date?
        public var audiobook: AudiobookModel?

        public init() {}
    }

    @Model
    public final class ChapterModel {
        public var id: UUID = UUID()
        public var title: String?
        public var chapterNumber: Int16 = 0
        public var startTime: Double = 0
        public var endTime: Double = 0
        public var audiobook: AudiobookModel?

        public init() {}
    }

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

        public init() {}
    }

    @Model
    public final class CollectionModel {
        public var id: UUID = UUID()
        public var name: String = ""
        public var hardcoverSeriesID: Int?
        public var bookIDs: [UUID] = []
        public var dateCreated: Date = Date()
        public var sortRaw: Int = 0
        public var autoContinue: Bool = false

        public init() {}
    }

    @Model
    public final class ListeningSessionModel {
        public var id: UUID = UUID()
        public var bookID: UUID = UUID()
        public var title: String = ""
        public var author: String?
        public var narrator: String?
        public var genres: [String] = []
        public var startedAt: Date = Date()
        public var seconds: Double = 0
        public var finishedBook: Bool = false

        public init() {}
    }

    @Model
    public final class TranscriptWindowModel {
        public var id: UUID = UUID()
        public var audiobookID: UUID = UUID()
        public var trackIndex: Int16 = 0
        public var windowStart: Double = 0
        public var windowEnd: Double = 0
        public var text: String = ""
        public var language: String?
        public var engine: String?
        public var segmentsData: Data?
        public var dateCreated: Date = Date()

        public init() {}
    }

    @Model
    public final class AudiobookShelfLinkModel {
        public var audiobookID: UUID = UUID()
        public var itemID: String = ""

        public init() {}
    }

    @Model
    public final class HardcoverClosedReadModel {
        public var audiobookID: UUID = UUID()
        public var readID: Int = 0

        public init() {}
    }

    @Model
    public final class AudiobookShelfItemServerModel {
        public var itemID: String = ""
        public var serverID: String = ""

        public init() {}
    }

    @Model
    public final class HiddenServerEntryModel {
        public var serverID: String = ""
        public var kind: String = ""
        public var entityID: String = ""
        public var name: String = ""
        public var hiddenAt: Date = Date()

        public init() {}
    }

    @Model
    public final class CreditsSpanModel {
        public var id: UUID = UUID()
        public var audiobookID: UUID = UUID()
        public var start: Double = 0
        public var end: Double = 0
        public var kind: String = ""
        public var source: String = ""
        public var confidence: Double = 1
        public var isDismissed: Bool = false
        public var detectorVersion: Int = 0
        public var dateCreated: Date = Date()

        public init() {}
    }

    @Model
    public final class CreditsScanModel {
        public var audiobookID: UUID = UUID()
        public var detectorVersion: Int = 0
        public var language: String?
        public var scannedAt: Date = Date()

        public init() {}
    }

    public struct HardcoverLink: Codable, Sendable {
        public enum Status: Int, Codable, Sendable {
            case local = 0
            case wantToRead = 1
            case reading = 2
            case read = 3
        }

        public let id: Int
        public var title: String
        public var author: String
        public var artworkURL: URL?
        public var status: Status
        public var userBookID: Int?
        public var editionID: Int?
        public var editionChecked: Bool?
        public var readID: Int?
        public var seriesID: Int?
        public var seriesName: String?
        public var seriesPosition: Double?
        public var summary: String?
        public var genres: [String]?
        public var moods: [String]?
        public var contentWarnings: [String]?
        public var releaseDate: Date?
        public var releaseDateChecked: Bool?
        public var detailsChecked: Bool?
        public var seriesChecked: Bool?

        public init(id: Int, title: String, author: String, status: Status, seriesPosition: Double? = nil) {
            self.id = id
            self.title = title
            self.author = author
            self.status = status
            self.seriesPosition = seriesPosition
        }
    }
}
