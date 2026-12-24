import Foundation
import LibraryModels
import SwiftData

/// Where a playing audiobook is, and what was heard of it since the last save to the library.
///
/// Every save to the library is also an iCloud upload, so a playing audiobook makes few of them.
/// This file is written in between and never leaves the device: a crash, or a battery that runs
/// out, costs seconds of listening instead of everything since that save.
struct PlaybackCheckpoint: Codable, Equatable {
    let audiobookID: UUID
    let position: TimeInterval
    /// Whether playback reached `position` by playing. See `GlobalAudioManager.hasPlayedToPosition`.
    let hasPlayedToPosition: Bool
    /// Seconds heard that the listening log has not been told about, and where in the audiobook.
    let listening: TimeInterval
    let listenedFrom: TimeInterval?
    let listenedTo: TimeInterval?
    let date: Date

    static let file = URL.applicationSupportDirectory.appending(path: "PlaybackCheckpoint.json")

    static func read(from file: URL = file) -> PlaybackCheckpoint? {
        (try? Data(contentsOf: file)).flatMap { try? JSONDecoder().decode(PlaybackCheckpoint.self, from: $0) }
    }

    func write(to file: URL = file) {
        do {
            try FileManager.default.createDirectory(
                at: file.deletingLastPathComponent(), withIntermediateDirectories: true
            )
            try JSONEncoder().encode(self).write(to: file, options: .atomic)
        } catch {
            Log.audio.error("❌ PlaybackCheckpoint: Not written: \(error.localizedDescription)")
        }
    }

    /// The library holds all of it now.
    static func clear(_ file: URL = file) {
        try? FileManager.default.removeItem(at: file)
    }
}

// MARK: - After a crash
extension ListenerState {
    /// Hands the library what the last launch did not get to save, if anything.
    func restoreCheckpoint(from file: URL = PlaybackCheckpoint.file) {
        guard let checkpoint = PlaybackCheckpoint.read(from: file) else { return }
        defer { PlaybackCheckpoint.clear(file) }
        let id = checkpoint.audiobookID
        var descriptor = FetchDescriptor<AudiobookModel>(predicate: #Predicate { $0.id == id })
        descriptor.fetchLimit = 1
        // Deleted since.
        guard let audiobook = (try? store.context.fetch(descriptor))?.first else { return }

        var stretch: (start: TimeInterval, end: TimeInterval)?
        if let start = checkpoint.listenedFrom, let end = checkpoint.listenedTo { stretch = (start, end) }
        statistics.addListeningTime(checkpoint.listening, for: audiobook, over: stretch, at: checkpoint.date)
        // Another device may have moved it on since: its position stays, what was heard here counts.
        guard Self.isNewer(checkpoint.date, than: audiobook.positionUpdatedAt) else {
            store.save()
            return
        }
        let position = checkpoint.position
        apply(
            checkpoint.hasPlayedToPosition ? .position(position) : .seek(position),
            to: audiobook, from: .player, at: checkpoint.date
        )
    }
}
