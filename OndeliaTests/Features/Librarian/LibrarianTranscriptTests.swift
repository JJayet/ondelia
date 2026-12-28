@testable import Isora
import SwiftUI
import Testing
import UIKit

@Suite("The Librarian: what was said, on screen", .serialized)
@MainActor
struct LibrarianTranscriptTests {
    private static let keyboard: CGFloat = 306
    private static let whole: CGFloat = 560

    private let window: UIWindow

    init() throws {
        let scene = try #require(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
        window = UIWindow(windowScene: scene)
        window.isHidden = false
    }

    private var scrollView: UIScrollView? {
        func find(in view: UIView) -> UIScrollView? { view as? UIScrollView ?? view.subviews.lazy.compactMap(find).first }
        return find(in: window)
    }

    /// How far under the top of the screen the last message starts: it is as tall as the whole one, at the end.
    private var lastMessage: CGFloat? {
        scrollView.map { $0.contentSize.height - 1 - Self.whole - $0.contentOffset.y }
    }

    @Test("The last message stays at the top as the keyboard comes and goes, right under the opening question")
    func keyboard() async throws {
        let conversation = LibrarianConversation.shared
        conversation.open(.init(id: UUID(), date: Date(), turns: [.init(message: "Tired", say: "Here.", taste: nil, offer: nil)]))
        let controller = UIHostingController(rootView: LibrarianTranscript(isBeside: false, margin: 20, shownTurn: nil) { _ in })
        controller.safeAreaRegions = []
        window.rootViewController = controller
        defer {
            window.isHidden = true
            conversation.startOver()
        }
        var question: CGFloat?
        for height in [Self.whole, Self.keyboard, Self.whole] {
            window.frame = CGRect(x: 0, y: 0, width: 402, height: height)
            window.layoutIfNeeded()
            try await Task.sleep(for: .seconds(1))
            let scrollView = try #require(scrollView)
            #expect(scrollView.bounds.height == height)
            let lastMessage = try #require(lastMessage)
            #expect(abs(lastMessage) < 2, "at \(height) high, of \(scrollView.contentSize.height)")
            question = question ?? scrollView.contentOffset.y
            // The question alone is above it, and no empty screen.
            #expect(scrollView.contentOffset.y == question, "at \(height) high")
        }
    }
}
