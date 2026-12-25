import Foundation
@testable import Isora
import LibraryModels
import Testing

extension WikimediaTests {
    @Suite("Tidbits: what is kept")
    @MainActor
    struct BookTidbitsTests {
        private let folder = URL.temporaryDirectory.appending(path: "Tidbits-\(UUID().uuidString)")
        private let defaults: UserDefaults
        private let audiobook = AudiobookModel(title: "Vingt mille lieues sous les mers", author: "Jules Verne")
        private let servers = FakeWikimedia.hosts.map { host in
            StubServer(host: host) { request in
                request.url.flatMap(FakeWikimedia.answer).map { .init(body: $0) } ?? .init(status: 404)
            }
        }

        init() throws {
            defaults = try #require(UserDefaults(suiteName: "tidbits-\(UUID().uuidString)"))
        }

        private func store() -> BookTidbits { BookTidbits(defaults: defaults, folder: folder) { nil } }

        private func look(_ store: BookTidbits) async throws -> Bool {
            let server = try #require(servers.first)
            return await server.run {
                guard let task = store.look(around: audiobook) else { return false }
                await task.value
                return true
            }
        }

        @Test("Nothing is asked before the listener says yes, nor after they say no")
        func off() async throws {
            let store = store()
            #expect(store.isOn == nil)
            #expect(try await !look(store))
            store.setOn(false)
            #expect(try await !look(store))
            #expect(servers.allSatisfy(\.requests.isEmpty))
            #expect(self.store().isOn == false)
        }

        @Test("An audiobook is looked up once, and again under another title")
        func once() async throws {
            let store = store()
            store.setOn(true)
            #expect(try await look(store))
            #expect(store.tidbits(around: audiobook)?.author?.name == "Jules Verne")

            // The next launch reads what this one kept.
            let next = self.store()
            #expect(try await !look(next))
            #expect(next.tidbits(around: audiobook) == store.tidbits(around: audiobook))

            audiobook.title = "L'Île mystérieuse"
            #expect(next.tidbits(around: audiobook) == nil)
            #expect(try await look(next))
            #expect(next.tidbits(around: audiobook)?.author != nil)
        }

        @Test("Switched off, what was found is forgotten")
        func forgotten() async throws {
            let store = store()
            store.setOn(true)
            #expect(try await look(store))
            store.setOn(false)
            #expect(store.tidbits(around: audiobook) == nil)
            #expect(!FileManager.default.fileExists(atPath: folder.path))
        }

        @Test("Without an author there is nothing to look for")
        func noAuthor() async throws {
            let store = store()
            store.setOn(true)
            audiobook.author = nil
            #expect(try await !look(store))
        }
    }
}
