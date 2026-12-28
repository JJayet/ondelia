import LibraryModels
import Testing
import Foundation
import SQLite3
import SwiftData
@testable import Isora

@MainActor
struct DatabaseBackupServiceTests {
    @Test("A backup of the current store still opens with the migration plan")
    func backupKeepsVersionedSchema() throws {
        let folder = URL.temporaryDirectory.appending(path: UUID().uuidString)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let storeURL = folder.appending(path: "default.store")
        let schema = Schema(versionedSchema: IsoraCurrentSchema.self)
        let id = UUID()
        do {
            let container = try ModelContainer(
                for: schema,
                migrationPlan: IsoraMigrationPlan.self,
                configurations: [ModelConfiguration(schema: schema, url: storeURL, cloudKitDatabase: .none)]
            )
            container.mainContext.insert(AudiobookModel(id: id, title: "Dune"))
            container.mainContext.insert(CollectionModel(name: "Sci-fi"))
            try container.mainContext.save()
        }

        let backup = try #require(DatabaseBackupService.backUp(storeURL: storeURL))
        defer { try? FileManager.default.removeItem(at: backup) }
        let copy = backup.appending(path: storeURL.lastPathComponent)

        let restored = try ModelContainer(
            for: schema,
            migrationPlan: IsoraMigrationPlan.self,
            configurations: [ModelConfiguration(schema: schema, url: copy, cloudKitDatabase: .none)]
        )
        #expect(try restored.mainContext.fetch(FetchDescriptor<AudiobookModel>()).map(\.id) == [id])
        #expect(try restored.mainContext.fetchCount(FetchDescriptor<CollectionModel>()) == 1)
    }

    @Test("A backup waits for the write that has the store locked")
    func waitsForWrite() throws {
        let folder = URL.temporaryDirectory.appending(path: UUID().uuidString)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let storeURL = folder.appending(path: "default.store")
        var opened: OpaquePointer?
        try #require(sqlite3_open(storeURL.path, &opened) == SQLITE_OK)
        nonisolated(unsafe) let writer = opened
        try #require(sqlite3_exec(writer, "CREATE TABLE books (title TEXT); BEGIN EXCLUSIVE", nil, nil, nil) == SQLITE_OK)
        DispatchQueue.global().asyncAfter(deadline: .now() + 0.3) {
            sqlite3_exec(writer, "COMMIT", nil, nil, nil)
            sqlite3_close(writer)
        }

        let backup = try #require(DatabaseBackupService.backUp(storeURL: storeURL))
        try? FileManager.default.removeItem(at: backup)
    }

    @Test("A file that is not a database fails validation")
    func garbageFailsValidation() throws {
        let url = URL.temporaryDirectory.appending(path: "\(UUID().uuidString).store")
        defer { try? FileManager.default.removeItem(at: url) }
        try Data("not sqlite".utf8).write(to: url)
        #expect(!DatabaseBackupService.validate(url))
    }

    @Test("A restore is staged, then swapped in before the store opens, keeping the old files aside")
    func stagedRestore() throws {
        let folder = URL.temporaryDirectory.appending(path: UUID().uuidString)
        let backup = folder.appending(path: "backup")
        try FileManager.default.createDirectory(at: backup, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let storeURL = folder.appending(path: "default.store")
        let schema = Schema(versionedSchema: IsoraCurrentSchema.self)
        let id = UUID()
        do {
            let container = try ModelContainer(
                for: schema,
                migrationPlan: IsoraMigrationPlan.self,
                configurations: [ModelConfiguration(schema: schema, url: storeURL, cloudKitDatabase: .none)]
            )
            container.mainContext.insert(AudiobookModel(id: id, title: "Dune"))
            try container.mainContext.save()
        }
        let saved = try #require(DatabaseBackupService.backUp(storeURL: storeURL))
        defer { try? FileManager.default.removeItem(at: saved) }
        try FileManager.default.moveItem(at: saved.appending(path: "default.store"), to: backup.appending(path: "default.store"))
        let live = try Data(contentsOf: storeURL)

        try DatabaseBackupService.restore(backup, storeURL: storeURL)
        #expect(try Data(contentsOf: storeURL) == live, "the live store must not change until the next launch")

        DatabaseBackupService.applyStagedRestore(storeURL: storeURL)
        #expect(!FileManager.default.fileExists(atPath: DatabaseBackupService.stagedRestoreURL(for: storeURL).path))
        #expect(try Data(contentsOf: URL(fileURLWithPath: storeURL.path + ".replaced")) == live)
        #expect(DatabaseBackupService.validate(storeURL))
    }
}
