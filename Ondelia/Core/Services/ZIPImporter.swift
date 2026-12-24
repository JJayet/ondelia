import Foundation
import Playback
import ZIPFoundation

enum ZIPImporter {
    static let maximumEntryCount = 10_000
    static let maximumEntrySize: UInt64 = 4 * 1_024 * 1_024 * 1_024
    static let maximumExpandedSize: UInt64 = 20 * 1_024 * 1_024 * 1_024
    static let maximumCompressionRatio: UInt64 = 200
    
    /// Unpacks an archive into a temporary folder and finds the audiobook in it. Throws an
    /// `ImportError` that says what is wrong, leaving nothing behind.
    ///
    /// Synchronous on purpose: the only caller already runs off the main actor, so wrapping
    /// this in a continuation only bought an extra thread hop.
    static func importZIPFile(from zipURL: URL) throws(ImportError) -> (folder: URL, root: URL) {
        let name = zipURL.deletingPathExtension().lastPathComponent
        // Create temporary extraction directory
        let tempDirectory = FileManager.default.temporaryDirectory
            .appendingPathComponent("AudiobookExtraction")
            .appendingPathComponent(UUID().uuidString)
        
        do {
            try extractZIP(from: zipURL, to: tempDirectory)
        } catch {
            Log.library.error("❌ ZIPImporter: Failed to extract ZIP file: \(error)")
            cleanupDirectory(at: tempDirectory)
            throw importError(for: error, name: name)
        }
        
        // Validate audiobook content
        guard let audiobookFolder = validateAudiobookContent(in: tempDirectory) else {
            Log.library.error("❌ ZIPImporter: No valid audiobook content found")
            cleanupDirectory(at: tempDirectory)
            throw .noAudio(name)
        }
        
        Log.library.debug("✅ ZIPImporter: Successfully validated audiobook content")
        // The extraction root travels with the folder: it is the only thing safe to delete
        // afterwards, and it is not derivable from the folder — an archive with audio at its
        // root makes the two the same directory.
        return (folder: audiobookFolder, root: tempDirectory)
    }
    
    private static func importError(for error: any Error, name: String) -> ImportError {
        switch error {
        case let error as ImportError: error
        case let error as ZIPImportError: .refusedArchive(name, reason: error.localizedDescription)
        case is Archive.ArchiveError: .refusedArchive(name, reason: ZIPImportError.damaged.localizedDescription)
        default: .notCopied(name, error)
        }
    }
    
    private static func extractZIP(from zipURL: URL, to destinationURL: URL) throws {
        Log.library.debug("📦 ZIPImporter: Extracting ZIP file \(zipURL.lastPathComponent) to \(destinationURL.path)")

        // Create the destination directory if it doesn't exist
        if !FileManager.default.fileExists(atPath: destinationURL.path) {
            try FileManager.default.createDirectory(at: destinationURL, withIntermediateDirectories: true, attributes: nil)
        }

        let archive = try Archive(url: zipURL, accessMode: .read)

        Log.library.debug("📊 ZIPImporter: Starting ZIP extraction...")

        // Every entry is looked at before any is written: an archive with a bad one in its middle,
        // or too large for the device, is refused at once.
        var entryCount = 0
        var expandedSize: UInt64 = 0
        for entry in archive {
            entryCount += 1
            guard entryCount <= maximumEntryCount else {
                throw ZIPImportError.tooManyEntries
            }
            guard entry.type != .symlink else {
                throw ZIPImportError.symbolicLink(entry.path)
            }
            guard entry.uncompressedSize <= maximumEntrySize else {
                throw ZIPImportError.entryTooLarge(entry.path)
            }
            let (newExpandedSize, overflow) = expandedSize.addingReportingOverflow(entry.uncompressedSize)
            guard !overflow, newExpandedSize <= maximumExpandedSize else {
                throw ZIPImportError.archiveTooLarge
            }
            if entry.compressedSize == 0 {
                guard entry.uncompressedSize == 0 else {
                    throw ZIPImportError.suspiciousCompression(entry.path)
                }
            } else {
                guard entry.uncompressedSize / entry.compressedSize <= maximumCompressionRatio else {
                    throw ZIPImportError.suspiciousCompression(entry.path)
                }
            }

            expandedSize = newExpandedSize
        }
        // The only copy the import makes: from here the library clones the files.
        try FreeSpace.check(for: Int64(clamping: expandedSize))

        var extractedCount = 0
        for entry in archive {
            let entryDestinationURL = try SafeImportPath.resolvedURL(
                for: entry.path,
                inside: destinationURL
            )

            // Ensure the directory structure exists
            let entryDirectory = entryDestinationURL.deletingLastPathComponent()
            if !FileManager.default.fileExists(atPath: entryDirectory.path) {
                try FileManager.default.createDirectory(at: entryDirectory, withIntermediateDirectories: true, attributes: nil)
            }

            // Skip if it's a directory entry
            if entry.type == .directory {
                extractedCount += 1
                continue
            }

            try extractFile(entry, from: archive, to: entryDestinationURL)
            extractedCount += 1
            Log.library.debug("   ✅ Extracted: \(entry.path)")
        }

        Log.library.debug("✅ ZIPImporter: Successfully extracted \(extractedCount) files")
    }

    /// Writes one entry, stopping at its declared size. The limits above only see declared sizes,
    /// and inflating does not stop there: a lying header would otherwise expand without bound.
    /// Capping each entry at its declared size also keeps the total under `maximumExpandedSize`.
    private static func extractFile(_ entry: Entry, from archive: Archive, to url: URL) throws {
        guard FileManager.default.createFile(atPath: url.path, contents: nil) else {
            throw CocoaError(.fileWriteUnknown, userInfo: [NSFilePathErrorKey: url.path])
        }
        let handle = try FileHandle(forWritingTo: url)
        defer { try? handle.close() }
        var written: UInt64 = 0
        _ = try archive.extract(entry) { chunk in
            written += UInt64(chunk.count)
            guard written <= entry.uncompressedSize else { throw ZIPImportError.entryTooLarge(entry.path) }
            try handle.write(contentsOf: chunk)
        }
    }
    
    static func validateAudiobookContent(in directory: URL) -> URL? {
        let fileManager = FileManager.default

        do {
            // Every audio file however deep, from the deepest folder holding them all: a wrapper
            // folder still names the book, and sibling Disc 1 and Disc 2 folders both come along.
            // Picking one subfolder imported one disc, and the cleanup deleted the rest.
            let audioFiles = FolderImporter.audioFiles(in: directory)
            var targetDirectory = directory
            if let first = audioFiles.first {
                var common = first.deletingLastPathComponent().standardizedFileURL.pathComponents
                for file in audioFiles.dropFirst() {
                    let parent = file.deletingLastPathComponent().standardizedFileURL.pathComponents
                    common = Array(zip(common, parent).prefix { $0 == $1 }.map(\.0))
                }
                let root = directory.standardizedFileURL.pathComponents
                if common.count > root.count, common.starts(with: root) {
                    targetDirectory = URL(fileURLWithPath: NSString.path(withComponents: common), isDirectory: true)
                }
            }

            // Validate audiobook criteria
            guard !audioFiles.isEmpty else {
                Log.library.error("❌ ZIPImporter: No audio files found")
                return nil
            }
            
            // Check for CUE files in the target directory
            let cueFiles = CUEParser.findCUEFiles(in: targetDirectory)
            if !cueFiles.isEmpty {
                Log.library.debug("🎵 ZIPImporter: Found \(cueFiles.count) CUE file(s) in extracted content")
                
                // If we have CUE files, validate that we can parse them and find associated audio
                for cueFileURL in cueFiles {
                    if let parsedCUE = CUEParser.parseCUEFile(at: cueFileURL) {
                        if let _ = CUEParser.matchCUEWithAudioFile(cueFile: parsedCUE, in: targetDirectory) {
                            Log.library.debug("✅ ZIPImporter: Valid CUE-based audiobook found")
                            return targetDirectory
                        }
                    }
                }
            }
            
            // Only empty files are refused. The 1 MB-per-file and 10 MB-total minimums this used
            // to apply rejected real books — a children's audiobook is one 8 MB m4b — while a
            // lone audio file picked from Files had no minimum at all.
            var totalSize: Int64 = 0
            var validAudioFiles = 0

            for audioFile in audioFiles {
                let attributes = try fileManager.attributesOfItem(atPath: audioFile.path)
                let fileSize = attributes[.size] as? Int64 ?? 0
                if fileSize > 0 {
                    totalSize += fileSize
                    validAudioFiles += 1
                }
            }

            guard validAudioFiles >= 1 else {
                Log.library.error("❌ ZIPImporter: Only empty audio files found")
                return nil
            }
            
            Log.library.debug("✅ ZIPImporter: Valid audiobook found - \(validAudioFiles) files, \(ByteCountFormatter.string(fromByteCount: totalSize, countStyle: .file))")
            
            return targetDirectory
            
        } catch {
            Log.library.error("❌ ZIPImporter: Error validating content: \(error)")
            return nil
        }
    }
    
    static func cleanupDirectory(at url: URL) {
        do {
            try FileManager.default.removeItem(at: url)
            Log.library.debug("🗑️ ZIPImporter: Cleaned up temporary directory")
        } catch {
            Log.library.warning("⚠️ ZIPImporter: Failed to cleanup temporary directory: \(error)")
        }
    }
}

private enum ZIPImportError: LocalizedError {
    case tooManyEntries
    case entryTooLarge(String)
    case archiveTooLarge
    case suspiciousCompression(String)
    case symbolicLink(String)
    case damaged

    var errorDescription: String? {
        switch self {
        case .tooManyEntries:
            NSLocalizedString("It contains too many files.", comment: "Why a ZIP was refused")
        case .entryTooLarge(let path):
            String(format: NSLocalizedString("A file in it is too large: %@", comment: "Why a ZIP was refused"), path)
        case .archiveTooLarge:
            NSLocalizedString("It is too large once unpacked.", comment: "Why a ZIP was refused")
        case .suspiciousCompression(let path):
            String(format: NSLocalizedString("A file in it looks unsafe: %@", comment: "Why a ZIP was refused"), path)
        case .symbolicLink(let path):
            String(format: NSLocalizedString("A file in it looks unsafe: %@", comment: "Why a ZIP was refused"), path)
        case .damaged:
            NSLocalizedString("It is damaged, or not a ZIP file.", comment: "Why a ZIP was refused")
        }
    }
}
