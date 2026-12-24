import AudiobookShelfClient
import Foundation
import LibraryModels
import SwiftData

/// Sends the listening log of linked books to the server, so its statistics count the time
/// spent here. Every session, past ones included: a book linked today brings its history.
extension AudiobookShelfService {
    /// Seconds already sent per session id. Per device: another device sending the same
    /// session again only rewrites it on the server.
    static let sentSessionsKey = "audiobookshelf.sentSessions"

    /// Sessions the server has not heard of, or that grew by a second or more since.
    static func unsent(_ sessions: [ListeningSessionModel], sent: [String: Double]) -> [ListeningSessionModel] {
        sessions.filter { $0.seconds - (sent[$0.id.uuidString.lowercased()] ?? 0) >= 1 }
    }

    private static func unsentSessions(of id: UUID) -> [ListeningSessionModel] {
        guard SwiftDataController.shared.isLoaded else { return [] }
        let logged = (try? SwiftDataController.shared.context.fetch(
            FetchDescriptor<ListeningSessionModel>(predicate: #Predicate { $0.bookID == id })
        )) ?? []
        return unsent(logged, sent: UserDefaults.standard.dictionary(forKey: sentSessionsKey) as? [String: Double] ?? [:])
    }

    /// Sends the book's unsent sessions. True when the server took their position as the
    /// item's, which then needs the book's own word on whether it is finished.
    @discardableResult
    func sendSessions(for book: AudiobookModel, item: String, server: URL, token: String) async -> Bool {
        let defaults = UserDefaults.standard
        let pending = Self.unsentSessions(of: book.id)
        guard !pending.isEmpty, book.duration > 0 else { return false }
        let position = min(max(book.currentPosition, 0), book.duration)
        let payload = pending.map {
            AudiobookShelfAPI.LocalSession($0, item: item, position: position, duration: book.duration)
        }
        let results: [AudiobookShelfAPI.LocalSessionResult]
        do {
            results = try await AudiobookShelfAPI.syncLocalSessions(server: server, token: token, sessions: payload)
        } catch {
            Log.library.error("AudiobookShelf: session sync failed: \(error.localizedDescription)")
            return false
        }
        // Read again: another send may have finished while this one was in flight.
        var sent = defaults.dictionary(forKey: Self.sentSessionsKey) as? [String: Double] ?? [:]
        let accepted = Set(results.filter(\.success).map(\.id))
        for session in payload where accepted.contains(session.id) {
            sent[session.id] = max(sent[session.id] ?? 0, session.timeListening)
        }
        defaults.set(sent, forKey: Self.sentSessionsKey)
        return results.contains { $0.progressSynced == true }
    }

    /// Catches up every linked book: past listening, and what an offline stretch or a failed
    /// request left behind. Called when the app becomes active.
    ///
    /// A server that gives no answer is left alone until the next time: each of its audiobooks
    /// would wait for its own timeout, one after the other.
    func sendAllSessions() async {
        guard Self.syncsListening else { return }
        await SwiftDataController.shared.whenLoaded()
        let context = SwiftDataController.shared.context
        var silentServers: Set<URL> = []
        for link in Self.links() {
            let bookID = link.audiobookID
            var descriptor = FetchDescriptor<AudiobookModel>(predicate: #Predicate { $0.id == bookID })
            descriptor.fetchLimit = 1
            guard let book = (try? context.fetch(descriptor))?.first,
                  let (server, token) = session(forItem: link.itemID), !silentServers.contains(server) else { continue }
            // A finish or unfinish whose push failed earlier in this launch: nothing else sends it.
            let untold = pushedProgress[bookID].map { $0.isFinished != book.isFinished } ?? false
            let missedPull = pullAttempts[bookID] != nil && !pulledProgress.contains(bookID)
            // Most have nothing to say, and asking the server about each would take a request.
            guard untold || missedPull || !Self.unsentSessions(of: bookID).isEmpty else { continue }
            if await !retryPullIfDue(for: book) { silentServers.insert(server) }
            guard pulledProgress.contains(bookID) else { continue }
            let moved = await sendSessions(for: book, item: link.itemID, server: server, token: token)
            guard moved || untold else { continue }
            // Only a session newer than the server's position moves it, and the position alone
            // can unmark a finished book there: the book's own state follows.
            let position = min(max(book.currentPosition, 0), book.duration)
            do {
                try await AudiobookShelfAPI.updateProgress(
                    server: server, token: token, item: link.itemID,
                    currentTime: position, duration: book.duration, isFinished: book.isFinished
                )
                pushedProgress[bookID] = PushedProgress(position: position, isFinished: book.isFinished)
            } catch {
                Log.library.error("AudiobookShelf: progress push failed: \(error.localizedDescription)")
            }
        }
    }
}
