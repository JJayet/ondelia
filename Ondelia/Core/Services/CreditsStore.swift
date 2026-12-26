import Foundation
import LibraryModels
import SwiftData

/// The opening and closing credits of each audiobook, held in memory for the player, which
/// asks on every playback tick, and for the chapter list.
///
/// The records are `CreditsSpanModel`; nothing outside this type touches them.
@MainActor
@Observable
final class CreditsStore {
    static let shared = CreditsStore()

    /// Bumped on every write and reload: a SwiftData fetch is not observable, so views reading
    /// `spans(for:)` would otherwise miss a chapter just marked, or one synced from elsewhere.
    private(set) var version = 0
    @ObservationIgnored private var cache: [UUID: [CreditsSpan]] = [:]
    /// The audiobooks a scan has been through, read once and kept: every load asks, and every
    /// book on the shelf.
    @ObservationIgnored private var scanned: Set<UUID>?
    /// Bumped when `scanned` changes. Apart from `version`, which a scan bumps with every
    /// stretch it hears: the whole shelf reads this one.
    private(set) var scansVersion = 0

    @ObservationIgnored private let store: SwiftDataController

    init(store: SwiftDataController = .shared) { self.store = store }

    private var context: ModelContext? { store.isLoaded ? store.context : nil }

    // MARK: - Reading

    /// The audiobook's credits in start order, without the ones the listener dismissed and
    /// without detections too unsure to act on.
    func spans(for audiobookID: UUID) -> [CreditsSpan] {
        _ = version
        if let cached = cache[audiobookID] { return cached }
        guard context != nil else { return [] }
        let spans = Self.values(of: records(for: audiobookID)).filter(\.isSure)
        cache[audiobookID] = spans
        return spans
    }

    /// Records as values: dismissed ones dropped, and where two overlap (two devices can find
    /// the same credits before they hear of each other) the listener's own, else the surer one.
    nonisolated static func values(of records: [CreditsSpan]) -> [CreditsSpan] {
        var kept: [CreditsSpan] = []
        let ranked = records.filter { !$0.isDismissed && $0.end > $0.start }.sorted {
            if ($0.source == .listener) != ($1.source == .listener) { return $0.source == .listener }
            return $0.confidence > $1.confidence
        }
        for span in ranked where !kept.contains(where: { $0.range.overlaps(span.range) }) {
            kept.append(span)
        }
        return kept.sorted { $0.start < $1.start }
    }

    private static func values(of records: [CreditsSpanModel]) -> [CreditsSpan] {
        values(of: records.map {
            CreditsSpan(
                id: $0.id,
                start: $0.start,
                end: $0.end,
                kind: CreditsSpan.Kind(rawValue: $0.kind) ?? .opening,
                source: CreditsSpan.Source(rawValue: $0.source) ?? .detected,
                confidence: $0.confidence,
                isDismissed: $0.isDismissed
            )
        })
    }

    private func records(for audiobookID: UUID) -> [CreditsSpanModel] {
        guard let context else { return [] }
        let descriptor = FetchDescriptor<CreditsSpanModel>(predicate: #Predicate { $0.audiobookID == audiobookID })
        return (try? context.fetch(descriptor)) ?? []
    }

    // MARK: - Writing

    /// The listener marks `range` as credits. Replaces whatever was there, a dismissal included.
    func mark(_ range: Range<TimeInterval>, as kind: CreditsSpan.Kind, in audiobookID: UUID) {
        guard let context, range.upperBound > range.lowerBound else { return }
        for record in records(for: audiobookID) where Self.overlaps(record, range) {
            context.delete(record)
        }
        context.insert(CreditsSpanModel(
            audiobookID: audiobookID,
            start: range.lowerBound,
            end: range.upperBound,
            kind: kind,
            source: .listener
        ))
        didWrite(audiobookID)
    }

    /// The listener says `range` is not credits. Their own mark goes; a detected span stays,
    /// dismissed, so the next scan does not bring it back.
    func unmark(_ range: Range<TimeInterval>, in audiobookID: UUID) {
        guard let context else { return }
        for record in records(for: audiobookID) where Self.overlaps(record, range) {
            if record.source == CreditsSpan.Source.listener.rawValue {
                context.delete(record)
            } else {
                record.isDismissed = true
            }
        }
        didWrite(audiobookID)
    }

    // MARK: - Detection

    /// A scan heard `window` and found `spans` there. Its earlier findings in the window go;
    /// what the listener marked or dismissed stays, and wins over anything found on top of it.
    /// Credits found again keep their record: the player knows by its id that the listener chose to
    /// hear them.
    func replaceDetected(
        in window: Range<TimeInterval>,
        with spans: [CreditsSpan],
        for audiobookID: UUID,
        detectorVersion: Int
    ) {
        guard let context else { return }
        var settled: [Range<TimeInterval>] = []
        var earlier: [CreditsSpanModel] = []
        for record in records(for: audiobookID) where Self.overlaps(record, window) {
            if record.source == CreditsSpan.Source.detected.rawValue, !record.isDismissed {
                earlier.append(record)
            } else {
                settled.append(record.start..<max(record.end, record.start))
            }
        }
        for span in spans where !settled.contains(where: { $0.overlaps(span.range) }) {
            if let index = earlier.firstIndex(where: { $0.kind == span.kind.rawValue && Self.overlaps($0, span.range) }) {
                let record = earlier.remove(at: index)
                record.start = span.start
                record.end = span.end
                record.confidence = span.confidence
                record.detectorVersion = detectorVersion
                continue
            }
            context.insert(CreditsSpanModel(
                audiobookID: audiobookID,
                start: span.start,
                end: span.end,
                kind: span.kind,
                source: .detected,
                confidence: span.confidence,
                detectorVersion: detectorVersion
            ))
        }
        for record in earlier { context.delete(record) }
        didWrite(audiobookID)
    }

    /// Whether a scan by this detector, or a later one, went through the whole audiobook, on
    /// this device or on another one that synced it.
    func isScanned(_ audiobookID: UUID, detectorVersion: Int) -> Bool {
        _ = scansVersion
        if let scanned { return scanned.contains(audiobookID) }
        guard let context else { return false }
        let records = (try? context.fetch(FetchDescriptor<CreditsScanModel>())) ?? []
        let known = Set(records.filter { $0.detectorVersion >= detectorVersion }.map(\.audiobookID))
        scanned = known
        return known.contains(audiobookID)
    }

    func recordScan(of audiobookID: UUID, detectorVersion: Int, language: String?) {
        guard let context else { return }
        context.insert(CreditsScanModel(audiobookID: audiobookID, detectorVersion: detectorVersion, language: language))
        store.save()
        scanned?.insert(audiobookID)
        scansVersion += 1
    }

    /// Everything kept about an audiobook's credits, for when it leaves the Library. Saving is
    /// the caller's.
    func deleteAll(for audiobookID: UUID) {
        guard let context else { return }
        for record in records(for: audiobookID) { context.delete(record) }
        let scans = try? context.fetch(
            FetchDescriptor<CreditsScanModel>(predicate: #Predicate { $0.audiobookID == audiobookID })
        )
        for scan in scans ?? [] { context.delete(scan) }
        scanned?.remove(audiobookID)
        scansVersion += 1
        cache[audiobookID] = nil
        version += 1
    }

    /// A Merge: `source`'s credits move onto `merged`, later by where the source now starts.
    /// Saving is the caller's. A scan record is left behind to go with its source: the merged
    /// audiobook is new audio as far as a scan is concerned.
    func move(from source: UUID, onto merged: UUID, offset: TimeInterval) {
        for record in records(for: source) {
            record.audiobookID = merged
            record.start += offset
            record.end += offset
        }
        cache[source] = nil
        cache[merged] = nil
        version += 1
    }

    /// Records changed underneath: another device's edits arrived through iCloud.
    func reload() {
        cache.removeAll()
        scanned = nil
        scansVersion += 1
        version += 1
    }

    private func didWrite(_ audiobookID: UUID) {
        store.save()
        cache[audiobookID] = nil
        version += 1
    }

    private static func overlaps(_ record: CreditsSpanModel, _ range: Range<TimeInterval>) -> Bool {
        record.start < range.upperBound && record.end > range.lowerBound
    }
}
