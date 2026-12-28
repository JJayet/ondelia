import LibraryModels
import SwiftUI
import Testing
import UIKit
@testable import Isora

/// The player over a window of its own, asked for through the router as the app does. Both it and
/// the mini player are stand-ins: a square for the cover and a name.
@MainActor
@Suite(.serialized)
struct PlayerPresenterTests {
    private struct Bar: View {
        let morph: PlayerMorph

        var body: some View {
            HStack {
                Color.blue.frame(width: 40, height: 40).flies(.cover, on: .expandedBar, with: morph)
                PlayerTitle(title: "Dune", isInMiniPlayer: true).flies(.title, on: .expandedBar, with: morph)
                Spacer()
            }
            .frame(height: 48)
            .flies(.bar, on: .expandedBar, with: morph)
        }
    }

    private struct Player: View {
        let book: AudiobookModel
        let morph: PlayerMorph

        var body: some View {
            VStack {
                PlayerTitle(title: "Dune").flies(.title, on: .player, with: morph)
                Color.blue.frame(width: 300, height: 300).flies(.cover, on: .player, showing: book, with: morph)
                Spacer()
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(.black)
        }
    }

    private let router = PlayerRouter()
    private let window: UIWindow
    private let book = AudiobookModel(title: "Dune", author: "Frank Herbert", duration: 100)

    init() throws {
        let scene = try #require(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
        window = UIWindow(windowScene: scene)
        window.isHidden = false
    }

    private func showTabs(withBar: Bool = true) {
        window.rootViewController = UIHostingController(rootView: VStack { [router, book] in
            Spacer()
            if withBar { Bar(morph: router.morph) }
            PlayerPresenter(router: router, morphs: true) { _ in Player(book: book, morph: router.morph) }
                .frame(width: 0, height: 0)
        })
        window.layoutIfNeeded()
    }

    private var player: UIViewController? { window.rootViewController?.presentedViewController }

    private var presenter: PlayerPresenterController? {
        func find(in controller: UIViewController?) -> PlayerPresenterController? {
            guard let controller else { return nil }
            if let found = controller as? PlayerPresenterController { return found }
            return controller.children.lazy.compactMap { find(in: $0) }.first
        }
        return find(in: window.rootViewController)
    }

    /// Open and at rest, with nothing left of the flight.
    private func isOpen() async -> Bool {
        await waitUntil(timeout: 10) {
            guard let player, let view = player.viewIfLoaded, view.window != nil else { return false }
            return !player.isBeingPresented && !player.isBeingDismissed
                && view.layer.mask == nil && !router.morph.isFlying
        }
    }

    private func isGone() async -> Bool { await waitUntil(timeout: 10) { player == nil } }

    @Test("The player opens, and closes when the router says so", arguments: [true, false])
    func closes(withBar: Bool) async {
        defer { window.isHidden = true }
        showTabs(withBar: withBar)
        router.present(book)
        #expect(await isOpen())

        router.presented = nil
        #expect(await isGone())
        #expect(!router.morph.isFlying)
        #expect(router.morph.showsControls)
    }

    @Test("The player wears the appearance chosen in the app, and changes with it")
    func wearsTheme() async {
        let theme = ThemeManager.shared.currentTheme
        defer {
            ThemeManager.shared.currentTheme = theme
            window.isHidden = true
        }
        ThemeManager.shared.currentTheme = .dark
        showTabs()
        router.present(book)
        #expect(await isOpen())
        #expect(player?.traitCollection.userInterfaceStyle == .dark)

        ThemeManager.shared.currentTheme = .light
        #expect(await waitUntil { player?.traitCollection.userInterfaceStyle == .light })
    }

    @Test("Asked for again while it closes, the player comes back")
    func reopensWhileClosing() async {
        defer { window.isHidden = true }
        showTabs()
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
        showTabs()
        let sheet = UIViewController()
        window.rootViewController?.present(sheet, animated: false)
        router.present(book)
        try await Task.sleep(for: .milliseconds(300))
        #expect(player === sheet)

        sheet.dismiss(animated: false)
        #expect(await waitUntil(timeout: 10) { player != nil && player !== sheet })
        #expect(await isOpen())
    }

    @Test("Pulled down and flicked, the player goes and the router hears of it")
    func flickedAway() async throws {
        defer { window.isHidden = true }
        showTabs()
        router.present(book)
        #expect(await isOpen())

        let pull = try #require(presenter?.startPull())
        pull.pull(by: 60)
        #expect(await waitUntil(timeout: 10) { router.morph.isFlying })
        pull.release(velocity: 900)
        #expect(await isGone())
        #expect(await waitUntil { router.presented == nil })

        router.present(book)
        #expect(await isOpen())
    }

    @Test("Under a finger, the player is cut down without a view of ours inside SwiftUI's")
    func cutDown() async throws {
        defer { window.isHidden = true }
        showTabs()
        router.present(book)
        #expect(await isOpen())
        let view = try #require(player?.view)

        let pull = try #require(presenter?.startPull())
        pull.pull(by: 60)
        #expect(await waitUntil(timeout: 10) {
            guard let shown = view.layer.mask?.presentation() else { return false }
            return shown.frame.height < view.bounds.height - 1
        })
        #expect((view.layer.mask?.delegate as? UIView)?.superview == nil)
        pull.release(velocity: 900)
        #expect(await isGone())
    }

    @Test("Pulled a little and let go, the player goes back up and can be pulled again")
    func letGo() async throws {
        defer { window.isHidden = true }
        showTabs()
        router.present(book)
        #expect(await isOpen())

        for _ in 0..<2 {
            let pull = try #require(presenter?.startPull())
            pull.pull(by: 60)
            #expect(await waitUntil(timeout: 10) { router.morph.isFlying })
            pull.release(velocity: 0)
            #expect(await isOpen())
            #expect(router.presented?.id == book.id)
            // The presenter lets go of the pull just after the player is back in place.
            try await Task.sleep(for: .milliseconds(200))
        }
    }

    @Test("Let go before the player has even moved, it still ends up somewhere")
    func flickedAtOnce() async throws {
        defer { window.isHidden = true }
        showTabs()
        router.present(book)
        #expect(await isOpen())

        let pull = try #require(presenter?.startPull())
        pull.release(velocity: 900)
        #expect(await isGone())
    }

    @Test("A flick decides by its direction, a slow release by how far down the player is")
    func letGoDecides() {
        #expect(PlayerTransition.closes(progress: 0.05, velocity: 900))
        #expect(!PlayerTransition.closes(progress: 0.8, velocity: -900))
        #expect(!PlayerTransition.closes(progress: 0.2, velocity: 50))
        #expect(PlayerTransition.closes(progress: 0.5, velocity: 0))
    }

    @Test("The player flies to the mini player in sight, whichever of the two bars that is")
    func barInSight() {
        defer { window.isHidden = true }
        let morph = PlayerMorph()
        let root = UIView(frame: window.bounds)
        window.addSubview(root)
        func bar(on side: PlayerMorph.Side) -> UIView {
            let (holder, marker) = (UIView(), UIView(frame: CGRect(x: 0, y: 700, width: 300, height: 48)))
            holder.addSubview(marker)
            root.addSubview(holder)
            morph.mark(.bar, on: side, with: marker)
            return holder
        }
        let expanded = bar(on: .expandedBar), inline = bar(on: .inlineBar)
        #expect(morph.barInSight == .expandedBar)
        #expect(morph.frame(of: .bar, on: .expandedBar, in: window)?.minY == 700)

        expanded.alpha = 0
        #expect(morph.barInSight == .inlineBar)

        inline.removeFromSuperview()
        #expect(morph.barInSight == nil)
    }

    @Test("A copy of the mini player that turns out to be the tab bar's leaves the other its place")
    func copyMovesIntoTabBar() {
        defer { window.isHidden = true }
        let morph = PlayerMorph()
        let (hidden, bar) = (UIView(), UIView(frame: CGRect(x: 0, y: 700, width: 300, height: 48)))
        let copy = UIView(frame: CGRect(x: 0, y: 780, width: 200, height: 40))
        hidden.alpha = 0
        hidden.addSubview(copy)
        for view in [hidden, bar] { window.addSubview(view) }

        morph.mark(.bar, on: .expandedBar, with: bar)
        morph.mark(.bar, on: .expandedBar, with: copy)
        #expect(morph.barInSight == .expandedBar)
        #expect(morph.frame(of: .bar, on: .expandedBar, in: window)?.minY == 700)

        morph.mark(.bar, on: .inlineBar, with: copy)
        #expect(morph.barInSight == .expandedBar)
        #expect(morph.frame(of: .bar, on: .inlineBar, in: window)?.minY == 780)
    }
}
