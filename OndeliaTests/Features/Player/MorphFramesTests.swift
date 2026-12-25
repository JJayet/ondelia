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

    /// Every place marked, and where the rule up to 60adaff looked: at the last view to mark it.
    @MainActor
    private final class Marks {
        struct Mark { weak var view: UIView? }
        private var last: [String: Mark] = [:]
        private var views: [(mark: Mark, sides: [String])] = []

        func mark(_ part: PlayerMorph.Part, _ side: PlayerMorph.Side, _ view: UIView) {
            last["\(side) \(part)"] = Mark(view: view)
            if let index = views.firstIndex(where: { $0.mark.view === view }) {
                views[index].sides.append("\(side) \(part)")
            } else {
                views.append((Mark(view: view), ["\(side) \(part)"]))
            }
        }

        private func isInSight(_ view: UIView) -> Bool {
            view.window != nil
                && sequence(first: view, next: \.superview).allSatisfy { !$0.isHidden && $0.alpha > 0.01 }
        }

        func note(_ when: String, morph: PlayerMorph) {
            let old = ["expandedBar", "inlineBar"].first { side in
                last["\(side) bar"]?.view.map(isInSight) ?? false
            }
            print("MORPHINFO|\(when) OLD RULE \(old ?? "nil") NEW RULE \(morph.barInSight.map { "\($0)" } ?? "nil")")
            for (mark, sides) in views {
                guard let view = mark.view else {
                    print("MORPHINFO|\(when)   gone \(sides)")
                    continue
                }
                let hidden = sequence(first: view, next: \.superview).first { $0.isHidden || $0.alpha <= 0.01 }
                let place = view.window == nil ? "no window" : "\(view.convert(view.bounds, to: nil).integral)"
                print("MORPHINFO|\(when)   \(sides) \(place) hiddenBy=\(hidden.map { "\(type(of: $0))" } ?? "-")")
            }
        }
    }

    @Test("Marks and frames in the app's own tabs", arguments: ["together", "book first", "loading first"])
    func frames(order: String) async throws {
        let tabs = try await TabsInWindow()
        defer { tabs.close() }
        tabs.book.coverImageData = Self.coverData()
        _ = CoverImageCache.image(for: tabs.book)
        let router = try #require(tabs.presenter?.router)
        let morph = router.morph
        let marks = Marks()
        morph.onMark = { marks.mark($0, $1, $2) }
        try await Task.sleep(for: .seconds(1))
        marks.note("\(order)/no book", morph: morph)

        let audio = GlobalAudioManager.shared
        if order == "book first" {
            audio.currentAudiobook = tabs.book
            try await Task.sleep(for: .seconds(1))
            marks.note("\(order)/stopped", morph: morph)
        } else if order == "loading first" {
            audio.currentAudiobook = tabs.book
            audio.playbackState = .loading
            try await Task.sleep(for: .seconds(1))
        }
        tabs.loadBook()
        try await Task.sleep(for: .seconds(2))
        marks.note("\(order)/before", morph: morph)

        let recorder = Recorder(window: tabs.window)
        let films = order == "together"
        if films {
            recorder.shoot("0-before")
            recorder.record("1-open")
        }
        router.present(tabs.book)
        try await Task.sleep(for: .milliseconds(200))
        print("MORPHINFO|\(order)/opening flying \(morph.isFlying)")
        try await Task.sleep(for: .seconds(3))
        recorder.stop()
        marks.note("\(order)/opened", morph: morph)

        let pull = try #require(tabs.presenter?.startPull())
        for distance in films ? [0, 80, 200, 320, 440, 540] : [0] {
            pull.pull(by: CGFloat(distance))
            try await Task.sleep(for: .milliseconds(400))
            if distance == 0 { marks.note("\(order)/pulled flying \(morph.isFlying)", morph: morph) }
            if films { recorder.shoot("3-pull-\(String(format: "%03d", distance))") }
        }
        if films { recorder.record("4-close") }
        pull.release(velocity: 1000)
        try await Task.sleep(for: .seconds(2))
        recorder.stop()
        marks.note("\(order)/closed", morph: morph)
        if films {
            recorder.shoot("5-closed")
            recorder.printShots()
        }
    }
}
