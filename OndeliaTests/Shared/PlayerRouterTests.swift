import LibraryModels
import Testing
@testable import Isora

@MainActor
@Suite("Player router")
struct PlayerRouterTests {
    @Test("A page asked for from the player closes it")
    func pageClosesPlayer() {
        let router = PlayerRouter()
        let book = AudiobookModel(title: "Dune", author: "Frank Herbert", duration: 100)

        router.present(book)
        router.openPage(of: book)
        #expect(router.presented == nil)
        #expect(router.requestedPage == .book(book))

        router.present(book)
        router.openUpNext()
        #expect(router.presented == nil)
        #expect(router.requestedPage == .upNext)
    }
}
