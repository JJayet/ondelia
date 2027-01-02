import AudiobookShelfClient
import Foundation
import LibraryModels
import Observation
import SwiftData

/// The AudiobookShelf account and the downloads in flight.
///
/// Downloads live here rather than in the browsing view so leaving the screen does not cancel
/// them. A finished download is handed to the regular import queue, then deleted.
@MainActor
@Observable
final class AudiobookShelfService {
    static let shared = AudiobookShelfService()

    enum Defaults {
        static let server = "audiobookshelf.server"
        static let username = "audiobookshelf.username"
        static let library = "audiobookshelf.library"
        static let tapAction = "audiobookshelf.tapAction"
        /// Server books the server has as finished are left out of the shelves. On by default.
        static let hidesFinished = "audiobookshelf.hidesFinished"
        /// Downloads wait for Wi-Fi, those the app starts itself too. Off by default, and per device: the other may
        /// have no other network.
        static let wifiOnly = "audiobookshelf.wifiOnly"
        /// What plays after the current audiobook is downloaded ahead of time. Off by default.
        static let downloadsNext = "audiobookshelf.downloadsNext"
    }

    /// What tapping a server book not on this device does; a long press offers the other.
    enum TapAction: String {
        case stream, download
    }

    var tapAction: TapAction {
        UserDefaults.standard.string(forKey: Defaults.tapAction).flatMap(TapAction.init) ?? .stream
    }

    struct DownloadProgress: Equatable {
        var title = ""
        /// Not kept across a relaunch: the task description carries the title only.
        var author: String?
        var received: Int64 = 0
        /// Nil when the server did not say, which is the usual case for a zipped folder.
        var expected: Int64?
        var isPaused = false
        /// Kept off mobile data.
        var isWiFiOnly = false
        /// The app's own doing, as what plays next is. Not kept across a relaunch either.
        var isAutomatic = false

        var fraction: Double? {
            guard let expected, expected > 0 else { return nil }
            return min(Double(received) / Double(expected), 1)
        }
    }

    /// Items being downloaded, by AudiobookShelf id.
    var downloads: [String: DownloadProgress] = [:]
    /// Items downloaded and waiting for, or going through, their import; after that,
    /// `libraryBooks` knows them.
    var importing: Set<String> = []
    struct Problem: Equatable {
        let title: String
        let message: String
    }

    /// The last download or streaming failure, for the shelf to show.
    var problem: Problem?

    /// Mirrors of the keychain and defaults, so views observing `isSignedIn` update. Another
    /// device's sign-in arrives through iCloud Keychain and `SettingsSync`; `reload` picks it up.
    var accounts: [AudiobookShelfAccount] = []
    /// The token to send, by account id: `AudiobookShelfAuthenticator` keeps it current.
    var tokens: [String: String] = [:]
    /// The permanent tokens servers before 3.0 hand out, by account id: the ones iCloud Keychain
    /// shares with the listener's other devices.
    var legacyTokens: [String: String] = [:]
    /// Accounts whose server takes nothing this device holds.
    var refusedAccounts: Set<String> = []

    /// What was last pushed per book, and the pushes in flight. In memory only: forgetting them
    /// costs one redundant request after a launch.
    var pushedProgress: [UUID: PushedProgress] = [:]
    var pushingProgress: Set<UUID> = []
    /// Books whose position on the server has been read since the launch. The others' pushes
    /// wait for that: the server may hold a newer position.
    var pulledProgress: Set<UUID> = []
    /// Pulls in flight, and when each book's last one started, so a failed pull is retried
    /// without piling up requests.
    var pullingProgress: Set<UUID> = []
    var pullAttempts: [UUID: Date] = [:]
    /// Items each server has as finished, by account id. Refreshed when the app becomes active.
    var finishedItems: [String: Set<String>] = [:]
    /// The last exchange of finished books and bookmarks with each account's server, and the
    /// ones about to start for a bookmark that changed.
    @ObservationIgnored var listeningRefreshes: [String: Task<Void, Never>] = [:]
    @ObservationIgnored var bookmarkSyncs: [String: Task<Void, Never>] = [:]
    /// Items whose library entry is being made for streaming.
    var preparingStreams: Set<String> = []

    /// Created at launch, not on first use: a relaunch for finished background downloads only
    /// delivers them once a session with the same identifier exists again.
    let session = AudiobookShelfDownloader.makeSession()
    /// Downloads started again because their token had run out, so it happens once each.
    @ObservationIgnored var restartedDownloads: Set<String> = []
    /// Audiobooks whose next one was already looked for. See `downloadNextIfDue`.
    @ObservationIgnored var preparedNext: Set<UUID> = []
    /// Handed over by the system when it relaunches the app for this session's events.
    var backgroundCompletion: (() -> Void)?

    private init() {
        AudiobookShelfAuthenticator.shared.observe { accountID, change in
            AudiobookShelfService.shared.tokenChanged(for: accountID, change)
        }
        reload()
        // Downloads that finished but whose import a previous launch did not get to finish.
        // The import skips a file the library already holds, so a book imported just before
        // the app was killed is not added twice.
        for pending in AudiobookShelfAPI.pendingDownloads() {
            Log.library.debug("AudiobookShelf: importing a download left by the previous launch")
            importDownload(pending.file, item: pending.item)
        }

        // Downloads still running from a previous launch: show them again.
        session.getAllTasks { tasks in
            let running = tasks.compactMap { task -> (String, DownloadProgress)? in
                guard task.state == .running || task.state == .suspended,
                      let (id, _, title) = AudiobookShelfDownloader.parse(task.taskDescription)
                else { return nil }
                let expected = task.countOfBytesExpectedToReceive
                return (id, DownloadProgress(
                    title: title,
                    received: task.countOfBytesReceived,
                    expected: expected > 0 ? expected : nil,
                    isPaused: task.state == .suspended,
                    isWiFiOnly: task.originalRequest?.allowsCellularAccess == false
                ))
            }
            Task { @MainActor in
                for (id, progress) in running where AudiobookShelfService.shared.downloads[id] == nil {
                    AudiobookShelfService.shared.downloads[id] = progress
                }
            }
        }
    }

    /// Whether the account is shared with the user's other devices: the same switch as the
    /// library and settings.
    var syncsAccount: Bool { SwiftDataController.isICloudSyncEnabled }

    /// Also called by every library fetch: `libraryBooks` is memoised on this version, and a
    /// fetch can drop a linked book (merged away, deleted on another device).
    func linksDidChange() { linksVersion += 1 }

    /// Bumped whenever links are written: a SwiftData fetch is not observable, so views reading
    /// `libraryBooks` would otherwise miss the link a finished import adds.
    private(set) var linksVersion = 0

    static func links() -> [AudiobookShelfLinkModel] {
        guard SwiftDataController.shared.isLoaded else { return [] }
        return (try? SwiftDataController.shared.context.fetch(FetchDescriptor<AudiobookShelfLinkModel>())) ?? []
    }

    /// Library books by the AudiobookShelf item they were downloaded from. A link whose book
    /// was merged away or deleted on another device is ignored rather than trusted.
    ///
    /// Memoised per `linksVersion`: the Library screen reads it several times per redraw, and
    /// each read would otherwise fetch every link.
    var libraryBooks: [String: AudiobookModel] {
        let version = linksVersion
        if let cached = libraryBooksCache, cached.version == version { return cached.books }
        let books = Dictionary(AudiobookManager.shared.audiobooks.map { ($0.id, $0) }) { first, _ in first }
        var byItem: [String: AudiobookModel] = [:]
        for link in Self.links() {
            if let book = books[link.audiobookID] { byItem[link.itemID] = book }
        }
        libraryBooksCache = (version, byItem)
        return byItem
    }

    @ObservationIgnored private var libraryBooksCache: (version: Int, books: [String: AudiobookModel])?
    @ObservationIgnored var itemServersCache: (version: Int, servers: [String: String])?
    @ObservationIgnored var itemIDsCache: (version: Int, items: [UUID: String])?
    /// The server the AudiobookShelf browser shows, for the screens it opens to know where to
    /// ask. Nil: the first server.
    var browsingAccountID: String?

    func finishBackgroundEvents() {
        backgroundCompletion?()
        backgroundCompletion = nil
    }
}
