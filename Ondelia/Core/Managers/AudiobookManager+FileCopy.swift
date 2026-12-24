import Foundation
import LibraryModels
import Playback
import SwiftData
import UIKit

extension AudiobookManager {
    /// Copies an audio file into the library folder, under a name nothing else there has or claims.
    nonisolated func copyFileToDocuments(from sourceURL: URL) async throws(ImportError) -> URL {
        let hasAccess = sourceURL.startAccessingSecurityScopedResource()
        defer { if hasAccess { sourceURL.stopAccessingSecurityScopedResource() } }

        let name = sourceURL.lastPathComponent
        let stem = sourceURL.deletingPathExtension().lastPathComponent
        let suffix = sourceURL.pathExtension.isEmpty ? "" : ".\(sourceURL.pathExtension)"
        let claimed = await claimedNames()
        do {
            let library = try Self.makeLibraryFolder()
            let destination = Self.freeURL(for: name, in: library, claimed: claimed) { "\(stem)_\($0)\(suffix)" }
            try copyAudio(from: sourceURL, to: destination)
            destination.disableFileProtection()
            Log.library.debug("✅ AudiobookManager: File copied into the library")
            return destination
        } catch {
            throw Self.copyError(error, of: name)
        }
    }

    /// Copies a folder audiobook's files, its cover and a manifest into the library folder.
    /// - Parameter onFileCopied: reports each copied file, off the main actor.
    nonisolated func copyFolderToDocuments(
        from sourceFolderURL: URL,
        folderAudiobook: FolderAudiobook,
        onFileCopied: (@Sendable (Int, String) -> Void)? = nil
    ) async throws(ImportError) -> URL {
        let hasAccess = sourceFolderURL.startAccessingSecurityScopedResource()
        defer { if hasAccess { sourceFolderURL.stopAccessingSecurityScopedResource() } }

        let name = sourceFolderURL.lastPathComponent
            .replacingOccurrences(of: "[", with: "")
            .replacingOccurrences(of: "]", with: "")
        let duration = folderAudiobook.totalDuration
        let claimed = await claimedNames(sparing: name, duration: duration)
        let destination: URL
        do {
            let library = try Self.makeLibraryFolder()
            destination = Self.freeURL(for: name, in: library, claimed: claimed) { "\(name) (\($0))" }
            try FileManager.default.createDirectory(at: destination, withIntermediateDirectories: true)
        } catch {
            throw Self.copyError(error, of: name)
        }
        do {
            try copyContents(of: folderAudiobook, from: sourceFolderURL, to: destination, onFileCopied: onFileCopied)
            destination.disableFileProtection()
            return destination
        } catch {
            // No partial copy: it would look like the whole book.
            try? FileManager.default.removeItem(at: destination)
            throw Self.copyError(error, of: name)
        }
    }

    private nonisolated func copyContents(
        of folderAudiobook: FolderAudiobook,
        from source: URL,
        to destination: URL,
        onFileCopied: (@Sendable (Int, String) -> Void)?
    ) throws {
        let fileManager = FileManager.default
        // One check for the whole folder: file by file, it would fill the device before failing.
        if !Self.isInOwnContainer(source) {
            try FreeSpace.check(for: folderAudiobook.chapters.reduce(0) { $0 + $1.fileSize })
        }
        var copiedFiles = 0
        for (index, chapter) in folderAudiobook.chapters.enumerated() {
            let file = try SafeImportPath.containedFileURL(for: chapter.fileName, inside: source)
            let copy = try SafeImportPath.resolvedURL(for: chapter.fileName, inside: destination)
            guard fileManager.fileExists(atPath: file.path) else {
                Log.library.warning("⚠️ AudiobookManager: A chapter's file is missing from the folder")
                continue
            }
            try fileManager.createDirectory(at: copy.deletingLastPathComponent(), withIntermediateDirectories: true)
            try copyAudio(from: file, to: copy)
            copiedFiles += 1
            onFileCopied?(index, chapter.fileName)
        }
        guard copiedFiles > 0 else { throw ImportError.noAudio(source.lastPathComponent) }

        if let cover = folderAudiobook.coverImage?.coverJPEGData() {
            try cover.write(to: destination.appendingPathComponent("cover.jpg"))
        }
        // What playback reads the folder by.
        try createFolderManifest(folderAudiobook: folderAudiobook)
            .write(to: destination.appendingPathComponent("audiobook_manifest.json"))
    }

    /// The library folder, made when it is not there yet.
    nonisolated static func makeLibraryFolder() throws -> URL {
        let folder = AudiobookModel.libraryFolderURL
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        return folder
    }

    private nonisolated static func copyError(_ error: any Error, of name: String) -> ImportError {
        Log.library.error("❌ AudiobookManager: Copy failed: \(error)")
        return error as? ImportError ?? .notCopied(name, error)
    }

    // MARK: - Copying one file

    /// Copies one audio file, whole or not at all.
    ///
    /// A file already in the app's container — received by AirDrop, unpacked or downloaded — is
    /// cloned by the file system: at once, taking no more space however large it is. Any other
    /// is read through, with progress, once there is room for it.
    nonisolated func copyAudio(from source: URL, to destination: URL) throws {
        let fileManager = FileManager.default
        guard !Self.isInOwnContainer(source) else {
            if fileManager.fileExists(atPath: destination.path) { try fileManager.removeItem(at: destination) }
            // A link would be copied as a link.
            try fileManager.copyItem(at: source.resolvingSymlinksInPath(), to: destination)
            return
        }
        let size = try fileManager.attributesOfItem(atPath: source.path)[.size] as? Int64 ?? -1
        try FreeSpace.check(for: size)
        try streamCopyFile(from: source, to: destination)
        let copied = try fileManager.attributesOfItem(atPath: destination.path)[.size] as? Int64 ?? 0
        guard size == copied else {
            try? fileManager.removeItem(at: destination)
            throw CocoaError(.fileWriteUnknown)
        }
    }

    nonisolated static func isInOwnContainer(_ url: URL) -> Bool {
        let home = URL(fileURLWithPath: NSHomeDirectory()).resolvingSymlinksInPath().path
        return url.resolvingSymlinksInPath().path.hasPrefix(home + "/")
    }

    // MARK: - Streaming copy with progress
    nonisolated func streamCopyFile(from: URL, to: URL) throws {
        let fm = FileManager.default
        let readHandle = try FileHandle(forReadingFrom: from)
        var writeHandle: FileHandle?
        do {
            if fm.fileExists(atPath: to.path) { try fm.removeItem(at: to) }
            guard fm.createFile(atPath: to.path, contents: nil) else {
                throw CocoaError(.fileWriteUnknown)
            }
            writeHandle = try FileHandle(forWritingTo: to)

            let chunkSize = 512 * 1024 // 512 KB chunks
            let total = (try? fm.attributesOfItem(atPath: from.path)[.size] as? Int64) ?? 0
            var copied: Int64 = 0
            var chunks = 0
            while true {
                let data = try autoreleasepool {
                    try readHandle.read(upToCount: chunkSize)
                }
                guard let data, !data.isEmpty else { break }
                try writeHandle?.write(contentsOf: data)
                copied += Int64(data.count)
                chunks += 1
                // Every 4 MB: enough steps for a smooth bar, few enough not to flood the main actor.
                if total > 0, chunks % 8 == 0 {
                    let fraction = Double(copied) / Double(total)
                    Task { await self.updateProgress { $0.copied = fraction } }
                }
            }
            Task { await self.updateProgress { $0.copied = nil } }
            try writeHandle?.synchronize()
            try readHandle.close()
            try writeHandle?.close()
        } catch {
            Task { await self.updateProgress { $0.copied = nil } }
            try? readHandle.close()
            try? writeHandle?.close()
            try? fm.removeItem(at: to)
            throw error
        }
    }
    
    nonisolated func createFolderManifest(folderAudiobook: FolderAudiobook) throws -> Data {
        let manifest: [String: Any] = [
            "title": folderAudiobook.title,
            "author": folderAudiobook.author ?? "",
            "narrator": folderAudiobook.narrator ?? "",
            "totalDuration": folderAudiobook.totalDuration,
            "chapters": folderAudiobook.chapters.map { chapter in
                [
                    "title": chapter.title,
                    "fileName": chapter.fileName,
                    "duration": chapter.duration,
                    "startTime": chapter.startTimeInBook,
                    "chapterNumber": chapter.chapterNumber
                ]
            }
        ]
        
        return try JSONSerialization.data(withJSONObject: manifest, options: .prettyPrinted)
    }
    
}
