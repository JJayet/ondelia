import Foundation

/// The downloads the listener started together, as one progress: what the system's Live Activity
/// shows for them. Runs from the first one started to the last one in the Library.
struct DownloadBatch: Equatable {
    enum Stage: Equatable {
        case downloading(received: Int64, expected: Int64?)
        /// Downloaded, on its way into the Library.
        case importing
        case done
        case failed
    }

    private struct Part: Equatable {
        let title: String
        var stage: Stage
    }

    private static let unitsPerPart: Int64 = 1_000
    /// What a part is worth once downloaded; the import is the rest.
    private static let downloadedUnits: Int64 = 950
    /// For a download of unknown size: how much brings it halfway.
    private static let halfwayBytes: Double = 200_000_000

    private var parts: [String: Part] = [:]

    var isEmpty: Bool { parts.isEmpty }
    var isOver: Bool { parts.values.allSatisfy { $0.stage == .done || $0.stage == .failed } }
    var hasFailure: Bool { parts.values.contains { $0.stage == .failed } }

    /// The ones still coming from the server.
    var downloading: Set<String> {
        Set(parts.filter { if case .downloading = $0.value.stage { true } else { false } }.keys)
    }

    func contains(_ id: String) -> Bool { parts[id] != nil }

    mutating func add(_ id: String, title: String, expected: Int64?) {
        parts[id] = Part(title: title, stage: .downloading(received: 0, expected: expected))
    }

    mutating func set(_ stage: Stage, for id: String) { parts[id]?.stage = stage }

    /// Cancelled or paused: no longer something to wait for.
    mutating func remove(_ id: String) { parts[id] = nil }

    // MARK: - What the Live Activity says

    var totalUnits: Int64 { max(Int64(parts.count), 1) * Self.unitsPerPart }

    var completedUnits: Int64 {
        parts.values.reduce(0) { sum, part in
            switch part.stage {
            case .downloading(let received, let expected):
                let received = Double(max(received, 0))
                let fraction = if let expected, expected > 0 {
                    min(received / Double(expected), 1)
                } else {
                    // Moves for as long as data comes in, and never claims to be complete.
                    received / (received + Self.halfwayBytes)
                }
                return sum + Int64(fraction * Double(Self.downloadedUnits))
            case .importing:
                return sum + Self.downloadedUnits
            case .done, .failed:
                return sum + Self.unitsPerPart
            }
        }
    }

    var title: String {
        if parts.count == 1, let only = parts.values.first, !only.title.isEmpty { return only.title }
        return String(
            format: NSLocalizedString("Downloading %d audiobooks", comment: "Downloads Live Activity title, %d is how many"),
            parts.count
        )
    }

    var subtitle: String {
        if parts.count > 1 {
            let finished = parts.values.count { $0.stage == .done || $0.stage == .failed }
            return String(
                format: NSLocalizedString("%1$d of %2$d done", comment: "Downloads Live Activity: finished audiobooks out of all"),
                finished, parts.count
            )
        }
        switch parts.values.first?.stage {
        case .downloading(let received, let expected)?:
            let received = received.formatted(.byteCount(style: .file))
            guard let expected, expected > 0 else { return received }
            return "\(received) / \(expected.formatted(.byteCount(style: .file)))"
        case .importing?:
            return NSLocalizedString("Adding to Library", comment: "Downloads Live Activity: the audiobook is being imported")
        case .failed?:
            return NSLocalizedString("Download Failed", comment: "AudiobookShelf download error title")
        case .done?, nil:
            return ""
        }
    }
}
