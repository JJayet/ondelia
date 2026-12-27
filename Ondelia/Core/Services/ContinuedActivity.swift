import BackgroundTasks
import UIKit

/// Shows something the listener started in the system's Live Activity, in the Dynamic Island and on the Lock
/// Screen, and keeps the app running for it.
///
/// Only a view of the work, which has to do without: the system may refuse the activity, or end it.
@MainActor
final class ContinuedActivity {
    /// What it shows.
    struct Content {
        var title: String
        var subtitle: String
        var done: Int64
        var total: Int64
    }

    /// No progress for this long: the system, not the listener, is the likely one to end it.
    private static let stallTime: TimeInterval = 20

    /// The last part of its identifiers, permitted as a family in Info.plist.
    private let family: String
    private var task: BGContinuedProcessingTask?
    private var isRequested = false
    private var lastAdvance = Date.distantPast
    /// What to show as it starts. Nil when the work is over by then.
    private let content: @MainActor () -> Content?
    /// It was ended: by the listener's Stop when `isStop`. The system does not say which. Work that was still getting
    /// on points to the listener.
    private let ended: @MainActor (_ isStop: Bool) -> Void

    init(
        _ family: String, content: @escaping @MainActor () -> Content?, ended: @escaping @MainActor (_ isStop: Bool) -> Void
    ) {
        (self.family, self.content, self.ended) = (family, content, ended)
    }

    var isShown: Bool { task != nil }

    /// From the foreground only, as the system wants it.
    func request() {
        guard !CreditsDetector.isUnderTest, task == nil, !isRequested, UIApplication.shared.applicationState == .active,
              let content = content(), let bundle = Bundle.main.bundleIdentifier else { return }
        // One of its own each time: an identifier can only be registered once per launch.
        let identifier = "\(bundle).\(family).\(UUID().uuidString)"
        let isRegistered = BGTaskScheduler.shared.register(forTaskWithIdentifier: identifier, using: .main) { @Sendable task in
            nonisolated(unsafe) let task = task
            MainActor.assumeIsolated { self.run(task) }
        }
        guard isRegistered else { return }
        let request = BGContinuedProcessingTaskRequest(
            identifier: identifier, title: content.title, subtitle: content.subtitle
        )
        // Now or not at all: an activity that turns up when the work is over helps nobody.
        request.strategy = .fail
        do {
            try BGTaskScheduler.shared.submit(request)
            isRequested = true
        } catch {
            Log.library.info("No Live Activity for \(self.family): \(error.localizedDescription)")
        }
    }

    private func run(_ launched: BGTask) {
        isRequested = false
        guard let started = launched as? BGContinuedProcessingTask, content() != nil, task == nil else {
            launched.setTaskCompleted(success: true)
            return
        }
        task = started
        lastAdvance = Date()
        started.expirationHandler = { @Sendable in
            Task { @MainActor in self.expired() }
        }
        update()
    }

    func update() {
        guard let task, let content = content() else { return }
        if content.done > task.progress.completedUnitCount { lastAdvance = Date() }
        task.progress.totalUnitCount = content.total
        task.progress.completedUnitCount = content.done
        if task.title != content.title || task.subtitle != content.subtitle {
            task.updateTitle(content.title, subtitle: content.subtitle)
        }
    }

    private func expired() {
        guard task != nil else { return }
        let isStop = Date().timeIntervalSince(lastAdvance) < Self.stallTime
        finish(success: false)
        ended(isStop)
    }

    func finish(success: Bool) {
        task?.setTaskCompleted(success: success)
        task = nil
        isRequested = false
    }
}
