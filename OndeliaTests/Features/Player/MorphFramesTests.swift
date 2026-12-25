import LibraryModels
import SwiftUI
import Testing
import UIKit
@testable import Isora

/// TEMPORARY: prints frames of the player opening and closing, to look at from CI's log.
@MainActor
@Suite(.serialized)
struct MorphFramesTests {
    private final class Recorder: NSObject {
        let window: UIWindow
        var shots: [(phase: String, time: Double, image: UIImage)] = []
        private var phase = ""
        private var start = 0.0
        private var link: CADisplayLink?

        init(window: UIWindow) { self.window = window }

        func record(_ phase: String) {
            stop()
            self.phase = phase
            start = CACurrentMediaTime()
            link = CADisplayLink(target: self, selector: #selector(tick))
            link?.add(to: .main, forMode: .common)
        }

        func stop() {
            link?.invalidate()
            link = nil
        }

        @objc private func tick() {
            guard shots.count(where: { $0.phase == phase }) < 90 else { return stop() }
            shoot(phase, at: CACurrentMediaTime() - start)
        }

        func shoot(_ phase: String, at time: Double = 0) {
            let size = CGSize(width: window.bounds.width / 2, height: window.bounds.height / 2)
            let format = UIGraphicsImageRendererFormat.default()
            format.scale = 1
            let image = UIGraphicsImageRenderer(size: size, format: format).image { _ in
                window.drawHierarchy(in: CGRect(origin: .zero, size: size), afterScreenUpdates: false)
            }
            shots.append((phase, time, image))
        }

        func printShots() {
            var last = Data()
            var printed: [String: Int] = [:]
            for shot in shots {
                guard let data = shot.image.jpegData(compressionQuality: 0.4), data != last else { continue }
                last = data
                let index = printed[shot.phase, default: 0]
                guard index < 26 else { continue }
                printed[shot.phase] = index + 1
                let name = "\(shot.phase)-\(String(format: "%02d-%04dms", index, Int(shot.time * 1000)))"
                var rest = Substring(data.base64EncodedString())
                var part = 0
                while !rest.isEmpty {
                    print("MORPHFRAME|\(name)|\(part)|\(rest.prefix(900))|")
                    rest = rest.dropFirst(900)
                    part += 1
                }
            }
        }
    }

    private struct Tabs: View {
        let router: PlayerRouter
        var body: some View {
            TabView {
                Tab("Library", systemImage: "books.vertical.fill") {
                    List(0..<40, id: \.self) { Text(verbatim: "Row \($0)") }
                }
                Tab("Settings", systemImage: "gear") { Text(verbatim: "Settings") }
            }
            .background { PlayerPresenter(router: router, morphs: true) { _ in MorphFramesTests.player(router) } }
            .tabViewBottomAccessory { MiniPlayerBar(morph: router.morph) }
        }
    }

    private static func player(_ router: PlayerRouter) -> some View {
        PlayerView(openedBook: GlobalAudioManager.shared.currentAudiobook ?? AudiobookModel(title: "None"))
            .environment(\.playerRouter, router)
    }

    private static func coverData() -> Data? {
        let size = CGSize(width: 600, height: 600)
        return UIGraphicsImageRenderer(size: size).image { context in
            UIColor.orange.setFill()
            context.fill(CGRect(origin: .zero, size: size))
            UIColor.blue.setFill()
            context.fill(CGRect(x: 0, y: 0, width: 300, height: 300))
            ("DUNE" as NSString).draw(
                at: CGPoint(x: 120, y: 330),
                withAttributes: [.font: UIFont.boldSystemFont(ofSize: 130), .foregroundColor: UIColor.white]
            )
        }.jpegData(compressionQuality: 0.8)
    }

    private func windowScene() throws -> UIWindowScene {
        try #require(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
    }

    private func loadBook() -> AudiobookModel {
        let book = AudiobookModel(title: "Dune, the First Book of the Saga, Volume 1", author: "Frank Herbert", duration: 40_000)
        book.coverImageData = Self.coverData()
        _ = CoverImageCache.image(for: book)
        GlobalAudioManager.shared.currentAudiobook = book
        GlobalAudioManager.shared.playbackState = .paused
        return book
    }

    private func presenter(in controller: UIViewController?) -> PlayerPresenterController? {
        guard let controller else { return nil }
        if let found = controller as? PlayerPresenterController { return found }
        return controller.children.lazy.compactMap { presenter(in: $0) }.first
    }

    @Test("Frames")
    func frames() async throws {
        let scene = try windowScene()
        let audio = GlobalAudioManager.shared
        let before = (audio.currentAudiobook, audio.playbackState)
        let book = loadBook()
        defer { (audio.currentAudiobook, audio.playbackState) = before }

        let router = PlayerRouter()
        let morph = router.morph
        let window = UIWindow(windowScene: scene)
        window.rootViewController = UIHostingController(rootView: Tabs(router: router))
        window.makeKeyAndVisible()
        defer { window.isHidden = true }
        try await Task.sleep(for: .seconds(2))
        let recorder = Recorder(window: window)
        func note(_ when: String) {
            for side in [PlayerMorph.Side.expandedBar, .inlineBar, .player] {
                for part in [PlayerMorph.Part.bar, .cover, .title] {
                    guard let frame = morph.frame(of: part, on: side, in: window) else { continue }
                    print("MORPHINFO|\(when) \(side) \(part) \(frame)")
                }
            }
            print("MORPHINFO|\(when) in sight \(String(describing: morph.barInSight)) flying \(morph.isFlying)")
        }
        note("before")
        recorder.shoot("0-before")

        recorder.record("1-open")
        router.present(book)
        try await Task.sleep(for: .seconds(3))
        recorder.stop()
        recorder.shoot("2-opened")
        note("opened")

        let pull = try #require(presenter(in: window.rootViewController)?.startPull())
        for distance in [0, 40, 80, 140, 200, 260, 320, 380, 440, 500, 540] {
            pull.pull(by: CGFloat(distance))
            try await Task.sleep(for: .milliseconds(400))
            if distance == 0 { note("pulled") }
            recorder.shoot("3-pull-\(String(format: "%03d", distance))")
        }
        pull.pull(by: 60)
        try await Task.sleep(for: .milliseconds(200))
        recorder.record("4-back")
        pull.release(velocity: 0)
        try await Task.sleep(for: .seconds(3))
        recorder.stop()
        recorder.shoot("5-back")

        recorder.record("6-close")
        router.presented = nil
        try await Task.sleep(for: .seconds(3))
        recorder.stop()
        recorder.shoot("7-closed")
        note("closed")
        recorder.printShots()
    }
}
