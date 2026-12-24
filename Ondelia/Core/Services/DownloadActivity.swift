import BackgroundTasks
import UIKit

/// Shows the downloads the listener started in the system's Live Activity, in the Dynamic Island
/// and on the Lock Screen, and keeps the app running for them: a finished one is imported there
/// and then rather than at the next launch.
///
/// Only a view of the downloads. They run on a background `URLSession`, which carries on when the
/// system refuses or ends the activity.
@MainActor
final class DownloadActivity {
    static let shared = DownloadActivity()

    /// No progress for this long: the system, not the listener, is the likely one to end it.
    private static let stallTime: TimeInterval = 20

    private var batch = DownloadBatch()
    private var task: BGContinuedProcessingTask?
    private var isRequested = false
    private var lastAdvance = Date.distantPast
    private var lastUpdate = Date.distantPast
    private var poll: Task<Void, Never>?

    // MARK: - From the downloads

    /// The listener started or resumed a download. Asked for from the foreground only, as the
    /// system wants it.
    func start(_ id: String, title: String, expected: Int64?) {
        batch.add(id, title: title, expected: expected)
        request()
        update()
    }

    func set(_ stage: DownloadBatch.Stage, for id: String) {
        guard batch.contains(id) else { return }
        batch.set(stage, for: id)
        // Data comes in many times a second.
        if case .downloading = stage, Date().timeIntervalSince(lastUpdate) < 1 { return }
        update()
    }

    /// Cancelled or paused.
    func remove(_ id: String) {
        guard batch.contains(id) else { return }
        batch.remove(id)
        update()
    }

    // MARK: - The system's side

    private func request() {
        guard task == nil, !isRequested, UIApplication.shared.applicationState == .active,
              let bundle = Bundle.main.bundleIdentifier else { return }
        // One of its own each time: an identifier can only be registered once per launch. The
        // Info.plist permits the whole family.
        let identifier = "\(bundle).downloads.\(UUID().uuidString)"
        let isRegistered = BGTaskScheduler.shared.register(forTaskWithIdentifier: identifier, using: .main) { @Sendable task in
            nonisolated(unsafe) let task = task
            MainActor.assumeIsolated { DownloadActivity.shared.run(task) }
        }
        guard isRegistered else { return }
        let request = BGContinuedProcessingTaskRequest(identifier: identifier, title: batch.title, subtitle: batch.subtitle)
        // Now or not at all: an activity that turns up when the download is over helps nobody.
        request.strategy = .fail
        do {
            try BGTaskScheduler.shared.submit(request)
            isRequested = true
        } catch {
            Log.library.info("Downloads: no Live Activity: \(error.localizedDescription)")
        }
    }

    private func run(_ launched: BGTask) {
        isRequested = false
        guard let started = launched as? BGContinuedProcessingTask, !batch.isEmpty, task == nil else {
            launched.setTaskCompleted(success: true)
            return
        }
        task = started
        lastAdvance = Date()
        started.expirationHandler = { @Sendable in
            Task { @MainActor in DownloadActivity.shared.expired() }
        }
        // The background session reports progress when it sees fit once the app is out of sight.
        poll = Task {
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(2))
                await AudiobookShelfService.shared.readDownloadProgress()
            }
        }
        update()
    }

    private func update() {
        lastUpdate = Date()
        if let task {
            if batch.completedUnits > task.progress.completedUnitCount { lastAdvance = Date() }
            task.progress.totalUnitCount = batch.totalUnits
            task.progress.completedUnitCount = batch.completedUnits
            if !batch.isEmpty { task.updateTitle(batch.title, subtitle: batch.subtitle) }
        }
        if batch.isOver { finish(success: !batch.hasFailure) }
    }

    /// The listener pressed Stop, or the system wants its resources back: it does not say which.
    /// Data still coming in points to the listener, and their downloads pause, one tap away from
    /// going on. Stalled ones are left to the background session.
    private func expired() {
        guard task != nil else { return }
        let stopped = Date().timeIntervalSince(lastAdvance) < Self.stallTime ? batch.downloading : []
        finish(success: false)
        for id in stopped { AudiobookShelfService.shared.pauseDownload(id: id) }
    }

    private func finish(success: Bool) {
        poll?.cancel()
        poll = nil
        task?.setTaskCompleted(success: success)
        task = nil
        isRequested = false
        batch = DownloadBatch()
    }
}
