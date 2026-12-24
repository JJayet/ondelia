import Foundation

extension URL {
    /// Keeps a file, or a folder with all it holds, out of the device's iCloud and Finder backups.
    func excludeFromBackup() {
        var url = self
        var values = URLResourceValues()
        values.isExcludedFromBackup = true
        try? url.setResourceValues(values)
    }
}
