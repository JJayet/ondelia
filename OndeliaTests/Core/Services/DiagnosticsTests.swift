import Foundation
import Testing
@testable import Isora

struct DiagnosticsTests {
    @Test("Reports are listed newest first, and only the last thirty are kept")
    func keepsTheNewest() throws {
        let folder = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: folder) }
        let start = Date(timeIntervalSince1970: 1_800_000_000)

        for day in 0..<32 {
            Diagnostics.keep(Data("\(day)".utf8), kind: "metrics", at: start.addingTimeInterval(Double(day) * 86_400), in: folder)
        }

        let reports = Diagnostics.reports(in: folder)
        #expect(reports.count == 30)
        #expect(try String(contentsOf: #require(reports.first), encoding: .utf8) == "31")
        #expect(try String(contentsOf: #require(reports.last), encoding: .utf8) == "2")
    }

    @Test("Audio the server still has stays out of the device's backup, a folder with all it holds")
    func excludesFromBackup() throws {
        let folder = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }

        folder.excludeFromBackup()

        // A fresh URL: the old one answers from its cache.
        let values = try URL(fileURLWithPath: folder.path).resourceValues(forKeys: [.isExcludedFromBackupKey])
        #expect(values.isExcludedFromBackup == true)
    }
}
