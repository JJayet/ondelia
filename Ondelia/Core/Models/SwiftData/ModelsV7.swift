import Foundation
import SwiftData

/// The model classes exactly as schema versions 1 to 7 wrote them to disk.
///
/// Frozen: a store on a listener's device is recognised by the hash of these properties, so any
/// change here leaves the libraries of released versions unreadable. `SchemaMigrationTests` holds
/// the hashes. The classes the app uses are the top-level ones, which are free to change: freeze
/// a copy like this one of whatever the last release shipped, then add a version.
enum ModelsV7 {
    @Model
    final class AudiobookModel {
        var id: UUID = UUID()
        var title: String?
        var author: String?
        var narrator: String?
        var fileURL: String?
        var duration: Double = 0
        var currentPosition: Double = 0
        var isFinished: Bool = false
        @Attribute(.externalStorage) var coverImageData: Data?
        var dateAdded: Date = Date()
        var lastPlayed: Date = Date.distantPast
        var playbackSpeed: Double?
        var positionUpdatedAt: Date?
        var hardcover: HardcoverLink?
        @Relationship(deleteRule: .cascade, originalName: "bookmarks", inverse: \BookmarkModel.audiobook)
        var storedBookmarks: [BookmarkModel]? = []
        @Relationship(deleteRule: .cascade, originalName: "chapters", inverse: \ChapterModel.audiobook)
        var storedChapters: [ChapterModel]? = []
        @Relationship(deleteRule: .cascade, originalName: "transcriptions", inverse: \ChapterTranscriptionModel.audiobook)
        var storedTranscriptions: [ChapterTranscriptionModel]? = []

        init() {}
    }

    @Model
    final class BookmarkModel {
        var id: UUID = UUID()
        var title: String?
        var note: String?
        var timestamp: Double = 0
        var dateCreated: Date?
        var audiobook: AudiobookModel?

        init() {}
    }

    @Model
    final class ChapterModel {
        var id: UUID = UUID()
        var title: String?
        var chapterNumber: Int16 = 0
        var startTime: Double = 0
        var endTime: Double = 0
        var audiobook: AudiobookModel?

        init() {}
    }

    @Model
    final class ChapterTranscriptionModel {
        var id: UUID = UUID()
        var chapterIndex: Int16 = 0
        var transcriptionText: String?
        var language: String?
        var transcriptionEngine: String?
        var segmentsData: Data?
        var dateCreated: Date?
        var audiobook: AudiobookModel?

        init() {}
    }

    @Model
    final class CollectionModel {
        var id: UUID = UUID()
        var name: String = ""
        var hardcoverSeriesID: Int?
        var bookIDs: [UUID] = []
        var dateCreated: Date = Date()
        var sortRaw: Int = 0
        var autoContinue: Bool = false

        init() {}
    }

    @Model
    final class ListeningSessionModel {
        var id: UUID = UUID()
        var bookID: UUID = UUID()
        var title: String = ""
        var author: String?
        var narrator: String?
        var genres: [String] = []
        var startedAt: Date = Date()
        var seconds: Double = 0
        var finishedBook: Bool = false

        init() {}
    }

    @Model
    final class TranscriptWindowModel {
        var id: UUID = UUID()
        var audiobookID: UUID = UUID()
        var trackIndex: Int16 = 0
        var windowStart: Double = 0
        var windowEnd: Double = 0
        var text: String = ""
        var language: String?
        var engine: String?
        var segmentsData: Data?
        var dateCreated: Date = Date()

        init() {}
    }

    @Model
    final class AudiobookShelfLinkModel {
        var audiobookID: UUID = UUID()
        var itemID: String = ""

        init() {}
    }

    @Model
    final class HardcoverClosedReadModel {
        var audiobookID: UUID = UUID()
        var readID: Int = 0

        init() {}
    }

    @Model
    final class AudiobookShelfItemServerModel {
        var itemID: String = ""
        var serverID: String = ""

        init() {}
    }

    @Model
    final class HiddenServerEntryModel {
        var serverID: String = ""
        var kind: String = ""
        var entityID: String = ""
        var name: String = ""
        var hiddenAt: Date = Date()

        init() {}
    }

    @Model
    final class CreditsSpanModel {
        var id: UUID = UUID()
        var audiobookID: UUID = UUID()
        var start: Double = 0
        var end: Double = 0
        var kind: String = ""
        var source: String = ""
        var confidence: Double = 1
        var isDismissed: Bool = false
        var detectorVersion: Int = 0
        var dateCreated: Date = Date()

        init() {}
    }

    @Model
    final class CreditsScanModel {
        var audiobookID: UUID = UUID()
        var detectorVersion: Int = 0
        var language: String?
        var scannedAt: Date = Date()

        init() {}
    }

    struct HardcoverLink: Codable, Sendable {
        enum Status: Int, Codable {
            case local = 0
            case wantToRead = 1
            case reading = 2
            case read = 3
        }

        let id: Int
        var title: String
        var author: String
        var artworkURL: URL?
        var status: Status
        var userBookID: Int?
        var editionID: Int?
        var editionChecked: Bool?
        var readID: Int?
        var seriesID: Int?
        var seriesName: String?
        var seriesPosition: Double?
        var summary: String?
        var genres: [String]?
        var moods: [String]?
        var contentWarnings: [String]?
        var releaseDate: Date?
        var releaseDateChecked: Bool?
        var detailsChecked: Bool?
        var seriesChecked: Bool?
    }
}
