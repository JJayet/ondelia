import Foundation
import Testing
@testable import Isora

@Suite("Files dropped on the Library")
struct DroppedFilesTests {
    @Test("Files of the same name are both kept, each in its own folder")
    func sameName() throws {
        let root = URL.temporaryDirectory.appending(path: UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: root) }
        let source = root.appending(path: "source")
        try FileManager.default.createDirectory(at: source, withIntermediateDirectories: true)
        let file = source.appending(path: "01.mp3")
        try Data("audio".utf8).write(to: file)

        let first = try DroppedFiles.keep(file, or: nil, in: root.appending(path: "0"))
        let second = try DroppedFiles.keep(file, or: nil, in: root.appending(path: "1"))
        #expect(first != second)
        #expect(first.lastPathComponent == "01.mp3")
        #expect(try Data(contentsOf: second) == Data("audio".utf8))
    }

    @Test("What could not be read says why")
    func unreadable() {
        #expect(throws: CocoaError.self) {
            try DroppedFiles.keep(nil, or: CocoaError(.fileNoSuchFile), in: .temporaryDirectory)
        }
        #expect(throws: CocoaError.self) {
            try DroppedFiles.keep(nil, or: nil, in: .temporaryDirectory)
        }
    }
}
