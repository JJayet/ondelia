import CoreData
import Foundation
import SwiftData

// MARK: - Changes made elsewhere
//
// CloudKit merges another device's edits straight into the store; `audiobooks` is a fetched
// array and would not notice. The store posts a remote-change notification for every such
// import, but also for every save this app makes itself: progress is saved every few seconds
// while an audiobook plays, and refetching the library each time made playback do the work of
// a launch over and over. So the store's history is asked who wrote, and only writes from
// elsewhere refetch.
extension AudiobookManager {
    func observeRemoteChanges() {
        remoteChangeObserver = NotificationCenter.default.addObserver(
            forName: .NSPersistentStoreRemoteChange,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated { self?.scheduleRemoteRefetch() }
        }
    }

    /// Whether the store's history since the last look holds a change this app did not make.
    ///
    /// Errs towards yes: the first look of a launch, a history that cannot be read and a write
    /// by an unknown author all refetch, which is what every notification used to do.
    private func hasChangesFromElsewhere() -> Bool {
        let context = ModelContext(swiftDataController.container)
        var descriptor = HistoryDescriptor<DefaultHistoryTransaction>()
        guard let token = historyToken else {
            // Only where the history ends, not the history: it holds every save ever made.
            descriptor.sortBy = [.init(\.transactionIdentifier, order: .reverse)]
            descriptor.fetchLimit = 1
            historyToken = (try? context.fetchHistory(descriptor))?.first?.token
            return true
        }
        descriptor.predicate = #Predicate { $0.token > token }
        guard let transactions = try? context.fetchHistory(descriptor) else { return true }
        if let newest = transactions.last?.token { historyToken = newest }
        // iCloud also records its own bookkeeping after each upload; those entries change none
        // of the app's rows.
        return transactions.contains { $0.author != StoreAuthor.app && !$0.changes.isEmpty }
    }

    private func scheduleRemoteRefetch() {
        remoteRefetchTask?.cancel()
        remoteRefetchTask = Task { @MainActor [weak self] in
            try? await Task.sleep(for: .seconds(1))
            guard !Task.isCancelled, let self, self.swiftDataController.isLoaded else { return }
            guard self.hasChangesFromElsewhere() else { return }
            Log.library.debug("🔄 AudiobookManager: Refetching after a remote change")
            self.fetchAudiobooks()
            ReadingStatistics.shared.reload()
            CreditsStore.shared.reload()
            // A book deleted on another device may be the one loaded here. Checked on the model
            // itself, not by membership in `audiobooks`: a book the player holds from elsewhere
            // must not be torn down by a refetch.
            let audio = GlobalAudioManager.shared
            if let current = audio.currentAudiobook, current.isDeleted {
                audio.unload()
            }
        }
    }
}
