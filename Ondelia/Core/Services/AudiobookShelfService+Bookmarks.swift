import AudiobookShelfClient
import Foundation
import LibraryModels

/// Keeps the bookmarks of linked books in step with their servers. A server bookmark has a title
/// and no note: the note stays in Ondelia.
extension AudiobookShelfService {
    /// `[String: BookmarkSync.Memory]` as JSON, by account and book. Per device.
    nonisolated static let bookmarkMemoryKey = "audiobookshelf.bookmarkMemory"

    private static func memoryKey(_ book: UUID, on accountID: String) -> String { "\(accountID)/\(book.uuidString)" }

    private static func memories() -> [String: BookmarkSync.Memory] {
        UserDefaults.standard.data(forKey: bookmarkMemoryKey)
            .flatMap { try? JSONDecoder().decode([String: BookmarkSync.Memory].self, from: $0) } ?? [:]
    }

    private static func remember(_ key: String, _ change: (inout BookmarkSync.Memory) -> Void) {
        var all = memories()
        var memory = all[key] ?? .init()
        change(&memory)
        all[key] = memory == .init() ? nil : memory
        UserDefaults.standard.set(try? JSONEncoder().encode(all), forKey: bookmarkMemoryKey)
    }

    /// The listener added, renamed or removed a bookmark. Sent a moment later, so several in a
    /// row make one exchange. What does not reach the server goes with the next one.
    func bookmarksChanged(for book: AudiobookModel, removed time: TimeInterval? = nil) {
        guard Self.syncsListening, let item = itemID(for: book), let account = account(forItem: item) else { return }
        if let time {
            Self.remember(Self.memoryKey(book.id, on: account.id)) { $0.removed.insert(BookmarkSync.second(time)) }
        }
        bookmarkSyncs[account.id]?.cancel()
        bookmarkSyncs[account.id] = Task {
            try? await Task.sleep(for: .seconds(2))
            guard !Task.isCancelled, let (server, token) = session(for: account) else { return }
            await refreshListening(on: account, server: server, token: token)
        }
    }

    /// Brings every linked book of an account into step with what the server just answered.
    func syncBookmarks(_ bookmarks: [AudiobookShelfAPI.ServerBookmark], on account: AudiobookShelfAccount) async {
        guard Self.syncsListening, let (server, token) = session(for: account) else { return }
        await SwiftDataController.shared.whenLoaded()
        let byItem = Dictionary(grouping: bookmarks, by: \.libraryItemId)
        // An item split into several books has no timeline in common with any of them.
        let links = Dictionary(grouping: Self.links(), by: \.itemID)
        for (item, book) in libraryBooks where links[item]?.count == 1 && self.account(forItem: item)?.id == account.id {
            guard !book.isDeleted, book.modelContext != nil else { continue }
            let there = (byItem[item] ?? []).map { BookmarkSync.Entry(time: $0.time, title: $0.title) }
            let key = Self.memoryKey(book.id, on: account.id)
            var memory = Self.memories()[key] ?? .init()
            // A user with no bookmark at all where several were agreed on is a server set up
            // anew, not a listener who removed them one by one.
            if bookmarks.isEmpty, memory.agreed.count > 1 { memory.agreed = [:] }
            guard !there.isEmpty || !memory.agreed.isEmpty || !book.bookmarks.isEmpty else { continue }

            let plan = BookmarkSync.plan(here: Self.entries(of: book), there: there, memory: memory)
            apply(plan, to: book)
            var agreed = plan.agreed
            for entry in plan.send {
                do {
                    try await AudiobookShelfAPI.saveBookmark(
                        server: server, token: token, item: item, time: entry.time, title: entry.title
                    )
                } catch {
                    Log.library.error("AudiobookShelf: bookmark not sent: \(error.localizedDescription)")
                    agreed[entry.second] = memory.agreed[entry.second]
                }
            }
            var stillThere: Set<Int> = []
            for entry in plan.removeThere {
                do {
                    try await AudiobookShelfAPI.removeBookmark(server: server, token: token, item: item, time: entry.time)
                } catch {
                    Log.library.error("AudiobookShelf: bookmark not removed: \(error.localizedDescription)")
                    stillThere.insert(entry.second)
                }
            }
            Self.remember(key) {
                $0.agreed = agreed
                // Only what this exchange dealt with: the listener may have removed more meanwhile.
                $0.removed = $0.removed.subtracting(memory.removed).union(stillThere)
            }
        }
    }

    /// The server has one bookmark per second. Where there are several here, the first of these
    /// stands for them all: the one with a note, else the lower id, so it is the same on each device.
    private static func ordered(_ bookmarks: [BookmarkModel]) -> [BookmarkModel] {
        bookmarks.sorted {
            (($0.note ?? "").isEmpty ? 1 : 0, $0.id.uuidString) < (($1.note ?? "").isEmpty ? 1 : 0, $1.id.uuidString)
        }
    }

    private static func entries(of book: AudiobookModel) -> [BookmarkSync.Entry] {
        ordered(book.bookmarks).map { BookmarkSync.Entry(time: $0.timestamp, title: $0.displayTitle) }
    }

    /// The Library's side of a plan.
    private func apply(_ plan: BookmarkSync.Plan, to book: AudiobookModel) {
        let context = SwiftDataController.shared.context
        var changed = false
        var seen: [Int: String] = [:]
        for bookmark in Self.ordered(book.bookmarks) {
            let second = BookmarkSync.second(bookmark.timestamp)
            if let first = seen[second] {
                // Two devices that both took a bookmark from the server leave two of it in iCloud.
                // Anything else in the same second is another bookmark, which the listener made.
                guard bookmark.displayTitle == first, (bookmark.note ?? "").isEmpty else { continue }
                context.delete(bookmark)
                changed = true
                continue
            }
            seen[second] = bookmark.displayTitle
            if plan.removeHere.contains(second) {
                context.delete(bookmark)
                changed = true
            } else if let title = plan.renameHere[second], bookmark.title != title {
                bookmark.title = title
                changed = true
            }
        }
        for entry in plan.addHere {
            let bookmark = BookmarkModel(title: entry.title, timestamp: entry.time, dateCreated: Date())
            context.insert(bookmark)
            bookmark.audiobook = book
            changed = true
        }
        guard changed else { return }
        SwiftDataController.shared.save()
        WatchSyncService.shared.pushSnapshot()
    }
}
