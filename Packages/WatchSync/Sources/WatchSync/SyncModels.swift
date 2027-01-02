import AudiobookShelfClient
import Foundation

// The wire format between the iPhone and the Apple Watch. The two are often on different builds,
// so a field added here is optional.

/// Everything the watch needs to draw its library, pushed through `updateApplicationContext`.
public struct LibrarySnapshot: Codable, Sendable, Equatable {
    public let books: [BookSummary]
    public let nowPlaying: NowPlayingState?
    /// The phone's skip settings, so the watch's buttons match. Optional: an older phone
    /// build sends neither, and the watch keeps its 15 s default.
    public let skipBackSeconds: TimeInterval?
    public let skipForwardSeconds: TimeInterval?
    public let sentAt: Date

    public init(
        books: [BookSummary],
        nowPlaying: NowPlayingState? = nil,
        skipBackSeconds: TimeInterval? = nil,
        skipForwardSeconds: TimeInterval? = nil,
        sentAt: Date = Date()
    ) {
        self.books = books
        self.nowPlaying = nowPlaying
        self.skipBackSeconds = skipBackSeconds
        self.skipForwardSeconds = skipForwardSeconds
        self.sentAt = sentAt
    }
}

/// One book, flattened out of `AudiobookModel` and its relationships.
public struct BookSummary: Codable, Sendable, Equatable {
    public let id: UUID
    public let title: String
    public let author: String?
    public let duration: TimeInterval
    public let currentPosition: TimeInterval
    /// When `currentPosition` was written. Drives last-write-wins; nil means "older than anything".
    public let positionUpdatedAt: Date?
    public let playbackSpeed: Double?
    public let isFinished: Bool
    public let chapters: [ChapterSummary]
    public let bookmarks: [BookmarkSummary]
    /// The AudiobookShelf item the book is linked to, so the watch can stream it. Optional: an
    /// older phone build sends none.
    public let serverItemID: String?
    /// The `ServerAccount.id` of the server that item lives on. Nil from an older phone build:
    /// the first server.
    public var serverID: String?

    public init(
        id: UUID,
        title: String,
        author: String? = nil,
        duration: TimeInterval,
        currentPosition: TimeInterval,
        positionUpdatedAt: Date? = nil,
        playbackSpeed: Double? = nil,
        isFinished: Bool = false,
        chapters: [ChapterSummary] = [],
        bookmarks: [BookmarkSummary] = [],
        serverItemID: String? = nil,
        serverID: String? = nil
    ) {
        self.id = id
        self.title = title
        self.author = author
        self.duration = duration
        self.currentPosition = currentPosition
        self.positionUpdatedAt = positionUpdatedAt
        self.playbackSpeed = playbackSpeed
        self.isFinished = isFinished
        self.chapters = chapters
        self.bookmarks = bookmarks
        self.serverItemID = serverItemID
        self.serverID = serverID
    }
}

/// A chapter's place on the book timeline. `number` is the identity used by every request,
/// transfer and eviction, so it matches `ChapterModel.chapterNumber`.
public struct ChapterSummary: Codable, Sendable, Equatable {
    public let number: Int
    public let title: String?
    public let start: TimeInterval
    public let end: TimeInterval

    public init(number: Int, title: String? = nil, start: TimeInterval, end: TimeInterval) {
        self.number = number
        self.title = title
        self.start = start
        self.end = end
    }
}

public struct BookmarkSummary: Codable, Sendable, Equatable {
    public let id: UUID
    public let timestamp: TimeInterval
    public let title: String?
    public let dateCreated: Date?

    public init(id: UUID = UUID(), timestamp: TimeInterval, title: String? = nil, dateCreated: Date? = nil) {
        self.id = id
        self.timestamp = timestamp
        self.title = title
        self.dateCreated = dateCreated
    }
}

/// What the *other* side is playing right now, so a screen can mirror it.
public struct NowPlayingState: Codable, Sendable, Equatable {
    public let bookID: UUID
    public let position: TimeInterval
    public let rate: Float
    public let isPlaying: Bool

    public init(bookID: UUID, position: TimeInterval, rate: Float, isPlaying: Bool) {
        self.bookID = bookID
        self.position = position
        self.rate = rate
        self.isPlaying = isPlaying
    }

    /// It is heard from every half minute: past this without a word, it is taken to have stopped.
    private static let longestSilence: TimeInterval = 10 * 60

    /// Where it is `seconds` after this was written: an audiobook that plays goes on without a word.
    public func position(after seconds: TimeInterval) -> TimeInterval {
        guard isPlaying else { return position }
        return position + min(max(seconds, 0), Self.longestSilence) * Double(rate)
    }

    /// The same, heard from again at `position`.
    public func moved(to position: TimeInterval) -> NowPlayingState {
        NowPlayingState(bookID: bookID, position: position, rate: rate, isPlaying: isPlaying)
    }
}

/// One-shot facts, sent through `transferUserInfo` so they are queued and guaranteed.
public enum SyncEvent: Codable, Sendable, Equatable {
    case progress(bookID: UUID, position: TimeInterval, at: Date)
    /// Wall-clock seconds the watch played `bookID`, ending at `at`. The phone keeps the log.
    case listened(bookID: UUID, seconds: TimeInterval, at: Date)
    case bookmarkAdded(bookID: UUID, bookmark: BookmarkSummary)
    /// The listener chose a speed for `bookID` on the watch.
    case speedChanged(bookID: UUID, speed: Double)
    case chapterRequested(bookID: UUID, chapterNumber: Int)
    case chapterDeleted(bookID: UUID, chapterNumber: Int)
    case bookCleared(bookID: UUID)
    /// What the watch actually holds, so the phone can reconcile its transfer queue.
    case watchInventory(bookID: UUID, chapterNumbers: [Int])
    /// Only the sender sees `WCSessionFileTransfer.progress`, so it forwards the fraction.
    case transferProgress(bookID: UUID, chapterNumber: Int, fraction: Double)
    /// Playback started here: stop making noise over there.
    case pauseOtherSide
    /// The phone's first AudiobookShelf sign-in, for a watch on a build before several servers.
    /// Nil: signed out.
    case serverAccount(ServerAccount?)
    /// Every AudiobookShelf server the phone is signed in to, so the watch can stream on its own.
    case serverAccounts([ServerAccount])
    /// The watch streamed `itemID` from server `serverID` as a book it created under `bookID`:
    /// it joins the Library. `serverID` is nil from a build before several servers.
    case joined(bookID: UUID, itemID: String, serverID: String? = nil)

    /// The book an event from the watch is about, so it can wait for that book to join.
    public var bookID: UUID? {
        switch self {
        case let .progress(bookID, _, _), let .listened(bookID, _, _), let .bookmarkAdded(bookID, _),
             let .speedChanged(bookID, _),
             let .chapterRequested(bookID, _), let .chapterDeleted(bookID, _), let .bookCleared(bookID),
             let .watchInventory(bookID, _), let .transferProgress(bookID, _, _):
            return bookID
        case .pauseOtherSide, .serverAccount, .serverAccounts, .joined:
            return nil
        }
    }
}

/// What the watch needs to talk to AudiobookShelf by itself. Sent through `transferUserInfo`,
/// which WatchConnectivity encrypts; the watch keeps the token in its own keychain.
public struct ServerAccount: Codable, Sendable, Equatable {
    /// `AudiobookShelfAccount.id`. Nil from a phone build before several servers.
    public var id: String?
    public let server: URL
    /// The phone's token. Empty when the phone itself has to sign in again.
    public var token: String
    /// The server library the phone has selected, the one the watch browses.
    public let library: String?
    /// The watch's own session, when the server has them: `token` then runs out within the hour,
    /// and the watch renews this one without the phone. Nil from an older phone build.
    public var session: AudiobookShelfSession?
    /// What the server's reverse proxy asks for. Nil from an older phone build.
    public var headers: [String: String]?

    public init(
        id: String? = nil,
        server: URL,
        token: String,
        library: String?,
        session: AudiobookShelfSession? = nil,
        headers: [String: String]? = nil
    ) {
        self.id = id
        self.server = server
        self.token = token
        self.library = library
        self.session = session
        self.headers = headers
    }
}

/// A speed chosen on the watch that the phone has yet to confirm. Until a snapshot carries it, the
/// snapshots still arriving were built before the phone heard of it and hold the old one.
public struct PendingSpeed: Equatable, Sendable {
    public let speed: Double
    public let chosenAt: Date

    /// A confirmation that never comes, as when the phone changed it again, is not waited for
    /// longer than this.
    public static let patience: TimeInterval = 10 * 60

    public init(speed: Double, chosenAt: Date) {
        self.speed = speed
        self.chosenAt = chosenAt
    }

    /// Whether the snapshot's speed is to be ignored.
    public func holds(against speed: Double?, sentAt: Date) -> Bool {
        speed != self.speed && sentAt.timeIntervalSince(chosenAt) < Self.patience
    }
}

/// Transport control of the other side, sent through `sendMessage` while reachable.
public enum RemoteCommand: Codable, Sendable, Equatable {
    case play(bookID: UUID)
    case toggle
    case pause
    case skipForward(TimeInterval)
    case skipBackward(TimeInterval)
    case seek(TimeInterval)
    case setRate(Float)
    case playChapter(bookID: UUID, chapterNumber: Int)
}

public enum TransferKind: String, Codable, Sendable {
    case cover
    case chapter
}

/// Rides along with `transferFile(_:metadata:)`, which takes a property-list dictionary.
/// Rather than flatten the fields into plist types, the whole thing goes as JSON `Data`
/// under one key — one encoder, one decoder, nothing to keep in step.
public struct TransferMetadata: Codable, Sendable, Equatable {
    public let kind: TransferKind
    public let bookID: UUID
    public let chapterNumber: Int?
    public let duration: TimeInterval?
    public let byteCount: Int?

    public init(
        kind: TransferKind,
        bookID: UUID,
        chapterNumber: Int? = nil,
        duration: TimeInterval? = nil,
        byteCount: Int? = nil
    ) {
        self.kind = kind
        self.bookID = bookID
        self.chapterNumber = chapterNumber
        self.duration = duration
        self.byteCount = byteCount
    }

    public var dictionary: [String: Any] {
        guard let data = try? SyncCodec.encode(self) else { return [:] }
        return [SyncKeys.metadata: data]
    }

    public init?(dictionary: [String: Any]) {
        guard let data = dictionary[SyncKeys.metadata] as? Data,
              let decoded = try? SyncCodec.decode(TransferMetadata.self, from: data) else {
            return nil
        }
        self = decoded
    }
}

/// The single dictionary key each payload travels under.
public enum SyncKeys {
    public static let snapshot = "snapshot"
    public static let event = "event"
    public static let command = "command"
    public static let metadata = "meta"
}

/// One JSON configuration for both sides. ISO-8601 dates so a strategy mismatch cannot
/// silently shift `positionUpdatedAt` and break last-write-wins.
public enum SyncCodec {
    public static func encode<T: Encodable>(_ value: T) throws -> Data {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        return try encoder.encode(value)
    }

    public static func decode<T: Decodable>(_ type: T.Type, from data: Data) throws -> T {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return try decoder.decode(type, from: data)
    }
}
