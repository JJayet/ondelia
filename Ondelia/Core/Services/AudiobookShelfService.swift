import Foundation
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

        var fraction: Double? {
            guard let expected, expected > 0 else { return nil }
            return min(Double(received) / Double(expected), 1)
        }
    }

    /// Items being downloaded, by AudiobookShelf id.
    private(set) var downloads: [String: DownloadProgress] = [:]
    /// Items downloaded and waiting for, or going through, their import; after that,
    /// `libraryBooks` knows them.
    private(set) var importing: Set<String> = []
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
    private let session = AudiobookShelfDownloader.makeSession()
    /// Downloads started again because their token had run out, so it happens once each.
    @ObservationIgnored private var restartedDownloads: Set<String> = []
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
                    expected: expected > 0 ? expected : nil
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

    func download(_ item: AudiobookShelfAPI.Item) {
        download(id: item.id, title: item.title, author: item.author, size: item.size)
    }

    /// `size` stands in for the length a zipped download is sent without.
    /// `renewing` when the server just refused this download for its token.
    func download(id: String, title: String, author: String?, size: Int64? = nil, renewing: Bool = false) {
        let owner = account(forItem: id)
        guard let (server, token) = session(for: owner), downloads[id] == nil, !importing.contains(id) else { return }
        // Downloaded before, but its import failed for want of space: only that is left to do.
        if let kept = AudiobookShelfAPI.pendingDownloads().first(where: { $0.item == id }) {
            importDownload(kept.file, item: id, account: owner?.id, title: title, author: author)
            return
        }
        downloads[id] = DownloadProgress(title: title, author: author, expected: size)
        Task {
            // The background session sends the request as it is, with no second try.
            let authenticator = AudiobookShelfAuthenticator.shared
            let renewed = renewing ? try? await authenticator.replacement(for: token) : nil
            let token = if let renewed { renewed } else { await authenticator.usable(token) }
            // Cancelled meanwhile.
            guard downloads[id] != nil else { return }
            let task = session.downloadTask(
                with: AudiobookShelfAPI.downloadRequest(server: server, token: token, item: id)
            )
            task.taskDescription = AudiobookShelfDownloader.describe(id: id, account: owner?.id, title: title)
            task.resume()
        }
    }

    func cancelDownload(id: String) {
        session.getAllTasks { tasks in
            tasks.first { AudiobookShelfDownloader.parse($0.taskDescription)?.id == id }?.cancel()
        }
        downloads[id] = nil
    }

    func downloadProgressed(id: String, received: Int64, expected: Int64?) {
        // Dropped once finished or cancelled: a late progress event must not bring the row back.
        guard let current = downloads[id] else { return }
        var next = current
        next.received = received
        next.expected = expected ?? current.expected
        // Progress fires for every chunk; redraw at most once per percent (or MB when unsized).
        let step: Int64 = next.expected.map { max($0 / 100, 1) } ?? 1_000_000
        guard next.received / step != current.received / step || next.expected != current.expected else { return }
        downloads[id] = next
    }

    func downloadFinished(id: String, account: String? = nil, result: Result<URL, any Error>) {
        let finished = downloads.removeValue(forKey: id)
        switch result {
        case .success(let file):
            restartedDownloads.remove(id)
            importDownload(file, item: id, account: account, title: finished?.title, author: finished?.author)
        case .failure(let error as URLError) where error.code == .cancelled:
            break
        case .failure(let error as AudiobookShelfAPI.Failure) where error.isUnauthorized && !restartedDownloads.contains(id):
            // Queued behind others for longer than its token was good for: once more, with a new one.
            restartedDownloads.insert(id)
            download(
                id: id, title: finished?.title ?? "", author: finished?.author, size: finished?.expected, renewing: true
            )
        case .failure(let error):
            restartedDownloads.remove(id)
            Log.library.error("AudiobookShelf download failed: \(error.localizedDescription)")
            problem = Problem(
                title: NSLocalizedString("Download Failed", comment: "AudiobookShelf download error title"),
                message: error.localizedDescription
            )
        }
    }

    /// Queues the import and deletes the download's folder once it has run. A file the importer
    /// rejected goes too: it would be rejected again at every launch. One that only lacked the
    /// space stays, for the next launch or the next tap on Download.
    ///
    /// The server's title and author replace what the files say: AudiobookShelf is where the
    /// reader curates them, and a file without tags is otherwise named after its folder.
    /// `account` is the one the download was asked of; nil for a download a previous launch
    /// kept but did not import, which falls back to the item's owner as known now.
    private func importDownload(
        _ file: URL, item: String, account: String? = nil, title: String? = nil, author: String? = nil
    ) {
        let folder = file.deletingLastPathComponent()
        importing.insert(item)
        // One server item is one book: a folder of chapters merges without asking.
        AudiobookManager.shared.handleImportRequest(urls: [file], mergesWithoutAsking: true) { failed in
            guard !failed.contains(where: \.canRetry) else { return }
            try? FileManager.default.removeItem(at: folder)
        } onImported: { imported in
            let context = SwiftDataController.shared.context
            var books = imported
            // A book already streamed keeps its entry, and with it the listener's position.
            if books.count == 1, let book = books.first,
               let streamed = self.libraryBooks[item], streamed.id != book.id,
               !AudiobookManager.shared.hasFile(streamed) {
                Self.adopt(book, into: streamed, context: context)
                books = [streamed]
                // The import matches the entry it made, which is gone: a book streamed before
                // joining was matched is matched now.
                Task { await HardcoverService.shared.autoMatch([streamed]) }
            }
            // Remembered on the book, so the browser can say it is in the library on every
            // device and after a relaunch.
            let linked = Set(Self.links().filter { $0.itemID == item }.map(\.audiobookID))
            for book in books where !linked.contains(book.id) {
                Self.insertLink(audiobookID: book.id, itemID: item, serverID: account ?? self.account(forItem: item)?.id, context: context)
            }
            // One book per item is the normal case. An item the importer split into several
            // books keeps their own titles rather than all taking the item's.
            if books.count == 1, let book = books.first {
                if let title, !title.isEmpty { book.title = title }
                if let author, !author.isEmpty { book.author = author }
            }
            SwiftDataController.shared.save()
            // The server still has it: a restored device streams the book, or downloads it again.
            // An audiobook the listener brought themselves stays in the backup, linked or not.
            for book in books { book.resolvedFileURL?.excludeFromBackup() }
            self.linksDidChange()
            self.importing.remove(item)
            AudiobookManager.shared.fetchAudiobooks()
            // The book playing from the server switches to its file, which the transcript needs.
            if let playing = GlobalAudioManager.shared.currentAudiobook, books.contains(where: { $0.id == playing.id }) {
                GlobalAudioManager.shared.reloadCurrentBook()
            }
        }
    }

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
