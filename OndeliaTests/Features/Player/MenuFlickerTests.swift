import Accelerate
import SwiftUI
import Testing
import UIKit
@testable import Isora

/// TEMPORARY: opens the sleep timer's menu on a screen that is drawn again four times a second,
/// as the player is, and prints whether its rows fade. "before" is the menu as it was built.
@MainActor
@Suite(.serialized)
struct MenuFlickerTests {
    enum Subject: String, CaseIterable { case before, now, countdown }

    @Observable
    final class Clock { var tick = 0 }

    /// The menu as the player had it: its label a closure, new at every tick.
    private struct OldMenu<Content: View>: View {
        @ViewBuilder let label: () -> Content
        @State private var choosesLength = false
        private let audio = GlobalAudioManager.shared

        var body: some View {
            Menu {
                ForEach([5, 10, 15, 30, 45, 60], id: \.self) { minutes in
                    Button("\(minutes) minutes") { audio.setSleepTimer(TimeInterval(minutes * 60)) }
                }
                Button("Other Length…") { choosesLength = true }
                Button("End of chapter") { audio.setSleepTimerEndOfChapter() }
            } label: {
                label()
            }
            .sheet(isPresented: $choosesLength) { SleepTimerLengthView() }
        }
    }

    private struct Screen: View {
        let clock: Clock
        let subject: Subject

        var body: some View {
            VStack {
                Text(verbatim: "Tick \(clock.tick)").monospacedDigit()
                Spacer()
                if subject == .before {
                    OldMenu {
                        Image(systemName: clock.tick < 0 ? "moon.fill" : "moon").frame(maxWidth: .infinity, minHeight: 48)
                    }
                    .buttonStyle(.plain)
                    .simultaneousGesture(TapGesture().onEnded { withHapticFeedback {} })
                    .accessibilityValue(clock.tick < 0 ? "\(clock.tick)" : "")
                } else {
                    SleepTimerMenu(style: .bare).equatable()
                }
            }
            .padding(60)
        }
    }

    // MARK: Finding and opening the menu

    private func views(under view: UIView) -> [UIView] { [view] + view.subviews.flatMap { views(under: $0) } }

    private func openMenu(in window: UIWindow) -> String {
        for view in views(under: window) {
            guard let interaction = view.interactions.compactMap({ $0 as? UIContextMenuInteraction }).first else { continue }
            if let control = view as? UIControl {
                control.performPrimaryAction()
                return "control \(type(of: view))"
            }
            let selector = Selector(("_presentMenuAtLocation:"))
            guard interaction.responds(to: selector), let method = interaction.method(for: selector) else {
                return "no way in: \(type(of: view))"
            }
            typealias Present = @convention(c) (AnyObject, Selector, CGPoint) -> Void
            unsafeBitCast(method, to: Present.self)(interaction, selector, CGPoint(x: 10, y: 10))
            return "interaction \(type(of: view))"
        }
        return "none: " + Set(views(under: window).map { "\(type(of: $0))" }).sorted().joined(separator: ",")
    }

    /// The rows of the menu that is open: a menu that was dismissed can leave its own behind.
    private func menuList(in scene: UIWindowScene, except old: [UIView]) -> UICollectionView? {
        for window in scene.windows where !window.isHidden {
            for case let view as UICollectionView in views(under: window) where !old.contains(view) {
                var parent = view.superview
                while let current = parent {
                    if "\(type(of: current))".contains("ContextMenu") { return view }
                    parent = current.superview
                }
            }
        }
        return nil
    }

    // MARK: Measuring

    /// How far the rows stand out from their ground, and how many layers are being animated.
    @MainActor
    private final class Meter: NSObject {
        let list: UICollectionView
        let window: UIWindow
        /// The rows at their faintest while the screen ticked, to look at.
        private(set) var faintest: (contrast: Double, image: UIImage)?
        private(set) var contrasts: [(time: Double, contrast: Double, animated: Int)] = []
        private let start = CACurrentMediaTime()
        private var link: CADisplayLink?

        init(list: UICollectionView, window: UIWindow) {
            self.list = list
            self.window = window
            super.init()
            link = CADisplayLink(target: self, selector: #selector(measure))
            link?.add(to: .main, forMode: .common)
        }

        func stop() { link?.invalidate() }

        func snapshot() -> UIImage {
            // The rows alone: the list itself is taller than the screen until the menu is resized.
            let rows = CGRect(origin: list.bounds.origin, size: CGSize(width: list.bounds.width, height: 330))
            let area = list.convert(rows, to: window)
            let format = UIGraphicsImageRendererFormat.default()
            format.scale = 1
            return UIGraphicsImageRenderer(size: area.size, format: format).image { _ in
                window.drawHierarchy(
                    in: CGRect(origin: CGPoint(x: -area.minX, y: -area.minY), size: window.bounds.size),
                    afterScreenUpdates: false
                )
            }
        }

        private func animatedLayers(under layer: CALayer) -> Int {
            ((layer.animationKeys() ?? []).isEmpty ? 0 : 1)
                + (layer.sublayers ?? []).reduce(0) { $0 + animatedLayers(under: $1) }
        }

        @objc private func measure() {
            let picture = snapshot()
            guard let image = picture.cgImage else { return }
            let (width, height) = (image.width, image.height)
            var pixels = [UInt8](repeating: 0, count: width * height)
            pixels.withUnsafeMutableBytes { buffer in
                _ = CGContext(
                    data: buffer.baseAddress, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width,
                    space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGImageAlphaInfo.none.rawValue
                )?.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
            }
            let values = vDSP.integerToFloatingPoint(pixels, floatingPointType: Float.self)
            let mean = vDSP.mean(values)
            let contrast = max(vDSP.meanSquare(values) - mean * mean, 0).squareRoot()
            let time = CACurrentMediaTime() - start
            contrasts.append((time: time, contrast: Double(contrast), animated: animatedLayers(under: list.layer)))
            if time >= 1, Double(contrast) < faintest?.contrast ?? .infinity { faintest = (Double(contrast), picture) }
        }
    }

    private func printImage(_ image: UIImage, name: String) {
        var rest = Substring((image.jpegData(compressionQuality: 0.6) ?? Data()).base64EncodedString())
        var part = 0
        while !rest.isEmpty {
            print("MORPHFRAME|\(name)|\(part)|\(rest.prefix(900))|")
            rest = rest.dropFirst(900)
            part += 1
        }
    }

    @Test("Flicker", arguments: Subject.allCases)
    func flicker(_ subject: Subject) async throws {
        let scene = try #require(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
        let audio = GlobalAudioManager.shared
        audio.cancelSleepTimer()
        defer { audio.sleepTimeRemaining = 0 }
        if subject == .countdown { audio.sleepTimeRemaining = 900 }

        let old = scene.windows.flatMap { views(under: $0) }.filter { $0 is UICollectionView }
        let clock = Clock()
        let window = UIWindow(windowScene: scene)
        window.rootViewController = UIHostingController(rootView: Screen(clock: clock, subject: subject))
        window.makeKeyAndVisible()
        defer { window.isHidden = true }
        try await Task.sleep(for: .seconds(1))
        print("MENUFLICK|\(subject)|opened by \(openMenu(in: window))")
        try await Task.sleep(for: .seconds(2))
        guard let list = menuList(in: scene, except: old), let menuWindow = list.window else {
            for window in scene.windows {
                let names = Set(views(under: window).map { "\(type(of: $0))" }).sorted().joined(separator: ",")
                print("MENUFLICK|\(subject)|no menu|\(names)")
            }
            return
        }

        let meter = Meter(list: list, window: menuWindow)
        printImage(meter.snapshot(), name: "menu-\(subject)")
        // A second at rest, then two of playback.
        try await Task.sleep(for: .seconds(1))
        for _ in 0..<10 {
            clock.tick += 1
            if subject == .countdown { audio.sleepTimeRemaining -= 1 }
            try await Task.sleep(for: .milliseconds(250))
        }
        meter.stop()
        if let faintest = meter.faintest { printImage(faintest.image, name: "menu-\(subject)-faintest") }
        // Gone before the next one opens its own.
        for interaction in views(under: window).flatMap(\.interactions) {
            (interaction as? UIContextMenuInteraction)?.dismissMenu()
        }
        try await Task.sleep(for: .seconds(1))
        let still = meter.contrasts.filter { $0.time < 1 }.map(\.contrast)
        let ticking = meter.contrasts.filter { $0.time >= 1 }.map(\.contrast)
        print("MENUFLICK|\(subject)|at rest \(still.min() ?? 0)...\(still.max() ?? 0)|ticking \(ticking.min() ?? 0)...\(ticking.max() ?? 0)")
        for start in stride(from: 0, to: meter.contrasts.count, by: 20) {
            let line = meter.contrasts[start..<min(start + 20, meter.contrasts.count)]
                .map { String(format: "%.2f:%.1f/%d", $0.time, $0.contrast, $0.animated) }
            print("MENUFLICK|\(subject)|\(line.joined(separator: " "))")
        }
    }
}
