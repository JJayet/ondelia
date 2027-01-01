//
//  AudiobookShelfAPITests.swift
//  IsoraTests
//

import AudiobookShelfClient
import Testing
import Foundation
@testable import Isora

@Suite("AudiobookShelf API")
struct AudiobookShelfAPITests {
    @Test("Server filenames cannot leave the download folder")
    func safeFilename() {
        #expect(AudiobookShelfAPI.safeFilename("Dune.zip") == "Dune.zip")
        #expect(AudiobookShelfAPI.safeFilename("../../etc/passwd") == "download..-..-etc-passwd")
        #expect(AudiobookShelfAPI.safeFilename("") == "download")
    }

    @Test("A finished download keeps the server's filename; an error page is refused")
    func keepDownload() throws {
        let url = try #require(URL(string: "https://host/api/items/a/download"))
        func downloaded() throws -> URL {
            let file = URL.temporaryDirectory.appending(path: UUID().uuidString)
            try Data("zip".utf8).write(to: file)
            return file
        }

        let ok = HTTPURLResponse(url: url, statusCode: 200, httpVersion: nil, headerFields: [
            "Content-Disposition": #"attachment; filename="Dune.zip""#
        ])
        let root = URL.temporaryDirectory.appending(path: UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: root) }
        let kept = try AudiobookShelfAPI.keepDownload(at: try downloaded(), response: ok, item: "li_a", in: root)
        #expect(kept.lastPathComponent == "Dune.zip")
        #expect(FileManager.default.fileExists(atPath: kept.path))

        let denied = HTTPURLResponse(url: url, statusCode: 401, httpVersion: nil, headerFields: nil)
        #expect(throws: AudiobookShelfAPI.Failure.self) {
            try AudiobookShelfAPI.keepDownload(at: try downloaded(), response: denied, item: "li_a", in: root)
        }

        // What the next launch finds if the app is killed before the import runs.
        let empty = root.appending(path: "li_b/interrupted")
        try FileManager.default.createDirectory(at: empty, withIntermediateDirectories: true)
        let pending = AudiobookShelfAPI.pendingDownloads(in: root)
        #expect(pending.map(\.item) == ["li_a"])
        #expect(pending.map(\.file) == [kept])
        #expect(!FileManager.default.fileExists(atPath: root.appending(path: "li_b").path))
    }

    @Test("Progress has a fraction only when the size is known")
    @MainActor func progressFraction() {
        typealias Progress = AudiobookShelfService.DownloadProgress
        #expect(Progress(received: 50, expected: 200).fraction == 0.25)
        #expect(Progress(received: 50, expected: nil).fraction == nil)
        #expect(Progress(received: 300, expected: 200).fraction == 1)
    }

    @Test("A task description round-trips id, account and title, and older ones still parse")
    func taskDescription() {
        let described = AudiobookShelfDownloader.describe(id: "li_a", account: "acc", title: "Dune\nMessiah")
        #expect(AudiobookShelfDownloader.parse(described)?.id == "li_a")
        #expect(AudiobookShelfDownloader.parse(described)?.account == "acc")
        #expect(AudiobookShelfDownloader.parse(described)?.title == "Dune\nMessiah")
        #expect(AudiobookShelfDownloader.parse("li_a\nDune")?.account == nil)
        #expect(AudiobookShelfDownloader.parse("li_a\nDune")?.title == "Dune")
        #expect(AudiobookShelfDownloader.parse("li_a")?.id == "li_a")
        #expect(AudiobookShelfDownloader.parse("li_a")?.title == "")
        #expect(AudiobookShelfDownloader.parse(nil) == nil)
    }
}

@MainActor
@Suite("AudiobookShelf accounts")
struct AudiobookShelfAccountTests {
    @Test("The single account's keys become the first account, with its server library")
    func legacyAccount() throws {
        let suite = "abs-legacy-\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        #expect(AudiobookShelfService.legacyAccount(defaults: defaults) == nil)

        defaults.set("http://nas:13378", forKey: AudiobookShelfService.Defaults.server)
        defaults.set("jo", forKey: AudiobookShelfService.Defaults.username)
        defaults.set("lib_1", forKey: AudiobookShelfService.Defaults.library)
        let account = try #require(AudiobookShelfService.legacyAccount(defaults: defaults))
        #expect(account.server.absoluteString == "http://nas:13378")
        #expect(account.library == "lib_1")
        #expect(account.id == AudiobookShelfAccount.id(server: account.server, username: "jo"))
    }

    @Test("A refusal while signing in gives its code, and not the words meant for a saved sign-in")
    func signInMessage() {
        typealias Failure = AudiobookShelfAPI.Failure
        for code in [401, 403] {
            let message = AudiobookShelfAPI.signInMessage(for: Failure.http(code))
            #expect(message.contains("\(code)"))
            #expect(message != Failure.http(code).localizedDescription)
        }
        for failure in [Failure.badCredentials, .http(500), .invalidServer, .ssoRefused] {
            #expect(AudiobookShelfAPI.signInMessage(for: failure) == failure.localizedDescription)
        }
    }
}
