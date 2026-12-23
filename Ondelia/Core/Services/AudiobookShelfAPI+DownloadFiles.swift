import AudiobookShelfClient
import Foundation

/// Downloaded files on this device, between the server and the import.
extension AudiobookShelfAPI {
    /// Where finished downloads wait for their import. Application Support, not the temporary
    /// directory: the app can be killed between download and import, and the file must still
    /// be there at the next launch for `pendingDownloads` to find.
    static var pendingDownloadsFolder: URL {
        URL.applicationSupportDirectory.appending(path: "AudiobookShelfDownloads", directoryHint: .isDirectory)
    }

    /// Downloads a previous launch left unimported, with the item each came from.
    ///
    /// Laid out as `<item id>/<one folder per download>/<file>`, so the item id survives a
    /// relaunch. Empty folders — from an interrupted move, or an import that finished — are
    /// deleted on the way.
    static func pendingDownloads(in root: URL = pendingDownloadsFolder) -> [(item: String, file: URL)] {
        let fileManager = FileManager.default
        func contents(_ folder: URL) -> [URL] {
            (try? fileManager.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)) ?? []
        }
        return contents(root).flatMap { itemFolder in
            let downloads = contents(itemFolder).compactMap { download -> (item: String, file: URL)? in
                guard let file = contents(download).first else {
                    try? fileManager.removeItem(at: download)
                    return nil
                }
                return (itemFolder.lastPathComponent, file)
            }
            if downloads.isEmpty { try? fileManager.removeItem(at: itemFolder) }
            return downloads
        }
    }

    /// Moves a finished download of `item` into a fresh folder under `root` and returns
    /// the file. The download's own location is deleted as soon as its delegate call returns.
    ///
    /// The server answers with a zip of the item's folder, or with the audio file itself when
    /// the item is a single file. Both keep the server's filename, whose extension is what the
    /// import pipeline dispatches on.
    static func keepDownload(
        at location: URL,
        response: URLResponse?,
        item: String,
        in root: URL = pendingDownloadsFolder
    ) throws -> URL {
        guard let response else { throw Failure.unexpectedResponse }
        try check(response)

        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        // A book can weigh gigabytes, and it is deleted once imported: not worth an iCloud backup.
        root.excludeFromBackup()

        let folder = root.appending(path: safeFilename(item)).appending(path: UUID().uuidString)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let name = response.suggestedFilename.map(safeFilename) ?? "\(safeFilename(item)).zip"
        let destination = folder.appending(path: name)
        try FileManager.default.moveItem(at: location, to: destination)
        return destination
    }

    /// A server-supplied name, reduced to a single path component.
    static func safeFilename(_ name: String) -> String {
        let cleaned = name.replacingOccurrences(of: "/", with: "-").replacingOccurrences(of: ":", with: "-")
        return cleaned.isEmpty || cleaned.hasPrefix(".") ? "download\(cleaned)" : cleaned
    }
}
