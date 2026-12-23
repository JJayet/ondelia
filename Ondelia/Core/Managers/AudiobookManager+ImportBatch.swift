import Foundation
import LibraryModels
import SwiftData
import UIKit

// MARK: - What one import run produced
//
// A run collects the books it created so the merge offer is made once for all of them rather
// than once per file.
extension AudiobookManager {
    /// Whether a pick is several audio files, which on its own is reason to ask whether they
    /// are one book split into chapters.
    ///
    /// Deliberately not "several files that share a folder". A file provider — iCloud Drive,
    /// Drive, Dropbox, a NAS — stages every picked file in its own numbered container:
    ///
    ///     File Provider Storage/f104399954361/101 - Opening Credits.mp3
    ///     File Provider Storage/f104399970043/102 - Epigrah (I).mp3
    ///
    /// so eight files picked out of one folder arrive with eight different parents and nothing
    /// shared to key off. The act of picking several audio files at once is the signal.
    ///
    /// Non-audio strays are ignored rather than disqualifying the pick: a `cover.jpg` says
    /// nothing about whether the audio is one book or several.
    nonisolated func isMultiFileAudioPick(_ urls: [URL]) -> Bool {
        let audioFiles = urls.filter { !$0.hasDirectoryPath && FolderImporter.isAudioFile($0) }
        return audioFiles.count > 1 && !urls.contains(where: { $0.hasDirectoryPath })
    }

    /// The folder a selection came from, when they really do share one — true for local files,
    /// false for anything a file provider staged. Only used to suggest a name.
    ///
    /// Judged from the URLs alone. Picked files can live outside the sandbox, where nothing is
    /// readable, not even `fileExists`, until their security scope is claimed.
    nonisolated func commonAudioFolder(of urls: [URL]) -> URL? {
        guard isMultiFileAudioPick(urls) else { return nil }
        let audioFiles = urls.filter { !$0.hasDirectoryPath && FolderImporter.isAudioFile($0) }
        let folders = Set(audioFiles.map { $0.deletingLastPathComponent().standardizedFileURL })
        guard folders.count == 1, let folder = folders.first else { return nil }
        return folder
    }

    /// True when the folder already declares how it is meant to be read, leaving nothing to ask.
    nonisolated func hasStructuredLayout(_ folderURL: URL) -> Bool {
        FileManager.default.fileExists(atPath: folderURL.appendingPathComponent("complete.json").path)
            || CUEParser.singleFileCUE(in: folderURL) != nil
    }

    /// Merges the audiobooks of the run into one, if they are one and the listener agrees.
    /// Returns the audiobooks the import ends with: the merged one, or all of them.
    func mergeIfWanted(offers: Bool, mergesWithoutAsking: Bool) async -> [AudiobookModel] {
        // Last resort when neither a shared folder nor an album tag gave a name: the first book's
        // own title. A poor guess is still better than dropping the offer, and it can be renamed.
        let title = importRun.mergeTitle ?? importRun.books.first?.title
        let count = importRun.books.count
        Log.library.debug("📚 AudiobookManager: Import finished — \(count) book(s), merge title \(title ?? "none"), offer \(offers)")
        guard offers, count > 1, let title else { return importRun.books }

        if !mergesWithoutAsking {
            guard await isMergeWanted(title: title, count: count) else { return importRun.books }
        }
        guard let merged = await mergeAudiobooks(importRun.books, title: title, inGivenOrder: true) else {
            return importRun.books
        }
        return [merged]
    }

    /// Puts the offer on screen and waits for the answer.
    private func isMergeWanted(title: String, count: Int) async -> Bool {
        await withCheckedContinuation { continuation in
            let id = UUID()
            mergePrompt = MergePrompt(id: id, suggestedTitle: title, bookCount: count) { [weak self] merge in
                // A button and the dismissal can both answer, the second perhaps once the next
                // import's offer is up: only the first answer to this offer counts.
                guard let self, self.mergePrompt?.id == id else { return }
                self.mergePrompt = nil
                continuation.resume(returning: merge)
            }
        }
    }
}
