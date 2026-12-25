import LibraryModels
import SwiftUI
import Testing
import UIKit
@testable import Isora

/// The player over a window of its own, asked for through the router as the app does.
@MainActor
@Suite(.serialized)
struct PlayerPresenterTests {
    private let router = PlayerRouter()
    private let window: UIWindow
    private let book = AudiobookModel(title: "Dune", author: "Frank Herbert", duration: 100)

    init() throws {
        let scene = try #require(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
        window = UIWindow(windowScene: scene)
        window.rootViewController = UIHostingController(rootView: Color.white.background { [router] in
            PlayerPresenter(router: router, zooms: true) { _ in Color.blue }
        })
        window.isHidden = false
        window.layoutIfNeeded()
    }

    private var player: UIViewController? { window.rootViewController?.presentedViewController }

    private func isOpen() async -> Bool {
        await waitUntil(timeout: 10) { player?.viewIfLoaded?.window != nil && player?.isBeingPresented == false }
    }

    private func isGone() async -> Bool { await waitUntil(timeout: 10) { player == nil } }

    @Test("The player opens, and closes when the router says so")
    func closes() async {
        defer { window.isHidden = true }
        router.present(book)
        #expect(await isOpen())

        router.presented = nil
        #expect(await isGone())
    }

    @Test("Swiped away, the player tells the router, and opens again")
    func swipedAway() async {
        defer { window.isHidden = true }
        router.present(book)
        #expect(await isOpen())

        // What a swipe ends in: a dismissal the router did not ask for.
        player?.dismiss(animated: true)
        #expect(await isGone())
        #expect(await waitUntil { router.presented == nil })

        router.present(book)
        #expect(await isOpen())
    }

    @Test("Asked for again while it closes, the player comes back")
    func reopensWhileClosing() async {
        defer { window.isHidden = true }
        router.present(book)
        #expect(await isOpen())
        let first = player

        router.presented = nil
        #expect(await waitUntil(timeout: 10) { first?.isBeingDismissed == true || player == nil })
        router.present(book)
        #expect(await waitUntil(timeout: 10) { player != nil && player !== first })
        #expect(await isOpen())
        #expect(router.presented?.id == book.id)
    }

    @Test("Another screen in the way: the player waits for it to go")
    func waitsItsTurn() async throws {
        defer { window.isHidden = true }
        let sheet = UIViewController()
        window.rootViewController?.present(sheet, animated: false)
        router.present(book)
        try await Task.sleep(for: .milliseconds(300))
        #expect(player === sheet)

        sheet.dismiss(animated: false)
        #expect(await waitUntil(timeout: 10) { player != nil && player !== sheet })
        #expect(await isOpen())
    }

    @Test("The player's cover is where the player draws it, as soon as the player is on screen")
    func coverFrame() throws {
        defer { window.isHidden = true }
        let player = UIHostingController(
            rootView: PlayerView(openedBook: book)
                .environment(\.playerRouter, router)
                .environment(\.horizontalSizeClass, .compact)
        )
        window.rootViewController = player

        let frame = try #require(router.morph.playerCoverFrame(in: player))
        #expect(abs(frame.width - frame.height) < 1)
        #expect(frame.width > 200)
        #expect(abs(frame.midX - player.view.bounds.midX) < 1)
    }

    @Test("The cover flies to the mini player in sight, whichever of the two bars that is")
    func miniCoverInSight() throws {
        defer { window.isHidden = true }
        let morph = PlayerMorph()
        let root = try #require(window.rootViewController?.view)
        func cover(isInline: Bool) -> UIView {
            let bar = UIView(frame: CGRect(x: 0, y: 700, width: 300, height: 48))
            let cover = UIView(frame: CGRect(x: 4, y: 4, width: 40, height: 40))
            bar.addSubview(cover)
            root.addSubview(bar)
            morph.setMiniCover(cover, isInline: isInline)
            return cover
        }
        let expanded = cover(isInline: false), inline = cover(isInline: true)
        #expect(morph.miniCover === expanded)

        expanded.superview?.alpha = 0
        #expect(morph.miniCover === inline)

        // UIKit hides the cover that flies: it is in sight all the same.
        inline.isHidden = true
        #expect(morph.miniCover === inline)
    }
}
