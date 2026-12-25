import LibraryModels
import SwiftUI
import Testing
import UIKit
@testable import Isora

/// TEMPORARY: prints frames of the player opening and closing, to look at from CI's log.
@MainActor
@Suite(.serialized)
struct MorphFramesTests {
    private static func cover() -> Data? {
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

    private struct Tabs: View {
        let router: PlayerRouter
        let zooms: Bool
        var body: some View {
            TabView {
                Tab("Library", systemImage: "books.vertical.fill") {
                    List(0..<40, id: \.self) { Text(verbatim: "Row \($0)") }
                }
                Tab("Settings", systemImage: "gear") { Text(verbatim: "Settings") }
            }
            .background {
                PlayerPresenter(
                    presented: router.presented?.id, morph: router.morph, zooms: zooms,
                    onDismiss: { router.presented = nil }
                ) { _ in
                    PlayerView(openedBook: GlobalAudioManager.shared.currentAudiobook ?? AudiobookModel(title: "None"))
                        .environment(\.playerRouter, router)
                }
            }
            .tabViewBottomAccessory { MiniPlayerBar(morph: router.morph) }
        }
    }

    private func shoot(_ window: UIWindow, _ name: String) {
        let scale: CGFloat = 0.5
        let size = CGSize(width: window.bounds.width * scale, height: window.bounds.height * scale)
        let format = UIGraphicsImageRendererFormat.default()
        format.scale = 1
        let image = UIGraphicsImageRenderer(size: size, format: format).image { _ in
            window.drawHierarchy(in: CGRect(origin: .zero, size: size), afterScreenUpdates: false)
        }
        guard let text = image.jpegData(compressionQuality: 0.45)?.base64EncodedString() else { return }
        var rest = Substring(text)
        var part = 0
        while !rest.isEmpty {
            print("MORPHFRAME|\(name)|\(part)|\(rest.prefix(900))|")
            rest = rest.dropFirst(900)
            part += 1
        }
    }

    @Test("Frames")
    func frames() async throws {
        for path in [
            "/Applications/Xcode_27.1.app/Contents/Developer/Platforms/iPhoneSimulator.platform/Developer/SDKs/"
                + "iPhoneSimulator.sdk/System/Library/Frameworks/UIKit.framework/Headers/UIZoomTransitionOptions.h"
        ] {
            let header = (try? String(contentsOfFile: path, encoding: .utf8)) ?? "no header"
            for line in header.split(separator: "\n") { print("MORPHHEADER|\(line)") }
        }

        let scene = try #require(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
        let audio = GlobalAudioManager.shared
        let before = (audio.currentAudiobook, audio.playbackState)
        let book = AudiobookModel(title: "Dune, the First Book of the Saga, Volume 1", author: "Frank Herbert", duration: 40_000)
        book.coverImageData = Self.cover()
        _ = CoverImageCache.image(for: book)
        audio.currentAudiobook = book
        audio.playbackState = .paused
        defer { (audio.currentAudiobook, audio.playbackState) = before }

        let router = PlayerRouter()
        let window = UIWindow(windowScene: scene)
        window.rootViewController = UIHostingController(rootView: Tabs(router: router, zooms: true))
        window.makeKeyAndVisible()
        defer { window.isHidden = true }
        try await Task.sleep(for: .seconds(2))
        shoot(window, "0-before")
        let mini = router.morph.miniCover
        print("MORPHINFO|mini \(String(describing: mini?.convert(mini?.bounds ?? .zero, to: nil))) class \(mini.map { type(of: $0) } as Any)")

        window.layer.speed = 0.25
        router.present(book)
        for index in 0..<12 {
            try await Task.sleep(for: .milliseconds(180))
            shoot(window, "1-open-\(String(format: "%02d", index))")
        }
        window.layer.speed = 1
        try await Task.sleep(for: .seconds(2))
        shoot(window, "2-opened")
        print("MORPHINFO|presented \(String(describing: window.rootViewController?.presentedViewController))")

        window.layer.speed = 0.25
        router.presented = nil
        for index in 0..<12 {
            try await Task.sleep(for: .milliseconds(180))
            shoot(window, "3-close-\(String(format: "%02d", index))")
        }
        window.layer.speed = 1
        try await Task.sleep(for: .seconds(2))
        shoot(window, "4-closed")
        print("MORPHINFO|after \(String(describing: window.rootViewController?.presentedViewController))")
    }
}
