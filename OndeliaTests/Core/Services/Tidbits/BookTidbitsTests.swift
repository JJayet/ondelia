import Foundation
@testable import Isora
import LibraryModels
import Synchronization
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

        private func store(search: TidbitSearch? = nil) -> BookTidbits {
            BookTidbits(defaults: defaults, folder: folder, mind: { nil }, search: { search })
        }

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
            #expect(servers.flatMap(\.requests).isEmpty)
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

        @Test("Asked again while it is being looked up, it is the same lookup to wait for")
        func underway() async throws {
            let store = store()
            store.setOn(true)
            let server = try #require(servers.first)
            let (first, second) = await server.run {
                let tasks = (store.look(around: audiobook), store.look(around: audiobook))
                await tasks.1?.value
                return tasks
            }
            #expect(first != nil && first == second)
            #expect(store.tidbits(around: audiobook)?.author != nil)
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

        @Test("Once ChatGPT is connected it is asked too, once, and Wikipedia is not asked again")
        func search() async throws {
            let store = store()
            store.setOn(true)
            #expect(try await look(store))
            let asked = servers.flatMap(\.requests).count

            let connected = self.store(search: TidbitSearch(language: "French") { _ in
                .init(
                    text: #"{"book": [{"text": "Le roman a été enregistré en deux semaines.", "url": "https://example.com/a"}]}"#,
                    pages: [URL(string: "https://example.com/a")].compactMap { $0 }
                )
            })
            #expect(try await look(connected))
            #expect(connected.tidbits(around: audiobook)?.lines.count == 1)
            #expect(connected.tidbits(around: audiobook)?.author?.name == "Jules Verne")
            #expect(try await !look(connected))
            #expect(servers.flatMap(\.requests).count == asked)
        }

        @Test("With nothing left on the plan, what Wikipedia has stays, and the next audiobook does not ask")
        func limit() async throws {
            let count = Mutex(0)
            let store = store(search: TidbitSearch(language: "French") { _ in
                count.withLock { $0 += 1 }
                throw ChatGPTFailure.limitReached
            })
            store.setOn(true)
            #expect(try await look(store))
            #expect(store.tidbits(around: audiobook)?.author?.name == "Jules Verne")
            audiobook.title = "L'Île mystérieuse"
            #expect(try await look(store))
            #expect(store.tidbits(around: audiobook)?.author != nil)
            #expect(count.withLock { $0 } == 1)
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
