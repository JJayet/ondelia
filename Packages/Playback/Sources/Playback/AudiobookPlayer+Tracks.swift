import AVFoundation
import Foundation

extension AudiobookPlayer {
    /// Works out the book's timeline. Runs off the main actor, on the watch too, where async
    /// functions otherwise stay on their caller's: it touches the file system and, in the
    /// fallback path, loads asset durations.
    @concurrent
    public nonisolated static func makeTracks(
        at url: URL,
        fallbackDuration: TimeInterval
    ) async -> [AudiobookTrack] {
        var isDirectory: ObjCBool = false
        guard FileManager.default.fileExists(atPath: url.path, isDirectory: &isDirectory) else {
            return []
        }

        guard isDirectory.boolValue else {
            // The stored duration is only a fallback and has been through metadata parsing,
            // so it is not trusted to be a usable number.
            let stored = fallbackDuration.isFinite && fallbackDuration > 0 ? fallbackDuration : nil
            guard let duration = await assetDuration(of: url) ?? stored else {
                logger.error("❌ AudiobookPlayer: No usable duration for \(url.lastPathComponent)")
                return []
            }
            return [AudiobookTrack(url: url, start: 0, duration: duration)]
        }

        if let fromManifest = tracksFromManifest(in: url) {
            return fromManifest
        }
        return await tracksFromDirectoryListing(in: url)
    }

    /// The import writes `audiobook_manifest.json` with a duration per chapter file, which is
    /// the same data the stored chapters were built from — so it alone defines the timeline and
    /// nothing has to assume the chapter rows and the files line up by index.
    private nonisolated static func tracksFromManifest(in folder: URL) -> [AudiobookTrack]? {
        let manifestURL = folder.appendingPathComponent("audiobook_manifest.json")
        guard let data = try? Data(contentsOf: manifestURL),
              let manifest = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let entries = manifest["chapters"] as? [[String: Any]] else {
            return nil
        }

        var tracks: [AudiobookTrack] = []
        var start: TimeInterval = 0
        for entry in entries {
            guard let fileName = entry["fileName"] as? String else { continue }
            let fileURL: URL
            do {
                // Containment only, so a missing chapter still has to be caught below.
                fileURL = try SafeImportPath.containedFileURL(for: fileName, inside: folder)
            } catch {
                logger.warning("⚠️ AudiobookPlayer: Chapter path rejected: \(fileName)")
                continue
            }
            let duration = entry["duration"] as? TimeInterval ?? 0
            guard duration > 0 else {
                logger.warning("⚠️ AudiobookPlayer: Chapter has no duration: \(fileName)")
                continue
            }
            guard FileManager.default.fileExists(atPath: fileURL.path) else {
                // The file is gone, but its place on the timeline is not: stored chapter times,
                // bookmarks and the saved position are all measured against the full book, so
                // the gap is kept and only the audio is dropped.
                logger.warning("⚠️ AudiobookPlayer: Chapter file missing: \(fileName)")
                start += duration
                continue
            }
            tracks.append(AudiobookTrack(url: fileURL, start: start, duration: duration))
            start += duration
        }
        return tracks.isEmpty ? nil : tracks
    }

    /// No manifest: sort the audio files by name and measure them. Unmeasured, every chapter
    /// would start at zero and positions past chapter one would be wrong.
    private nonisolated static func tracksFromDirectoryListing(in folder: URL) async -> [AudiobookTrack] {
        guard let contents = try? FileManager.default.contentsOfDirectory(
            at: folder,
            includingPropertiesForKeys: [.isRegularFileKey]
        ) else {
            return []
        }
        let files = contents
            .filter(AudioFile.isAudio)
            .sorted { $0.lastPathComponent.localizedStandardCompare($1.lastPathComponent) == .orderedAscending }

        var tracks: [AudiobookTrack] = []
        var start: TimeInterval = 0
        for file in files {
            guard let duration = await assetDuration(of: file), duration > 0 else { continue }
            tracks.append(AudiobookTrack(url: file, start: start, duration: duration))
            start += duration
        }
        return tracks
    }

    public nonisolated static func assetDuration(of url: URL) async -> TimeInterval? {
        let asset = AVURLAsset(url: url)
        guard let seconds = try? await asset.load(.duration).seconds,
              seconds.isFinite, seconds > 0 else {
            return nil
        }
        return seconds
    }
}
