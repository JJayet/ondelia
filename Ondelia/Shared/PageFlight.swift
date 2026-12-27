import SwiftUI
import UIKit

/// The pages that open out of a cover, or out of the Librarian's orb, and go back into it. Whoever opens one
/// says so first, with `open(_:)`; any other page slides in as the system has it, and so does a swipe back.
@MainActor
final class PageFlights {
    enum Page {
        case book(UUID), collection(UUID), librarian, recap(UUID)
    }

    static let shared = PageFlights()
    private var asked: Page?
    private var askedAt = Date.distantPast
    private var building: Task<Void, Never>?

    /// Right before the page is pushed.
    func open(_ page: Page) {
        asked = page
        askedAt = .now
        Flights.shared.getReady()
        building = Task { await Self.waitForQuiet() }
    }

    /// Once the page on its way is built. What SwiftUI moves before that stops at each part still being laid out.
    func built() async { if isArriving { await building?.value } }

    /// Once its covers have landed: time for what the page can wait for.
    func landed() async {
        let left = 0.85 + askedAt.timeIntervalSinceNow
        if left > 0 { try? await Task.sleep(for: .seconds(left)) }
    }

    /// The main thread is free when two short waits in a row last no longer than they should.
    static func waitForQuiet() async {
        let start = CACurrentMediaTime()
        var quiet = 0
        while quiet < 2, CACurrentMediaTime() - start < 0.4 {
            let asked = CACurrentMediaTime()
            try? await Task.sleep(for: .milliseconds(6))
            quiet = CACurrentMediaTime() - asked < 0.014 ? quiet + 1 : 0
        }
    }

    /// The page on its way has its parts come up. Not one that appears later, nor with Reduce Motion.
    var isArriving: Bool { !UIAccessibility.isReduceMotionEnabled && Date.now.timeIntervalSince(askedAt) < 1 }

    fileprivate func take() -> Page? {
        defer { asked = nil }
        return isArriving ? asked : nil
    }
}

extension View {
    /// On what a navigation stack starts with.
    func fliesPages() -> some View { background { NavigationFinder().accessibilityHidden(true) } }
}

private struct NavigationFinder: UIViewRepresentable {
    func makeUIView(context: Context) -> UIView { Finder() }
    func updateUIView(_ view: UIView, context: Context) {}

    private final class Finder: UIView {
        override func didMoveToWindow() {
            super.didMoveToWindow()
            isUserInteractionEnabled = false
            guard window != nil else { return }
            let controllers = sequence(first: self as UIResponder, next: \.next).lazy.compactMap { $0 as? UIViewController }
            if let stack = controllers.compactMap(\.navigationController).first { Flights.shared.install(on: stack) }
        }
    }
}

/// Notes where a touch begins, and a tap in the bar: it may be on the button back.
private final class TouchNote: UIGestureRecognizer {
    private weak var stack: UINavigationController?

    init(in stack: UINavigationController) {
        self.stack = stack
        super.init(target: nil, action: nil)
        (cancelsTouchesInView, delaysTouchesEnded) = (false, false)
    }

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent) {
        guard let touch = touches.first, let stack else { return }
        CoverFlights.shared.lastTouch = touch.location(in: nil)
        if !stack.navigationBar.bounds.contains(touch.location(in: stack.navigationBar)) { state = .failed }
    }

    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent) {
        if let stack { Flights.shared.getReady(stack) }
        state = .failed
    }

    override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent) { state = .failed }
}

/// The stacks whose pages fly, and the flights under way.
@MainActor
final class Flights {
    static let shared = Flights()
    private var trips: [Trip] = []
    private let stacks = NSHashTable<UINavigationController>.weakObjects()
    private let asking = NSHashTable<UINavigationController>.weakObjects()
    private var heldTitles: [(UINavigationItem, UINavigationItem.LargeTitleDisplayMode)] = []
    /// The class of SwiftUI's delegates, once it answers.
    private var taught: AnyClass?
    /// Whether they say that they do.
    nonisolated(unsafe) private static var answers = false

    /// A page that flew in, and the covers it came from.
    final class Trip {
        weak var controller: UIViewController?
        let page: PageFlights.Page
        var origins: [Origin] = []

        init(_ controller: UIViewController, _ page: PageFlights.Page) { (self.controller, self.page) = (controller, page) }
    }

    struct Origin {
        weak var mark: CoverMark?
        let frame: CGRect
        let cornerRadius: CGFloat
    }

    private typealias Answer = @convention(block) (
        AnyObject, UINavigationController, Int, UIViewController, UIViewController
    ) -> AnyObject?
    private typealias Response = @convention(c) (AnyObject, Selector, Selector) -> Bool

    /// Has the stack ask here for the transitions of the pages opened with `PageFlights`. SwiftUI keeps its own
    /// delegate, which leaves that question out: with another in its place, even one that hands everything on, it
    /// pushes without animation. Should it ever answer for itself, nothing is changed and the pages slide.
    func install(on stack: UINavigationController) {
        guard !stacks.contains(stack), let delegate = stack.delegate, let type = object_getClass(delegate) else { return }
        let question = #selector(UINavigationControllerDelegate.navigationController(_:animationControllerFor:from:to:))
        if taught == nil, !delegate.responds(to: question) { teach(type, question) }
        guard type == taught else { return }
        stacks.add(stack)
        stack.view.addGestureRecognizer(TouchNote(in: stack))
    }

    private func teach(_ type: AnyClass, _ question: Selector) {
        let answer: Answer = { _, stack, operation, from, to in
            nonisolated(unsafe) var flight: PageTransition?
            MainActor.assumeIsolated {
                guard let operation = UINavigationController.Operation(rawValue: operation) else { return }
                flight = Flights.shared.flight(in: stack, operation, from: from, to: to)
            }
            return flight
        }
        let responds = #selector(NSObjectProtocol.responds(to:))
        guard let implementation = class_getMethodImplementation(type, responds) else { return }
        let known = unsafeBitCast(implementation, to: Response.self)
        let response: @convention(block) (AnyObject, Selector) -> Bool = { delegate, selector in
            selector == question ? Self.answers : known(delegate, responds, selector)
        }
        class_replaceMethod(type, responds, imp_implementationWithBlock(response), "B@::")
        class_addMethod(type, question, imp_implementationWithBlock(answer), "@@:@q@@")
        taught = type
    }

    /// A tap is about to open or close a page. Only then: a stack that asks lets no one swipe back.
    func getReady(_ stack: UINavigationController) {
        set(stack, asks: true)
        Task {
            // Nothing came of it.
            try? await Task.sleep(for: .seconds(1))
            set(stack, asks: false)
        }
    }

    func getReady() {
        for stack in stacks.allObjects {
            getReady(stack)
            holdTitle(in: stack)
        }
    }

    /// Scrolled, a large title is a small one in the bar. As a page comes, UIKit makes room for the large one
    /// again: what is on the screen would jump down. It stays small until that screen is out of sight.
    private func holdTitle(in stack: UINavigationController) {
        guard let item = stack.topViewController?.navigationItem, stack.navigationBar.bounds.height < 80 else { return }
        let mode = item.largeTitleDisplayMode
        guard mode != .never else { return }
        item.largeTitleDisplayMode = .never
        heldTitles.append((item, mode))
        Task {
            // No page came.
            try? await Task.sleep(for: .seconds(1))
            releaseTitles()
        }
    }

    func releaseTitles() {
        for (item, mode) in heldTitles { item.largeTitleDisplayMode = mode }
        heldTitles = []
    }

    private func set(_ stack: UINavigationController, asks: Bool) {
        guard asks != asking.contains(stack) else { return }
        if asks { asking.add(stack) } else { asking.remove(stack) }
        // What a delegate answers to is only read as it is set.
        let delegate = stack.delegate
        Self.answers = asks
        stack.delegate = nil
        stack.delegate = delegate
        Self.answers = false
    }

    private func flight(
        in stack: UINavigationController, _ operation: UINavigationController.Operation, from: UIViewController, to: UIViewController
    ) -> PageTransition? {
        trips.removeAll { $0.controller == nil }
        DispatchQueue.main.async { self.set(stack, asks: false) }
        switch operation {
        case .push:
            guard let page = PageFlights.shared.take() else { return nil }
            let trip = Trip(to, page)
            trips.append(trip)
            return PageTransition(trip, opens: true, in: stack)
        case .pop:
            guard let index = trips.firstIndex(where: { $0.controller === from }) else { return nil }
            let trip = trips.remove(at: index)
            guard !UIAccessibility.isReduceMotionEnabled else { return nil }
            return PageTransition(trip, opens: false, in: stack)
        default:
            return nil
        }
    }
}
