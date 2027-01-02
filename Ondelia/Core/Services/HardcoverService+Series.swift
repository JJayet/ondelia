import Foundation
import LibraryModels

// MARK: - Series
extension HardcoverService {
    /// Fills in which series the linked book belongs to, so the library can group it.
    ///
    /// Safe to call on anything: a book with no link, or one whose series is already known, is
    /// skipped without touching the network. Pass `force` to re-ask Hardcover for a book that
    /// came back standalone. False when Hardcover had to be asked and did not answer.
    @discardableResult
    func refreshSeries(for audiobook: AudiobookModel, force: Bool = false) async -> Bool {
        // The cheap check first: the Library asks this for every book each time it appears.
        guard let link = audiobook.hardcover, force || link.seriesChecked != true else { return true }
        guard let token = await validToken() else { return false }

        do {
            let options = try await HardcoverAPI.seriesOptions(bookID: link.id, token: token)
            SeriesCatalog.store(options, forBook: link.id)
            // Re-read: an await let the book be unlinked or relinked while the request was out.
            guard let current = audiobook.hardcover, current.id == link.id else { return true }
            let series = Self.choose(from: options, keeping: current.seriesID)
            apply(series, to: audiobook)
            if let series { await refreshCatalog(seriesID: series.id, force: force) }
            return true
        } catch {
            Log.hardcover.error("Failed to read series: \(error.localizedDescription)")
            return false
        }
    }

    /// The series already on the link when Hardcover still lists it — a hand pick, or last
    /// time's answer — else the featured one (first in `options`). No stored flag for the pick:
    /// `HardcoverLink` is flattened into the store's entity, so a new field changes the schema.
    nonisolated static func choose(from options: [HardcoverAPI.SeriesRef], keeping seriesID: Int?) -> HardcoverAPI.SeriesRef? {
        options.first { $0.id == seriesID } ?? options.first
    }

    /// Every series Hardcover lists the linked book in, featured first. For the picker. Nil when it did not answer.
    func seriesOptions(for audiobook: AudiobookModel) async -> [HardcoverAPI.SeriesRef]? {
        guard let link = audiobook.hardcover, let token = await validToken() else { return nil }
        do {
            let options = try await HardcoverAPI.seriesOptions(bookID: link.id, token: token)
            SeriesCatalog.store(options, forBook: link.id)
            return options
        } catch {
            Log.hardcover.error("Failed to read series: \(error.localizedDescription)")
            return nil
        }
    }

    /// The listener's pick among a book's series. Kept across refreshes while Hardcover lists it.
    func setSeries(_ series: HardcoverAPI.SeriesRef, for audiobook: AudiobookModel) async {
        apply(series, to: audiobook)
        await refreshCatalog(seriesID: series.id)
    }

    /// The listener follows another of the series Hardcover lists a collection's books in. The collection
    /// becomes that one, so its page, its order and its chaining stay. A book Hardcover does not list
    /// there keeps its own series, which gets a collection back.
    ///
    /// False when Hardcover did not say which of the books are in it: nothing changed, and the choice is still to
    /// be made.
    func follow(
        _ series: HardcoverAPI.SeriesRef, in collection: CollectionModel, of manager: AudiobookManager = .shared
    ) async -> Bool {
        guard series.id != collection.hardcoverSeriesID else {
            SeriesCatalog.markChosen(series.id)
            return true
        }
        await refreshCatalog(seriesID: series.id)
        let listed = Dictionary(SeriesCatalog.volumes(for: series.id).map { ($0.bookID, $0) }) { first, _ in first }
        let books = manager.orderedBooks(in: collection)
        var places: [(AudiobookModel, HardcoverAPI.SeriesRef)] = []
        for book in books {
            guard let link = book.hardcover else { continue }
            if let volume = listed[link.id] {
                places.append((book, HardcoverAPI.SeriesRef(id: series.id, name: series.name, position: volume.position)))
            } else {
                // Without an answer, the book would be left behind in its old series.
                guard let options = await seriesOptions(for: book) else { return false }
                if let place = options.first(where: { $0.id == series.id }) { places.append((book, place)) }
            }
        }
        guard !places.isEmpty else { return false }
        SeriesCatalog.markChosen(series.id)
        // All at once: a reconcile in between would give the old series a collection for those not moved yet.
        manager.turn(collection, into: series.id, named: series.name)
        for (book, place) in places { relink(book, to: place) }
        save()
        for book in books { manager.leaveSeriesCollections(book) }
        manager.reconcileSeriesCollections()
        return true
    }

    private func apply(_ series: HardcoverAPI.SeriesRef?, to audiobook: AudiobookModel) {
        relink(audiobook, to: series)
        save()
        AudiobookManager.shared.leaveSeriesCollections(audiobook)
        AudiobookManager.shared.reconcileSeriesCollections()
    }

    private func relink(_ audiobook: AudiobookModel, to series: HardcoverAPI.SeriesRef?) {
        guard var current = audiobook.hardcover else { return }
        current.seriesID = series?.id
        current.seriesName = series?.name
        current.seriesPosition = series?.position
        current.seriesChecked = true
        audiobook.hardcover = current
    }

    /// What reading every linked book again came to.
    struct MetadataRefresh: Equatable {
        var books = 0
        var inSeries = 0
        /// Those Hardcover did not answer about, or not fully.
        var failed = 0

        /// For the listener.
        var summary: String {
            if failed == 0 {
                return String(
                    format: NSLocalizedString(
                        "Refreshed %d linked books. %d belong to a series.", comment: "Hardcover metadata refresh result"
                    ),
                    books, inSeries
                )
            }
            if books == 0 {
                return NSLocalizedString(
                    "Hardcover did not answer: nothing was refreshed. Check your connection, then try again.",
                    comment: "Hardcover metadata refresh result: it failed for every book"
                )
            }
            return String(
                format: NSLocalizedString(
                    "Refreshed %d of %d linked books. Hardcover did not answer for the others.",
                    comment: "Hardcover metadata refresh result: it failed for some books"
                ),
                books, books + failed
            )
        }
    }

    /// Everything Hardcover knows, for every linked book — what Settings' "Refresh metadata"
    /// runs: the series and its catalogue, the blurb, the tags.
    ///
    /// Sequential, and forcing: this is the button someone presses when the shelf looks stale.
    @discardableResult
    func refreshMetadata(for audiobooks: [AudiobookModel]) async -> MetadataRefresh {
        var result = MetadataRefresh()
        guard isLinked else { return result }
        for audiobook in audiobooks where audiobook.hardcover != nil {
            let hasSeries = await refreshSeries(for: audiobook, force: true)
            let hasDetails = await refreshDetails(for: audiobook, force: true)
            guard hasSeries, hasDetails else {
                result.failed += 1
                continue
            }
            result.books += 1
            if audiobook.hardcover?.seriesName != nil { result.inSeries += 1 }
        }
        if result.failed == 0 { lastSyncedAt = Date() }
        return result
    }

    /// Series lookup for a whole library — the library's own backfill.
    ///
    /// Sequential on purpose: this walks every linked book, and Hardcover rate-limits.
    @discardableResult
    func refreshSeries(for audiobooks: [AudiobookModel], force: Bool = false) async -> Int {
        guard isLinked else { return 0 }
        var grouped = 0
        for audiobook in audiobooks where audiobook.hardcover != nil {
            await refreshSeries(for: audiobook, force: force)
            if audiobook.hardcover?.seriesName != nil { grouped += 1 }
        }
        lastSyncedAt = Date()
        return grouped
    }

    /// The full volume list for a series, so a card can show what the shelf is missing.
    ///
    /// Cached: the catalogue only changes when Hardcover gains a volume, which is not often
    /// enough to pay for a request on every library read.
    func refreshCatalog(seriesID: Int, force: Bool = false) async {
        guard let token = await validToken() else { return }
        guard force || !SeriesCatalog.isCurrent(seriesID) else { return }

        do {
            let volumes = try await HardcoverAPI.seriesVolumes(seriesID: seriesID, token: token)
            guard !volumes.isEmpty else { return }
            SeriesCatalog.store(volumes, for: seriesID)
        } catch {
            Log.hardcover.error("Failed to read the series catalogue: \(error.localizedDescription)")
        }
    }
}
