import Foundation
import LibraryModels
import SwiftData

// MARK: - Audiobooks imported twice
extension AudiobookManager {
    /// Folds entries that name the same audio into one.
    ///
    /// Two devices import the same file before iCloud has told either about the other, and the
    /// Library then shows the audiobook twice, both entries playing one file. A new import never
    /// takes a name another entry holds (`claimedNames`), so the same place and length mean the
    /// same audiobook. Every device keeps the same entry, the oldest. Returns whether any went.
    @discardableResult
    func mergeDuplicateAudiobooks() -> Bool {
        let byPlace = Dictionary(grouping: audiobooks.filter { $0.libraryItemName != nil }) { $0.fileURL ?? "" }
        var folded: Set<UUID> = []
        for sharing in byPlace.values where sharing.count > 1 {
            let ordered = sharing.sorted(by: Self.isKeptFirst)
            let kept = ordered[0]
            for extra in ordered.dropFirst() where isSameAudiobook(extra, as: kept) {
                carryOver(from: extra, to: kept)
                folded.insert(extra.id)
                swiftDataController.context.delete(extra)
            }
        }
        guard !folded.isEmpty else { return false }
        Log.library.debug("📚 AudiobookManager: Folded \(folded.count) audiobook(s) imported on two devices")
        guard swiftDataController.save() else {
            swiftDataController.context.rollback()
            return false
        }
        audiobooks.removeAll { folded.contains($0.id) }
        AudiobookShelfService.shared.linksDidChange()
        return true
    }

    /// Oldest first, the id settling a tie, so every device ranks the entries alike.
    static func isKeptFirst(_ lhs: AudiobookModel, _ rhs: AudiobookModel) -> Bool {
        (lhs.dateAdded, lhs.id.uuidString) < (rhs.dateAdded, rhs.id.uuidString)
    }

    private func isSameAudiobook(_ extra: AudiobookModel, as kept: AudiobookModel) -> Bool {
        extra.id != kept.id && abs(extra.duration - kept.duration) < 1
            // iCloud brings an entry before its chapters and bookmarks. Folded too early, what
            // comes after has nothing to belong to.
            && extra.chapters.count == kept.chapters.count
            // The player writes into the entry it holds. The next fetch gets to it.
            && GlobalAudioManager.shared.currentAudiobook?.id != extra.id
    }

    /// Nothing the listener did on either entry is lost.
    private func carryOver(from extra: AudiobookModel, to kept: AudiobookModel) {
        if (extra.positionUpdatedAt ?? .distantPast) > (kept.positionUpdatedAt ?? .distantPast) {
            kept.currentPosition = extra.currentPosition
            kept.positionUpdatedAt = extra.positionUpdatedAt
        }
        if extra.isFinished { kept.isFinished = true }
        kept.lastPlayed = max(kept.lastPlayed, extra.lastPlayed)
        kept.playbackSpeed = kept.playbackSpeed ?? extra.playbackSpeed
        kept.hardcover = kept.hardcover ?? extra.hardcover
        kept.narrator = kept.narrator ?? extra.narrator
        if kept.coverImageData == nil { kept.coverImageData = extra.coverImageData }
        for bookmark in Array(extra.bookmarks) { bookmark.audiobook = kept }

        let (from, onto) = (extra.id, kept.id)
        let context = swiftDataController.context
        let links = (try? context.fetch(
            FetchDescriptor<AudiobookShelfLinkModel>(predicate: #Predicate { $0.audiobookID == from || $0.audiobookID == onto })
        )) ?? []
        // One server audiobook per entry: the kept one's own link wins.
        if !links.contains(where: { $0.audiobookID == onto }) { links.first?.audiobookID = onto }
        let reads = try? context.fetch(
            FetchDescriptor<HardcoverClosedReadModel>(predicate: #Predicate { $0.audiobookID == from })
        )
        for read in reads ?? [] { read.audiobookID = onto }
        CreditsStore.shared.move(from: from, onto: onto, offset: 0)
        CreditsStore.shared.deleteAll(for: from)
        replaceInCollectionsAndQueue([extra], with: kept)
        deleteRecordsKeyed(by: from)
    }
}

// MARK: - Collections made twice
extension AudiobookManager {
    /// Folds Collections that stand for the same series into one.
    ///
    /// Each device makes series Collections on its own. When a second device reconciles before
    /// iCloud has brought it the first one's, both make one, and CloudKit then holds two records
    /// for the series — with the same `hardcoverSeriesID`, or for a server series the same
    /// derived `id`. Every device keeps the same one, the oldest, so two devices folding at
    /// once agree on what stays. Returns whether anything was deleted.
    @discardableResult
    func mergeDuplicateSeriesCollections() -> Bool {
        var groups: [String: [CollectionModel]] = [:]
        for collection in collections {
            let key = collection.hardcoverSeriesID.map { "hardcover-\($0)" } ?? "id-\(collection.id.uuidString)"
            groups[key, default: []].append(collection)
        }
        var changed = false
        for duplicates in groups.values where duplicates.count > 1 {
            let ordered = duplicates.sorted(by: Self.isKeptFirst)
            let kept = ordered[0]
            for extra in ordered.dropFirst() {
                // Nothing the listener did on either copy is lost: books added by hand, and the
                // chaining switch, carry over.
                kept.bookIDs += extra.bookIDs.filter { !kept.bookIDs.contains($0) }
                if extra.autoContinue { kept.autoContinue = true }
                swiftDataController.context.delete(extra)
            }
            changed = true
        }
        if changed {
            swiftDataController.save()
            fetchCollections()
        }
        return changed
    }

    /// Oldest first: `dateCreated` travels with the record, so every device ranks the copies
    /// alike. Two copies made in the same instant are equally good to keep.
    static func isKeptFirst(_ lhs: CollectionModel, _ rhs: CollectionModel) -> Bool {
        lhs.dateCreated < rhs.dateCreated
    }
}
