import AudiobookShelfClient
import Foundation

/// Server books already finished stay off the shelves, Search and Collections, so what is left
/// is what there is still to listen to. Finished on the server: by this app, another one, or
/// the web client.
extension AudiobookShelfService {
    /// The listener's switch; on until they turn it off.
    static var hidesFinished: Bool {
        UserDefaults.standard.object(forKey: Defaults.hidesFinished) as? Bool ?? true
    }

    func hidesFinished(_ item: String, on serverID: String?) -> Bool {
        guard let serverID, Self.hidesFinished else { return false }
        return finishedItems[serverID]?.contains(item) == true
    }

    /// Whether its server says it is finished, whatever the listener chose to see.
    func isFinished(_ item: String) -> Bool {
        guard let serverID = account(forItem: item)?.id else { return false }
        return finishedItems[serverID]?.contains(item) == true
    }

    /// Asks each server which books are finished, and for the listener's bookmarks. A server
    /// that does not answer keeps the last answer it gave.
    func refreshListening() async {
        for account in accounts {
            guard let (server, token) = session(for: account) else { continue }
            await refreshListening(on: account, server: server, token: token)
        }
    }

    /// One at a time per account: two exchanges of the same bookmarks would send them twice.
    func refreshListening(on account: AudiobookShelfAccount, server: URL, token: String) async {
        let previous = listeningRefreshes[account.id]
        let refresh = Task {
            await previous?.value
            do {
                let me = try await AudiobookShelfAPI.me(server: server, token: token)
                let finished = me.finishedItems
                if finishedItems[account.id] != finished { finishedItems[account.id] = finished }
                await syncBookmarks(me.bookmarks ?? [], on: account)
            } catch {
                Log.library.error("AudiobookShelf: finished books unavailable: \(error.localizedDescription)")
            }
        }
        listeningRefreshes[account.id] = refresh
        await refresh.value
    }
}
