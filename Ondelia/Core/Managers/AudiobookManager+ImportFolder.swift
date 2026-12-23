import Foundation
import LibraryModels
import SwiftData
import UIKit

// MARK: - Importing a folder of audio files
extension AudiobookManager {
    private nonisolated func importFilesAsSeparateAudiobooks(_ audioFiles: [URL], from folderURL: URL) async {
        Log.library.debug("📚 AudiobookManager: Importing \(audioFiles.count) files as separate audiobooks")
        let folderCover = await FolderImporter.findCoverImage(in: folderURL)

        await MainActor.run { importRun.mergeTitle = folderURL.lastPathComponent }
        // The folder counted as a single file; it is really one entry per file.
        await updateProgress { $0.total += audioFiles.count - 1 }

        for (index, audioFile) in audioFiles.enumerated() {
            await updateProgress { $0.fileName = audioFile.lastPathComponent }
            // One refetch for the whole folder: each one reindexes Spotlight and pushes to the watch.
            await importAudiobook(from: audioFile, fallbackCover: folderCover, refetchesLibrary: false)
            // The caller credits the folder itself as one completed entry, so the last file is left to it.
            if index < audioFiles.count - 1 {
                await updateProgress { $0.completed += 1 }
            }
        }
        await MainActor.run { fetchAudiobooks() }
    }

    nonisolated func importAudiobookFolder(from folderURL: URL) async {
        Log.library.debug("📁 AudiobookManager: Starting folder import from: \(folderURL.lastPathComponent)")

        // A folder of loose audio files is ambiguous: it can be one book split into chapters,
        // or several separate books. Import them separately — that is the reversible answer —
        // and offer the merge afterwards, once nothing can be lost by ignoring the question.
        // A lone file goes the same way, so its own tags and chapters are read, not the folder's name.
        let audioFiles = FolderImporter.audioFiles(in: folderURL)
        if !audioFiles.isEmpty, !hasStructuredLayout(folderURL) {
            await importFilesAsSeparateAudiobooks(audioFiles, from: folderURL)
            return
        }

        guard let folderAudiobook = await FolderImporter.importAudiobookFolder(from: folderURL) else {
            Log.library.debug("🔍 AudiobookManager: Folder import failed, checking for single audio file with CUE")

            if let match = CUEParser.singleFileCUE(in: folderURL) {
                Log.library.debug("🎵 AudiobookManager: Found CUE + audio file, importing as single file audiobook")
                Log.library.debug("   Audio file: \(match.audioFile.lastPathComponent)")

                // Import as single file but use CUE metadata for chapters
                await importCUEBasedAudiobook(audioFile: match.audioFile, cueFile: match.cue)
                return
            }

            await reportImportFailure(.noAudio(folderURL.lastPathComponent))
            return
        }

        await copyAndPersist(folderAudiobook, sourceFolderURL: folderURL)
    }

    /// Copies a folder audiobook into the library and stores it with its chapters.
    private nonisolated func copyAndPersist(_ folderAudiobook: FolderAudiobook, sourceFolderURL: URL) async {
        let localFolderURL: URL
        do {
            localFolderURL = try await copyFolderToDocuments(from: sourceFolderURL, folderAudiobook: folderAudiobook)
        } catch {
            await reportImportFailure(error)
            return
        }

        // Persist on the main model context; clean up the copy if persistence fails.
        do {
            try await MainActor.run {
                if let existing = entryAwaitingFolder(at: localFolderURL, duration: folderAudiobook.totalDuration) {
                    Log.library.debug("🔗 AudiobookManager: Folder fills the missing audio of an existing book")
                    addToRun(existing)
                    fetchAudiobooks()
                    return
                }
                let context = swiftDataController.context
                let audiobook = AudiobookModel(
                    title: folderAudiobook.title,
                    author: folderAudiobook.author,
                    narrator: folderAudiobook.narrator,
                    fileURL: AudiobookModel.storedPath(for: localFolderURL),
                    duration: folderAudiobook.totalDuration,
                    currentPosition: 0,
                    isFinished: false,
                    coverImageData: folderAudiobook.coverImage?.coverJPEGData(),
                    dateAdded: Date(),
                    lastPlayed: Date.distantPast
                )
                context.insert(audiobook)
                for item in folderAudiobook.chapters {
                    let chapter = ChapterModel(
                        title: item.title,
                        chapterNumber: Int16(clamping: item.chapterNumber),
                        startTime: item.startTimeInBook,
                        endTime: item.startTimeInBook + item.duration
                    )
                    chapter.audiobook = audiobook
                    context.insert(chapter)
                }
                try context.save()
                addToRun(audiobook, isNew: true)
                fetchAudiobooks()
            }
        } catch {
            try? FileManager.default.removeItem(at: localFolderURL)
            await reportImportFailure(ImportError.notSaved(error))
        }
    }
}
