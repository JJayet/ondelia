import LibraryModels
import SwiftUI
import Testing
import UIKit
@testable import Isora

/// The player over a window of its own, with a screen of one square in its place.
@MainActor
@Suite(.serialized)
struct PlayerPresenterTests {
    private let morph = PlayerMorph()
    private let window: UIWindow
    private let presenter: PlayerPresenterController

    init() throws {
        let scene = try #require(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
        presenter = PlayerPresenterController(morph: morph)
        window = UIWindow(windowScene: scene)
        let root = UIViewController()
        root.addChild(presenter)
        root.view.addSubview(presenter.view)
        presenter.didMove(toParent: root)
        window.rootViewController = root
        window.isHidden = false
        window.layoutIfNeeded()
    }

    private func show(_ id: UUID?) {
        presenter.show(id) { [morph] _ in
            AnyView(Color.blue.frame(width: 200, height: 200).background { PlayerCoverMarker(morph: morph) })
        }
    }

    private func isOpen() async -> Bool {
        await waitUntil(timeout: 10) {
            guard let player = presenter.player else { return false }
            return player.view.window != nil && !player.isBeingPresented
        }
    }

    @Test("Asked to close, the player goes and nobody is told what they already know")
    func closes() async {
        defer { window.isHidden = true }
        var dismissals = 0
        presenter.onDismiss = { dismissals += 1 }
        show(UUID())
        #expect(await isOpen())

        show(nil)
        #expect(await waitUntil(timeout: 10) { presenter.player == nil })
        #expect(window.rootViewController?.presentedViewController == nil)
        #expect(dismissals == 0)
    }

    @Test("Swiped away, the player says so, and opens again")
    func swipedAway() async {
        defer { window.isHidden = true }
        var dismissals = 0
        presenter.onDismiss = { dismissals += 1 }
        let id = UUID()
        show(id)
        #expect(await isOpen())

        // What a swipe ends in: a dismissal nobody asked the presenter for.
        presenter.player?.dismiss(animated: true)
        #expect(await waitUntil(timeout: 10) { presenter.player == nil })
        #expect(dismissals == 1)

        show(id)
        #expect(await isOpen())
    }

    @Test("Asked for again while it closes, the player comes back")
    func reopensWhileClosing() async {
        defer { window.isHidden = true }
        presenter.onDismiss = { Issue.record("Not swiped away") }
        let id = UUID()
        show(id)
        #expect(await isOpen())
        let first = presenter.player

        show(nil)
        #expect(await waitUntil(timeout: 10) { first?.isBeingDismissed == true || presenter.player == nil })
        show(id)
        #expect(await waitUntil(timeout: 10) { presenter.player != nil && presenter.player !== first })
        #expect(await isOpen())
    }

    @Test("Another screen in the way: the player waits for it to go")
    func waitsItsTurn() async throws {
        defer { window.isHidden = true }
        let root = try #require(window.rootViewController)
        let sheet = UIViewController()
        root.present(sheet, animated: false)
        show(UUID())
        try await Task.sleep(for: .milliseconds(300))
        #expect(presenter.player == nil)

        sheet.dismiss(animated: false)
        #expect(await isOpen())
    }

    @Test("The player's cover is where the player draws it, before it is ever on screen")
    func coverFrame() throws {
        defer { window.isHidden = true }
        let book = AudiobookModel(title: "Dune", author: "Frank Herbert", duration: 100)
        let router = PlayerRouter()
        let player = UIHostingController(
            rootView: PlayerView(openedBook: book)
                .environment(\.playerRouter, router)
                .environment(\.horizontalSizeClass, .compact)
        )
        player.view.frame = CGRect(x: 0, y: 0, width: 402, height: 874)

        let frame = try #require(router.morph.playerCoverFrame(in: player))
        #expect(abs(frame.width - frame.height) < 1)
        #expect(frame.width > 200)
        #expect(abs(frame.midX - 201) < 1)
    }

    @Test("The cover flies to the mini player in sight, whichever of the two bars that is")
    func miniCoverInSight() throws {
        defer { window.isHidden = true }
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
