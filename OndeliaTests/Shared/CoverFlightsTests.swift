@testable import Isora
import SwiftUI
import Testing
import UIKit

@Suite("Covers that fly", .serialized)
@MainActor
struct CoverFlightsTests {
    private static let start = CoverSpot(spot: .shelf, cover: "flight-test")
    private static let end = CoverSpot(spot: .hero, cover: "flight-test")
    private let window: UIWindow

    init() throws {
        let scene = try #require(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
        window = UIWindow(windowScene: scene)
        window.isHidden = false
    }

    private func show(_ places: [CoverSpot]) {
        window.rootViewController = UIHostingController(rootView: VStack {
            ForEach(Array(places.enumerated()), id: \.offset) { _, place in
                Color.red.frame(width: 60, height: 60).coverPlace(place, cornerRadius: 4) { _ in AnyView(Color.red) }
            }
        })
        window.layoutIfNeeded()
    }

    private var landings: [CoverMark] { CoverFlights.shared.marks(in: window) { $0 == Self.end } }
    private var hidden: Int { landings.count { $0.isHidden } }

    @Test("Shown twice where it lands, a cover is there in both places in the end")
    func landsWhereItIsShownTwice() async {
        defer { window.isHidden = true }
        show([Self.start])
        CoverFlights.shared.fly(from: Self.start, to: Self.end, along: .init(duration: 0.2))
        show([Self.end, Self.end])
        #expect(landings.count == 2)
        #expect(hidden > 0)
        #expect(await waitUntil { landings.count == 2 && hidden == 0 })
    }

    @Test("One that comes too late for its flight is simply there")
    func comesTooLate() async {
        defer { window.isHidden = true }
        show([Self.start])
        CoverFlights.shared.fly(from: Self.start, to: Self.end, along: .init(duration: 0.2))
        try? await Task.sleep(for: .milliseconds(400))
        show([Self.end])
        #expect(landings.count == 1)
        #expect(hidden == 0)
    }
}
