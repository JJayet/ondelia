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
            let time = CACurrentMediaTime() - start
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
        var zoomsWithSwiftUI = false
        @Namespace private var namespace
        var body: some View {
            @Bindable var router = router
            let tabs = TabView {
                Tab("Library", systemImage: "books.vertical.fill") {
                    List(0..<40, id: \.self) { Text(verbatim: "Row \($0)") }
                }
                Tab("Settings", systemImage: "gear") { Text(verbatim: "Settings") }
            }
            if zoomsWithSwiftUI {
                tabs.fullScreenCover(item: $router.presented) { _ in
                    MorphFramesTests.player(router).navigationTransition(.zoom(sourceID: "BAR", in: namespace))
                }
                .tabViewBottomAccessory { MiniPlayerBar().matchedTransitionSource(id: "BAR", in: namespace) }
            } else {
                tabs.background { PlayerPresenter(router: router, zooms: true) { _ in MorphFramesTests.player(router) } }
                    .tabViewBottomAccessory { MiniPlayerBar(morph: router.morph) }
            }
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

    @Test("Frames")
    func frames() async throws {
        let scene = try windowScene()
        let audio = GlobalAudioManager.shared
        let before = (audio.currentAudiobook, audio.playbackState)
        let book = loadBook()
        defer { (audio.currentAudiobook, audio.playbackState) = before }

        for (name, usesSwiftUI, speed) in [("A", false, Float(1)), ("S", false, 0.25), ("B", true, 1)] {
            let router = PlayerRouter()
            let window = UIWindow(windowScene: scene)
            window.rootViewController = UIHostingController(rootView: Tabs(router: router, zoomsWithSwiftUI: usesSwiftUI))
            window.makeKeyAndVisible()
            defer { window.isHidden = true }
            try await Task.sleep(for: .seconds(2))
            var view = router.morph.miniCover
            while name == "A", let current = view {
                print("MORPHINFO|chain \(type(of: current)) \(current.convert(current.bounds, to: nil)) alpha \(current.alpha)")
                view = current.superview
            }

            let recorder = Recorder(window: window)
            window.layer.speed = speed
            recorder.record("\(name)1-open")
            router.present(book)
            try await Task.sleep(for: .seconds(speed == 1 ? 2 : 5))
            print("MORPHINFO|\(name) presented \(String(describing: window.rootViewController?.presentedViewController))")
            recorder.record("\(name)2-close")
            router.presented = nil
            try await Task.sleep(for: .seconds(speed == 1 ? 2 : 5))
            print("MORPHINFO|\(name) after \(String(describing: window.rootViewController?.presentedViewController))")
            recorder.stop()
            recorder.printShots()
        }
    }

    /// The whole bar as the source, laid so that its cover falls on the player's.
    @Test("Frames, from the whole bar")
    func framesFromTheBar() async throws {
        let scene = try windowScene()
        let audio = GlobalAudioManager.shared
        let before = (audio.currentAudiobook, audio.playbackState)
        _ = loadBook()
        defer { (audio.currentAudiobook, audio.playbackState) = before }

        let router = PlayerRouter()
        let window = UIWindow(windowScene: scene)
        window.rootViewController = UIHostingController(rootView: Tabs(router: router))
        window.makeKeyAndVisible()
        defer { window.isHidden = true }
        try await Task.sleep(for: .seconds(2))
        let mini = try #require(router.morph.miniCover)
        let bar = try #require(sequence(first: mini as UIView, next: \.superview).first { $0.bounds.width > 250 })

        let player = UIHostingController(rootView: Self.player(router))
        player.modalPresentationStyle = .fullScreen
        let options = UIViewController.Transition.ZoomOptions()
        options.alignmentRectProvider = { context in
            guard let large = router.morph.playerCoverFrame(in: context.zoomedViewController) else {
                print("MORPHINFO|C no rect")
                return nil
            }
            let small = mini.convert(mini.bounds, to: bar)
            let scale = large.width / small.width
            let rect = CGRect(
                x: large.minX - small.minX * scale, y: large.minY - small.minY * scale,
                width: bar.bounds.width * scale, height: bar.bounds.height * scale
            )
            print("MORPHINFO|C rect \(rect) large \(large) small \(small)")
            return rect
        }
        player.preferredTransition = .zoom(options: options) { _ in bar }
        let recorder = Recorder(window: window)
        recorder.record("C1-open")
        window.rootViewController?.present(player, animated: true)
        try await Task.sleep(for: .seconds(2))
        recorder.record("C2-close")
        player.dismiss(animated: true)
        try await Task.sleep(for: .seconds(2))
        recorder.stop()
        recorder.printShots()
    }
}
