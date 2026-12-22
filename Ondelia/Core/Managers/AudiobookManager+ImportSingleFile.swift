import Foundation
import SwiftData
import UIKit

extension AudiobookManager {
    /// Imports one audio file whose chapters are in a CUE sheet.
    nonisolated func importCUEBasedAudiobook(audioFile: URL, cueFile: CUEFile) async {
        var metadata = await MetadataExtractor.extractMetadata(from: audioFile)
        guard metadata.duration > 0 else { return await reportUnreadable(audioFile) }
        // The sheet was written for this book; the file's own tags often name one track.
        metadata.title = cueFile.title ?? metadata.title
        metadata.author = cueFile.performer ?? metadata.author

        let ends = cueFile.tracks.dropFirst().map(\.startTime) + [metadata.duration]
        let chapters = zip(cueFile.tracks, ends).map { track, end in
            ChapterInfo(title: track.title, startTime: track.startTime, endTime: end, chapterNumber: track.number)
        }
        do {
            let file = try await copyFileToDocuments(from: audioFile)
            await addToLibrary(file, metadata: metadata, chapters: chapters)
        } catch {
            await reportImportFailure(error)
        }
    }

    /// Imports one audio file.
    /// - Parameters:
    ///   - fallbackCover: used when the file carries no artwork of its own.
    ///   - refetchesLibrary: false when the caller refetches once after a run of files; the book
    ///     is still added to `audiobooks`, so a later file of the run sees it as a duplicate.
    nonisolated func importAudiobook(
        from url: URL,
        fallbackCover: UIImage? = nil,
        refetchesLibrary: Bool = true
    ) async {
        await MainActor.run { isImporting = true }
        let hasAccess = url.startAccessingSecurityScopedResource()
        defer { if hasAccess { url.stopAccessingSecurityScopedResource() } }

        // A file the library already holds is either a duplicate to skip, or the missing file
        // of a book that is still in the library and can be put straight back.
        if await resolveExistingEntry(for: url) { return }

        var metadata = await MetadataExtractor.extractMetadata(from: url)
        guard metadata.duration > 0 else { return await reportUnreadable(url) }
        metadata.coverImage = metadata.coverImage ?? fallbackCover
        do {
            let file = try await copyFileToDocuments(from: url)
            let chapters = await MetadataExtractor.extractChapters(from: file)
            // The album tag names the book these chapter files belong to. It is the only place
            // that name survives when a file provider stages each file separately.
            await addToLibrary(
                file, metadata: metadata, chapters: chapters,
                mergeTitle: metadata.album, refetchesLibrary: refetchesLibrary
            )
        } catch {
            await reportImportFailure(error)
        }
    }

    private nonisolated func reportUnreadable(_ url: URL) async {
        Log.library.error("❌ AudiobookManager: No audio could be read from a file")
        await reportImportFailure(ImportError.noAudio(url.deletingPathExtension().lastPathComponent))
    }

    /// Adds the entry for a file already in the library folder. The file goes again when the
    /// entry cannot be saved.
    private func addToLibrary(
        _ file: URL,
        metadata: AudiobookMetadata,
        chapters: [ChapterInfo],
        mergeTitle: String? = nil,
        refetchesLibrary: Bool = true
    ) {
        let context = swiftDataController.context
        let audiobook = AudiobookModel(
            title: metadata.title,
            author: metadata.author,
            narrator: metadata.narrator,
            fileURL: AudiobookModel.storedPath(for: file),
            duration: metadata.duration,
            currentPosition: 0,
            isFinished: false,
            coverImageData: metadata.coverImage?.coverJPEGData(),
            dateAdded: Date(),
            lastPlayed: Date.distantPast
        )
        context.insert(audiobook)
        for info in chapters {
            let chapter = ChapterModel(
                title: info.title,
                chapterNumber: Int16(clamping: info.chapterNumber),
                startTime: info.startTime,
                endTime: info.endTime
            )
            chapter.audiobook = audiobook
            context.insert(chapter)
        }
        do {
            try context.save()
        } catch {
            // Else the entry is saved with the next change, for a file that is gone.
            context.delete(audiobook)
            try? FileManager.default.removeItem(at: file)
            reportImportFailure(ImportError.notSaved(error))
            return
        }
        addToBatch(audiobook, isNew: true)
        if pendingMergeTitle == nil, let mergeTitle, !mergeTitle.isEmpty { pendingMergeTitle = mergeTitle }
        if refetchesLibrary {
            fetchAudiobooks()
        } else {
            onDevice.insert(audiobook.id)
            audiobooks.append(audiobook)
        }
    }
}
