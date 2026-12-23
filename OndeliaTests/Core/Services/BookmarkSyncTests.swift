import AudiobookShelfClient
import Foundation
import Testing
@testable import Isora

@Suite("Bookmarks between the Library and a server")
struct BookmarkSyncTests {
    private typealias Entry = BookmarkSync.Entry

    @Test("What only one side has goes to the other, matched by the second")
    func exchangesNewOnes() {
        let plan = BookmarkSync.plan(
            here: [Entry(time: 60.7, title: "Mine"), Entry(time: 90.2, title: "Both")],
            there: [Entry(time: 90, title: "Both"), Entry(time: 120, title: "Theirs")],
            memory: .init()
        )
        #expect(plan.send == [Entry(time: 60.7, title: "Mine")])
        #expect(plan.addHere == [Entry(time: 120, title: "Theirs")])
        #expect(plan.removeHere.isEmpty)
        #expect(plan.removeThere.isEmpty)
        #expect(plan.agreed == [60: "Mine", 90: "Both", 120: "Theirs"])
    }

    @Test("A bookmark removed on one side goes from the other")
    func removals() {
        let agreed = [60: "A", 90: "B"]
        let onServer = BookmarkSync.plan(
            here: [Entry(time: 60, title: "A"), Entry(time: 90, title: "B")],
            there: [Entry(time: 60, title: "A")],
            memory: .init(agreed: agreed)
        )
        #expect(onServer.removeHere == [90])
        #expect(onServer.send.isEmpty)
        #expect(onServer.agreed == [60: "A"])

        let byListener = BookmarkSync.plan(
            here: [Entry(time: 60, title: "A")],
            there: [Entry(time: 60, title: "A"), Entry(time: 90.5, title: "B")],
            memory: .init(agreed: agreed, removed: [90])
        )
        // At the server's own time: that is how it finds it.
        #expect(byListener.removeThere == [Entry(time: 90.5, title: "B")])
        #expect(byListener.addHere.isEmpty)
        #expect(byListener.agreed == [60: "A"])
    }

    /// iCloud can bring the audiobook before its bookmarks, on a new device or after a repair.
    @Test("A bookmark missing here that nobody removed here is left alone on the server")
    func missingIsNotRemoved() {
        let plan = BookmarkSync.plan(here: [], there: [Entry(time: 60, title: "A")], memory: .init(agreed: [60: "A"]))
        #expect(plan == BookmarkSync.Plan(agreed: [60: "A"]))
    }

    @Test("A new title wins over the one agreed on; without one, the server's does")
    func titles() {
        func plan(agreed: [Int: String]) -> BookmarkSync.Plan {
            BookmarkSync.plan(
                here: [Entry(time: 60.4, title: "Here")], there: [Entry(time: 60, title: "There")],
                memory: .init(agreed: agreed)
            )
        }
        #expect(plan(agreed: [60: "There"]).send == [Entry(time: 60, title: "Here")])
        #expect(plan(agreed: [60: "There"]).agreed == [60: "Here"])
        #expect(plan(agreed: [60: "Here"]).renameHere == [60: "There"])
        #expect(plan(agreed: [:]).renameHere == [60: "There"])
    }

    @Test("Once done, the same exchange has nothing left to do")
    func settles() {
        let here = [Entry(time: 60.7, title: "Mine")]
        let first = BookmarkSync.plan(here: here, there: [], memory: .init())
        let second = BookmarkSync.plan(here: here, there: first.send, memory: .init(agreed: first.agreed))
        #expect(second == BookmarkSync.Plan(agreed: [60: "Mine"]))
    }

    @Test("Times no bookmark can have do not trap")
    func oddTimes() {
        #expect(BookmarkSync.second(.nan) == 0)
        #expect(BookmarkSync.second(-3) == 0)
        #expect(BookmarkSync.second(.infinity) == 0)
        #expect(BookmarkSync.second(1e300) == Int(Int32.max))
    }

    @Test("Bookmarks are saved and removed the way the server wants")
    func requests() async throws {
        let stub = StubServer { request in .init(status: request.httpMethod == "DELETE" ? 404 : 200, body: "{}") }
        try await stub.run {
            try await AudiobookShelfAPI.saveBookmark(server: stub.url, token: "t", item: "i", time: 60.5, title: "A")
            // Gone already: nothing went wrong.
            try await AudiobookShelfAPI.removeBookmark(server: stub.url, token: "t", item: "i", time: 60)
            try await AudiobookShelfAPI.removeBookmark(server: stub.url, token: "t", item: "i", time: 60.5)
        }
        #expect(stub.requests.map(\.httpMethod) == ["POST", "DELETE", "DELETE"])
        #expect(stub.paths == ["/api/me/item/i/bookmark", "/api/me/item/i/bookmark/60", "/api/me/item/i/bookmark/60.5"])
    }
}
