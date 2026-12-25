import LibraryModels
import SwiftUI
import Testing
import UIKit
@testable import Isora

/// The app's own tabs in a window of their own, before any audiobook is loaded: the mini player
/// comes later, as it does when the app is opened.
@MainActor
final class TabsInWindow {
    let window: UIWindow
    let book = AudiobookModel(title: "Dune, the First Book of the Saga", author: "Frank Herbert", duration: 40_000)

    private let audio = GlobalAudioManager.shared
    private let store = SwiftDataController.shared
    private let defaults = UserDefaults.standard
    private let settings: [String: Any?]

    init() async throws {
        let scene = try #require(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
        window = UIWindow(windowScene: scene)
        // Neither the welcome screens nor what is new in this version over the tabs.
        let seen: [String: Any] = [OnboardingView.completedKey: true, WhatsNew.seenKey: WhatsNew.version]
        settings = seen.keys.reduce(into: [:]) { $0[$1] = .some(UserDefaults.standard.object(forKey: $1)) }
        for (key, value) in seen { defaults.set(value, forKey: key) }

        await store.whenLoaded()
        audio.unload()
        // The player looks the audiobook up in the library.
        store.context.insert(book)
        window.rootViewController = UIHostingController(rootView: MainTabView().modelContainer(store.container))
        window.makeKeyAndVisible()
        try #require(await waitUntil(timeout: 10) { self.presenter != nil })
    }

    func close() {
        window.isHidden = true
        window.rootViewController = nil
        audio.currentAudiobook = nil
        audio.playbackState = .stopped
        store.context.delete(book)
        store.save()
        for (key, value) in settings { defaults.set(value, forKey: key) }
    }

    func loadBook() {
        audio.currentAudiobook = book
        audio.playbackState = .paused
    }

    var presenter: PlayerPresenterController? {
        func find(in controller: UIViewController?) -> PlayerPresenterController? {
            guard let controller else { return nil }
            if let found = controller as? PlayerPresenterController { return found }
            return controller.children.lazy.compactMap { find(in: $0) }.first
        }
        return find(in: window.rootViewController)
    }

    /// Open and at rest.
    func playerOpens() async -> Bool {
        await waitUntil(timeout: 10) {
            guard let player = window.rootViewController?.presentedViewController else { return false }
            return player.view.window != nil && !player.isBeingPresented && !player.isBeingDismissed
        }
    }

    func playerCloses() async -> Bool {
        await waitUntil(timeout: 10) { window.rootViewController?.presentedViewController == nil }
    }
}

@MainActor
@Suite("Main tabs", .serialized)
struct MainTabViewTests {
    @Test("The player flies to the mini player of an audiobook loaded after the tabs")
    func playerFliesToMiniPlayer() async throws {
        let tabs = try await TabsInWindow()
        defer { tabs.close() }
        let router = try #require(tabs.presenter?.router)
        #expect(router.morph.barInSight == nil)

        tabs.loadBook()
        try #require(await waitUntil(timeout: 10) { router.morph.barInSight != nil })
        #expect(router.morph.frame(of: .cover, on: .expandedBar, in: tabs.window) != nil)

        router.present(tabs.book)
        try #require(await tabs.playerOpens())

        // Held under a finger, it stays where it is: flying, or sliding for want of a place to go.
        let pull = try #require(tabs.presenter?.startPull())
        #expect(await waitUntil(timeout: 10) { router.morph.isFlying })
        pull.release(velocity: 1000)
        #expect(await tabs.playerCloses())
        #expect(!router.morph.isFlying)
    }
}
