import AudiobookShelfClient
import Foundation
import LibraryModels
import NetworkSupport
import Testing
@testable import Isora

@MainActor
@Suite("AudiobookShelf accounts", .serialized)
struct AudiobookShelfAccountsTests {
    @Test("Accounts synced from another device pick up this device's single-account token")
    func syncedAccountsAdoptLegacyToken() throws {
        let defaults = UserDefaults.standard
        let service = AudiobookShelfService.shared
        let account = AudiobookShelfAccount(server: try #require(URL(string: "https://shelf.example")), username: "reader")
        let keys = [AudiobookShelfService.accountsKey, AudiobookShelfService.Defaults.server, AudiobookShelfService.Defaults.username]
        let saved = keys.map { defaults.object(forKey: $0) }
        let savedLegacy = Keychain.get(AudiobookShelfService.legacyTokenKey)
        defer {
            for (key, value) in zip(keys, saved) { defaults.set(value, forKey: key) }
            Keychain.set(savedLegacy, for: AudiobookShelfService.legacyTokenKey)
            Keychain.set(nil, for: account.tokenKey)
            service.reload()
        }

        // This device signed in before several servers; the account list arrives already migrated.
        defaults.set(account.server.absoluteString, forKey: AudiobookShelfService.Defaults.server)
        defaults.set(account.username, forKey: AudiobookShelfService.Defaults.username)
        Keychain.set("token", for: AudiobookShelfService.legacyTokenKey)
        Keychain.set(nil, for: account.tokenKey)
        defaults.set(try JSONEncoder().encode([account]), forKey: AudiobookShelfService.accountsKey)

        service.reload()

        #expect(service.token(for: account) == "token")
        #expect(Keychain.get(account.tokenKey) == "token")
    }

    @Test("Catching up asks a server that gives no answer once, not again for every audiobook")
    func catchUpLeavesSilentServer() async throws {
        let store = SwiftDataController.shared
        await store.whenLoaded()
        let service = AudiobookShelfService.shared
        let books = (1...3).map { AudiobookModel(title: "Volume \($0)", duration: 3600) }
        let links = books.map { AudiobookShelfLinkModel(audiobookID: $0.id, itemID: "li_\($0.id)") }
        let sessions = books.map { ListeningSessionModel(book: $0, seconds: 60) }
        for book in books { store.context.insert(book) }
        for link in links { store.context.insert(link) }
        for session in sessions { store.context.insert(session) }
        service.linksDidChange()
        defer {
            for session in sessions { store.context.delete(session) }
            for link in links { store.context.delete(link) }
            for book in books { store.context.delete(book) }
            store.save()
            service.linksDidChange()
            service.pullAttempts = [:]
            service.reload()
        }

        func catchUp(with stub: StubServer) async -> [String] {
            let account = AudiobookShelfAccount(server: stub.url, username: "reader")
            service.accounts = [account]
            service.tokens = [account.id: "token"]
            // As if the last try was long ago.
            service.pullAttempts = [:]
            await stub.run { await service.sendAllSessions() }
            return stub.paths
        }

        #expect(await catchUp(with: StubServer { _ in .init(error: .timedOut) }).count == 1)
        // An error is an answer: it may be about that audiobook alone.
        let asked = await catchUp(with: StubServer { _ in .init(status: 500) })
        #expect(Set(asked) == Set(links.map { "/api/me/progress/\($0.itemID)" }))
    }
}
