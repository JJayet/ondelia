import Foundation

/// Shows the downloads the listener started in the system's Live Activity, and keeps the app running for them: a
/// finished one is imported there and then rather than at the next launch.
///
/// Only a view of the downloads. They run on a background `URLSession`, which carries on when the
/// system refuses or ends the activity.
@MainActor
final class DownloadActivity {
    static let shared = DownloadActivity()

    private var batch = DownloadBatch()
    private var lastUpdate = Date.distantPast
    private var poll: Task<Void, Never>?
    private lazy var activity = ContinuedActivity("downloads") { [unowned self] in
        batch.isEmpty ? nil : ContinuedActivity.Content(
            title: batch.title, subtitle: batch.subtitle, done: batch.completedUnits, total: batch.totalUnits
        )
    } ended: { [unowned self] in ended(isStop: $0) }

    // MARK: - From the downloads

    /// The listener started or resumed a download. Asked for from the foreground only, as the
    /// system wants it.
    func start(_ id: String, title: String, expected: Int64?) {
        batch.add(id, title: title, expected: expected)
        activity.request()
        followProgress()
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

    private func update() {
        lastUpdate = Date()
        activity.update()
        if batch.isOver { finish(success: !batch.hasFailure) }
    }

    /// The background session reports progress when it sees fit once the app is out of sight.
    private func followProgress() {
        guard poll == nil else { return }
        poll = Task {
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(2))
                if activity.isShown { await AudiobookShelfService.shared.readDownloadProgress() }
            }
        }
    }

    /// Stopped by the listener, their downloads pause, one tap away from going on. Stalled ones are left to the
    /// background session.
    private func ended(isStop: Bool) {
        let stopped = isStop ? batch.downloading : []
        finish(success: false)
        for id in stopped { AudiobookShelfService.shared.pauseDownload(id: id) }
    }

    private func finish(success: Bool) {
        poll?.cancel()
        poll = nil
        activity.finish(success: success)
        batch = DownloadBatch()
    }
}
