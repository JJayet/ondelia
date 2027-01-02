import AudiobookShelfClient
import Foundation
import LibraryModels

// MARK: - Downloading a server audiobook into the Library
extension AudiobookShelfService {
    func download(_ item: AudiobookShelfAPI.Item, byListener: Bool = true) {
        download(id: item.id, title: item.title, author: item.author, size: item.size, byListener: byListener)
    }

    /// `size` stands in for the length a zipped download is sent without.
    /// `renewing` when the server just refused this download for its token. One the listener did
    /// not start shows no Live Activity; it uses mobile data as the others do, where the listener allows it.
    func download(
        id: String,
        title: String,
        author: String?,
        size: Int64? = nil,
        renewing: Bool = false,
        byListener: Bool = true
    ) {
        if downloads[id]?.isPaused == true {
            resumeDownload(id: id)
            return
        }
        let owner = account(forItem: id)
        guard let (server, token) = session(for: owner), downloads[id] == nil, !importing.contains(id) else { return }
        // Downloaded before, but its import failed for want of space: only that is left to do.
        if let kept = AudiobookShelfAPI.pendingDownloads().first(where: { $0.item == id }) {
            importDownload(kept.file, item: id, account: owner?.id, title: title, author: author)
            return
        }
        let isWiFiOnly = UserDefaults.standard.bool(forKey: Defaults.wifiOnly)
        downloads[id] = DownloadProgress(
            title: title, author: author, expected: size, isWiFiOnly: isWiFiOnly, isAutomatic: !byListener
        )
        if byListener, !isWiFiOnly || NetworkPath.shared.hasWiFi {
            DownloadActivity.shared.start(id, title: title, expected: size)
        }
        // Where the last attempt broke off. Not after a refusal: it holds the refused token.
        let resumeData = Self.takeResumeData(for: id, isWiFiOnly: isWiFiOnly)
        Task {
            // The background session sends the request as it is, with no second try.
            let authenticator = AudiobookShelfAuthenticator.shared
            let renewed = renewing ? try? await authenticator.replacement(for: token) : nil
            let token = if let renewed { renewed } else { await authenticator.usable(token) }
            // Cancelled meanwhile.
            guard downloads[id] != nil else { return }
            let task: URLSessionDownloadTask
            if let resumeData, !renewing {
                task = session.downloadTask(withResumeData: resumeData)
            } else {
                var request = AudiobookShelfAPI.downloadRequest(server: server, token: token, item: id)
                request.allowsCellularAccess = !isWiFiOnly
                request.allowsExpensiveNetworkAccess = !isWiFiOnly
                task = session.downloadTask(with: request)
            }
            task.taskDescription = AudiobookShelfDownloader.describe(id: id, account: owner?.id, title: title)
            // Paused before it began.
            if downloads[id]?.isPaused != true { task.resume() }
        }
    }

    func cancelDownload(id: String) {
        withDownloadTask(id) { $0.cancel() }
        downloads[id] = nil
        DownloadActivity.shared.remove(id)
    }

    func pauseDownload(id: String) {
        guard downloads[id]?.isPaused == false else { return }
        downloads[id]?.isPaused = true
        withDownloadTask(id) { $0.suspend() }
        DownloadActivity.shared.remove(id)
    }

    func resumeDownload(id: String) {
        guard let progress = downloads[id], progress.isPaused else { return }
        downloads[id]?.isPaused = false
        withDownloadTask(id) { $0.resume() }
        if !progress.isWiFiOnly || NetworkPath.shared.hasWiFi {
            DownloadActivity.shared.start(id, title: progress.title, expected: progress.expected)
        }
    }

    private func withDownloadTask(_ id: String, _ action: @escaping @Sendable (URLSessionTask) -> Void) {
        session.getAllTasks { @Sendable tasks in
            if let task = tasks.first(where: { AudiobookShelfDownloader.parse($0.taskDescription)?.id == id }) { action(task) }
        }
    }

    /// Asks the session how far the downloads are, for when it does not say so by itself.
    func readDownloadProgress() async {
        for task in await session.allTasks {
            guard let id = AudiobookShelfDownloader.parse(task.taskDescription)?.id,
                  task.countOfBytesReceived > downloads[id]?.received ?? .max else { continue }
            let expected = task.countOfBytesExpectedToReceive
            downloadProgressed(id: id, received: task.countOfBytesReceived, expected: expected > 0 ? expected : nil)
        }
    }

    func downloadProgressed(id: String, received: Int64, expected: Int64?) {
        // Dropped once finished or cancelled: a late progress event must not bring the row back.
        guard let current = downloads[id] else { return }
        var next = current
        next.received = received
        next.expected = expected ?? current.expected
        DownloadActivity.shared.set(.downloading(received: next.received, expected: next.expected), for: id)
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
            DownloadActivity.shared.remove(id)
        case .failure(let error as AudiobookShelfAPI.Failure) where error.isUnauthorized && !restartedDownloads.contains(id):
            // Queued behind others for longer than its token was good for: once more, with a new one.
            restartedDownloads.insert(id)
            download(
                id: id, title: finished?.title ?? "", author: finished?.author, size: finished?.expected, renewing: true,
                byListener: finished?.isAutomatic != true
            )
        case .failure(let error):
            restartedDownloads.remove(id)
            DownloadActivity.shared.set(.failed, for: id)
            if let finished, let data = (error as? URLError)?.downloadTaskResumeData {
                Self.keepResumeData(data, for: id, isWiFiOnly: finished.isWiFiOnly)
            }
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
    func importDownload(
        _ file: URL, item: String, account: String? = nil, title: String? = nil, author: String? = nil
    ) {
        let folder = file.deletingLastPathComponent()
        importing.insert(item)
        DownloadActivity.shared.set(.importing, for: item)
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
            DownloadActivity.shared.set(books.isEmpty ? .failed : .done, for: item)
            AudiobookManager.shared.fetchAudiobooks()
            // The book playing from the server switches to its file, which the transcript needs.
            if let playing = GlobalAudioManager.shared.currentAudiobook, books.contains(where: { $0.id == playing.id }) {
                GlobalAudioManager.shared.reloadCurrentBook()
            }
        }
    }
}

// MARK: - Broken off downloads
extension AudiobookShelfService {
    /// What the system gives back for a download that failed partway. In the caches: without it
    /// the download starts over. A server can only go on with a single file, not with a zip it
    /// makes on the fly.
    ///
    /// Filed by network: a download goes on with the request it began with, so one begun on
    /// mobile data would stay there after the listener asked for Wi-Fi only.
    private static func resumeDataFile(for id: String, isWiFiOnly: Bool) -> URL {
        URL.cachesDirectory.appending(
            path: "AudiobookShelfResume/\(isWiFiOnly ? "wifi" : "any")/\(AudiobookShelfAPI.safeFilename(id))"
        )
    }

    static func keepResumeData(_ data: Data, for id: String, isWiFiOnly: Bool) {
        let file = resumeDataFile(for: id, isWiFiOnly: isWiFiOnly)
        try? FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
        // It carries the request, sign-in included.
        try? data.write(to: file, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
    }

    /// Good for one try.
    static func takeResumeData(for id: String, isWiFiOnly: Bool) -> Data? {
        defer {
            for network in [true, false] {
                try? FileManager.default.removeItem(at: resumeDataFile(for: id, isWiFiOnly: network))
            }
        }
        return try? Data(contentsOf: resumeDataFile(for: id, isWiFiOnly: isWiFiOnly))
    }
}

// MARK: - Ahead of time
extension AudiobookShelfService {
    /// How close to its end an audiobook has the next one downloaded.
    nonisolated static let nextDownloadLead: TimeInterval = 60 * 60

    /// Downloads what plays after `book`, once it is nearly over. Called while it plays.
    /// `position` is the player's: the stored one can be minutes behind.
    func downloadNextIfDue(after book: AudiobookModel, at position: TimeInterval) {
        guard UserDefaults.standard.bool(forKey: Defaults.downloadsNext), !preparedNext.contains(book.id),
              book.duration > 0, book.duration - position <= Self.nextDownloadLead else { return }
        // Once per launch and audiobook: one the listener cancelled does not come back.
        preparedNext.insert(book.id)
        let library = AudiobookManager.shared
        let queued = PlayQueue.shared.books(in: library.audiobooks, after: book).first
        switch library.nextEntry(after: book) ?? queued.map(LibraryEntry.book) ?? library.nextEntry(after: book, chainedOnly: false) {
        case .book(let next)?:
            if canStream(next) { download(next, byListener: false) }
        case .server(let item)?:
            download(item, byListener: false)
        case nil:
            break
        }
    }
}
