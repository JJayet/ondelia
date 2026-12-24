import Foundation
import LibraryModels

// MARK: - Whose file is whose
//
// Entries name their audio by its place in the library folder, and iCloud brings entries whose
// audio is on another device. So a name can be taken with nothing on disk to show for it, and
// two entries can name the same file.
extension AudiobookManager {
    /// The names in the library folder that entries hold, whether or not the audio is here. A new
    /// file under one of them would play as that entry's audio.
    func claimedNames() -> Set<String> {
        Set(audiobooks.compactMap(\.libraryItemName))
    }

    /// The names a folder about to be copied in must not take. The entry it fills, if there is
    /// one, does not count: the folder goes where that entry expects it.
    func claimedNames(sparing folderName: String, duration: TimeInterval) -> Set<String> {
        let claimed = claimedNames()
        let place = AudiobookModel.libraryFolderURL.appendingPathComponent(folderName)
        return entryAwaitingFolder(at: place, duration: duration) == nil ? claimed : claimed.subtracting([folderName])
    }

    /// The first of `name`, then `numbered(1)`, `numbered(2)`… that is neither in `folder` nor claimed.
    nonisolated static func freeURL(
        for name: String,
        in folder: URL,
        claimed: Set<String>,
        numbered: (Int) -> String
    ) -> URL {
        var candidate = name
        var counter = 0
        while claimed.contains(candidate)
            || FileManager.default.fileExists(atPath: folder.appendingPathComponent(candidate).path) {
            counter += 1
            candidate = numbered(counter)
        }
        return folder.appendingPathComponent(candidate)
    }

    /// Deletes the audio at `url`, which `books` are done with, unless another entry plays it too.
    func removeAudio(at url: URL, of books: [AudiobookModel]) {
        let path = url.standardizedFileURL.path
        let isShared = audiobooks.contains { other in
            !books.contains { $0 === other } && other.resolvedFileURL?.standardizedFileURL.path == path
        }
        guard !isShared else {
            Log.library.debug("📚 AudiobookManager: Kept audio that another entry plays")
            return
        }
        try? FileManager.default.removeItem(at: url)
    }
}
