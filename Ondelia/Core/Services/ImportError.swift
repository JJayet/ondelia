import Foundation

/// Why an import, or part of one, ended without a book. The texts are shown to the listener.
enum ImportError: LocalizedError {
    /// Nothing in the file, folder or archive of this name can be played.
    case noAudio(String)
    /// The archive of this name was refused, and why.
    case refusedArchive(String, reason: String)
    case notEnoughSpace(needed: Int64, available: Int64)
    case notCopied(String, any Error)
    /// Copied, but the library could not store it.
    case notSaved(any Error)

    /// Whether the same file may well import another time, so a caller holding the only copy
    /// of it should keep it.
    var canRetry: Bool {
        switch self {
        case .noAudio, .refusedArchive: false
        case .notEnoughSpace, .notCopied, .notSaved: true
        }
    }

    var errorDescription: String? {
        switch self {
        case .noAudio(let name):
            String(
                format: NSLocalizedString(
                    "\"%@\" contains no audio that can be imported.",
                    comment: "ZIP import failure: the archive has no usable audio, %@ is its name"
                ),
                name
            )
        case .refusedArchive(let name, let reason):
            String(
                format: NSLocalizedString(
                    "\"%1$@\" was not imported. %2$@",
                    comment: "ZIP import refused: the archive's name, then a sentence saying why"
                ),
                name, reason
            )
        case .notEnoughSpace(let needed, let available):
            String(
                format: NSLocalizedString(
                    "There is not enough space on this device: %1$@ needed, %2$@ available.",
                    comment: "Import failure: sizes needed and available"
                ),
                needed.formatted(.byteCount(style: .file)), available.formatted(.byteCount(style: .file))
            )
        case .notCopied(let name, let error):
            String(
                format: NSLocalizedString(
                    "\"%1$@\" could not be copied: %2$@",
                    comment: "Import failure: the file's name, then the system's reason"
                ),
                name, error.localizedDescription
            )
        case .notSaved(let error):
            String(
                format: NSLocalizedString("The audiobook could not be saved: %@", comment: "Import persistence error"),
                error.localizedDescription
            )
        }
    }
}

/// An input that did not import, or not whole.
struct FailedImport: Sendable {
    let url: URL
    /// See `ImportError.canRetry`.
    let canRetry: Bool
}

/// Room left on the device.
enum FreeSpace {
    /// Left alone by an import: the library itself has to be saved, and iOS misbehaves on a
    /// device filled to the last byte.
    static let reserve: Int64 = 100_000_000

    /// Throws when `bytes` more would not fit where `folder` is. Says nothing when the system
    /// does not know: the copy then finds out by itself.
    static func check(for bytes: Int64, in folder: URL = .documentsDirectory) throws {
        let values = try? folder.resourceValues(forKeys: [.volumeAvailableCapacityForImportantUsageKey])
        guard let available = values?.volumeAvailableCapacityForImportantUsage, available > 0 else { return }
        try check(for: bytes, available: available)
    }

    static func check(for bytes: Int64, available: Int64) throws {
        guard bytes > 0, bytes > available - reserve else { return }
        throw ImportError.notEnoughSpace(needed: bytes + reserve, available: available)
    }
}
