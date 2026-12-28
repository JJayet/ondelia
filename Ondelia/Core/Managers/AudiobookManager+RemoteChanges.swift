import CoreData
import Foundation
import LibraryModels
import SwiftData

// MARK: - Changes made elsewhere
//
// CloudKit merges another device's edits straight into the store; `audiobooks` is a fetched
// array and would not notice. The store's remote-change notification is no use for telling:
// it is posted for every save this app makes too, and progress is saved again and
// again while an audiobook plays, so the library was refetched over and over. Instead every save in
// the process is watched, and only one this app did not author, touching the app's own rows,
// refetches.
extension AudiobookManager {
    func observeRemoteChanges() {
        remoteChangeObserver = NotificationCenter.default.addObserver(
            forName: .NSManagedObjectContextDidSave,
            object: nil,
            queue: nil
        ) { [weak self] notification in
            // Still on the saving context's own queue: the only place its objects may be read.
            guard Self.isFromElsewhere(notification) else { return }
            Task { @MainActor in self?.scheduleRemoteRefetch() }
        }
    }

    /// Whether a save came from outside the app's own contexts and changed its rows.
    ///
    /// Errs towards yes: a context without the app's author stamp counts as elsewhere. Rows that are not
    /// the library's do not: iCloud keeps its own books after each upload, and TipKit whenever a tip changes.
    nonisolated static func isFromElsewhere(_ notification: Notification) -> Bool {
        guard let context = notification.object as? NSManagedObjectContext,
              context.transactionAuthor != StoreAuthor.app else { return false }
        return [NSInsertedObjectsKey, NSUpdatedObjectsKey, NSDeletedObjectsKey].contains { key in
            guard let objects = notification.userInfo?[key] as? Set<NSManagedObject> else { return false }
            return objects.contains { libraryEntities.contains($0.entity.name ?? "") }
        }
    }

    private nonisolated static let libraryEntities = Set(Schema(versionedSchema: IsoraCurrentSchema.self).entities.map(\.name))

    private func scheduleRemoteRefetch() {
        remoteRefetchTask?.cancel()
        remoteRefetchTask = Task { @MainActor [weak self] in
            try? await Task.sleep(for: .seconds(1))
            guard !Task.isCancelled, let self, self.swiftDataController.isLoaded else { return }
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
