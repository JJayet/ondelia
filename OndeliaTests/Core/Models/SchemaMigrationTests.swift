import LibraryModels
import Testing
import Foundation
import SwiftData
import CoreData
@testable import Isora

@MainActor
struct SchemaMigrationTests {
    @Test("Container built from the migration plan stores and fetches a book")
    func versionedContainerRoundTrips() throws {
        let schema = Schema(versionedSchema: IsoraCurrentSchema.self)
        let container = try ModelContainer(
            for: schema,
            migrationPlan: IsoraMigrationPlan.self,
            configurations: [ModelConfiguration(schema: schema, isStoredInMemoryOnly: true, cloudKitDatabase: .none)]
        )
        let context = container.mainContext

        let id = UUID()
        context.insert(AudiobookModel(id: id, title: "Dune", author: "Herbert"))
        try context.save()

        let books = try context.fetch(FetchDescriptor<AudiobookModel>())
        #expect(books.count == 1)
        #expect(books.first?.id == id)
        #expect(books.first?.title == "Dune")
    }

    /// Hashes of every entity as stores written by schema V1 to V7 hold them, taken from the
    /// released app. A frozen class that no longer gives its hash leaves those stores matching no
    /// version: SwiftData refuses to open them ("Cannot use staged migration with an unknown
    /// model version"). Never edit these; freeze and pin the next released version beside them.
    static let shippedEntityHashes: [String: String] = [
        "AudiobookModel": "3s9I63Vn2ai2Qal6du88xDrLoVcDqM36WmM2WN0EWVo=",
        "AudiobookShelfItemServerModel": "ivcXynB3StNWl/4bxia89XdB3tKLStNhDZwkfZwJKqM=",
        "AudiobookShelfLinkModel": "3W0e2q0tS0NdXcvyWn5qGyL3Sttoql56O27WzJOyooc=",
        "BookmarkModel": "egR8UekHQnoF77suqvRC67a1vkoTTSTzx+WuI/au0F0=",
        "ChapterModel": "rKqBj9eJlgMK3daNSzSq8FkksgVjGNHmZWbWQfmt6FQ=",
        "ChapterTranscriptionModel": "K8AI3+DzTKtnvtCSt4MbotKWks6FtKblV7vp3reTWMc=",
        "CollectionModel": "jbrLGOvFz3d6YQ/jikx55Yp+EU1SzFATltepfA5/btw=",
        "CreditsScanModel": "iL9MwIR4Zp7pAilOevZnNUJV7vefEWfCcFi+ir45QGI=",
        "CreditsSpanModel": "mhAgU6zUw3qFcKryATxkVvla6AiioB5nRKgt31YEd/Q=",
        "HardcoverClosedReadModel": "YCkXNhQPiGYIH0SmnoDPQn2f5tUg7pNSczN1Fo3+MCA=",
        "HiddenServerEntryModel": "2noVwomWrto3eas7h9UT8xGTOZxhR5MzDt4sAf++rwQ=",
        "ListeningSessionModel": "VfD4JzNW0cYCwa4mcueuXH3Ze83Ud5DquJ5QXWBh11U=",
        "TranscriptWindowModel": "/MPyjALvB7iE3ED8Kxrgnnx89VQJhQmZJsXso10za78="
    ]

    @Test("Entities of released schema versions keep the hash stores were written with")
    func entityHashesArePinned() throws {
        let model = try #require(NSManagedObjectModel.makeManagedObjectModel(for: IsoraSchemaV7.models))
        let hashes = model.entityVersionHashesByName.mapValues { $0.base64EncodedString() }
        #expect(hashes == Self.shippedEntityHashes, "current: \(hashes.sorted { $0.key < $1.key })")
    }

    /// Two versions with the same hashes are one version to SwiftData, which then crashes on
    /// launch ("Duplicate version checksums detected").
    @Test("Every schema version differs from the one before it")
    func versionsAreDistinct() throws {
        let hashes = try IsoraMigrationPlan.schemas.map {
            try #require(NSManagedObjectModel.makeManagedObjectModel(for: $0.models)).entityVersionHashesByName
        }
        #expect(Set(hashes).count == hashes.count)
        #expect(IsoraMigrationPlan.stages.count == hashes.count - 1)
    }

    @Test("A library written by the last frozen version opens with everything in it")
    func v7StoreMigrates() throws {
        let url = URL.temporaryDirectory.appending(path: "\(UUID().uuidString).store")
        defer {
            for suffix in ["", "-shm", "-wal"] {
                try? FileManager.default.removeItem(at: URL(fileURLWithPath: url.path + suffix))
            }
        }
        let id = UUID()
        do {
            let schema = Schema(versionedSchema: IsoraSchemaV7.self)
            let container = try ModelContainer(
                for: schema,
                configurations: [ModelConfiguration(schema: schema, url: url, cloudKitDatabase: .none)]
            )
            let context = container.mainContext
            let book = ModelsV7.AudiobookModel()
            book.id = id
            book.title = "Dune"
            book.currentPosition = 1_234
            book.coverImageData = Data([1, 2, 3])
            book.hardcover = ModelsV7.HardcoverLink(id: 7, title: "Dune", author: "Frank Herbert", status: .reading, seriesPosition: 1.5)
            context.insert(book)
            let chapter = ModelsV7.ChapterModel()
            chapter.title = "One"
            chapter.audiobook = book
            context.insert(chapter)
            let bookmark = ModelsV7.BookmarkModel()
            bookmark.timestamp = 60
            bookmark.audiobook = book
            context.insert(bookmark)
            let session = ModelsV7.ListeningSessionModel()
            session.bookID = id
            session.seconds = 600
            context.insert(session)
            let span = ModelsV7.CreditsSpanModel()
            span.audiobookID = id
            span.end = 30
            context.insert(span)
            try context.save()
        }

        let schema = Schema(versionedSchema: IsoraCurrentSchema.self)
        let container = try ModelContainer(
            for: schema,
            migrationPlan: IsoraMigrationPlan.self,
            configurations: [ModelConfiguration(schema: schema, url: url, cloudKitDatabase: .none)]
        )
        let context = container.mainContext
        let book = try #require(try context.fetch(FetchDescriptor<AudiobookModel>()).first)
        #expect(book.id == id)
        #expect(book.title == "Dune")
        #expect(book.currentPosition == 1_234)
        #expect(book.coverImageData == Data([1, 2, 3]))
        #expect(book.hardcover?.id == 7)
        #expect(book.hardcover?.status == .reading)
        #expect(book.hardcover?.seriesPosition == 1.5)
        #expect(book.chapters.map(\.title) == ["One"])
        #expect(book.bookmarks.map(\.timestamp) == [60])
        let session = try #require(try context.fetch(FetchDescriptor<ListeningSessionModel>()).first)
        #expect(session.seconds == 600)
        #expect(session.startPosition == nil)
        #expect(try context.fetch(FetchDescriptor<CreditsSpanModel>()).map(\.end) == [30])

        session.startPosition = 10
        try context.save()
    }

    /// Version 8 is made of the app's own classes, so this says that adding version 9's to them is all it takes, not that
    /// they are still those the store was written with: see `IsoraSchemaV8`.
    @Test("A library written by version 8 opens with everything in it, and takes what version 9 adds")
    func v8StoreMigrates() throws {
        let url = URL.temporaryDirectory.appending(path: "\(UUID().uuidString).store")
        defer {
            for suffix in ["", "-shm", "-wal"] {
                try? FileManager.default.removeItem(at: URL(fileURLWithPath: url.path + suffix))
            }
        }
        let id = UUID()
        do {
            let schema = Schema(versionedSchema: IsoraSchemaV8.self)
            let container = try ModelContainer(
                for: schema,
                configurations: [ModelConfiguration(schema: schema, url: url, cloudKitDatabase: .none)]
            )
            let context = container.mainContext
            let book = AudiobookModel(id: id, title: "Dune", author: "Frank Herbert", duration: 72_000)
            context.insert(book)
            book.currentPosition = 1_234
            book.chapters = [ChapterModel(title: "One", chapterNumber: 1, startTime: 0, endTime: 600)]
            context.insert(CollectionModel(name: "Sci-fi"))
            context.insert(AudiobookShelfLinkModel(audiobookID: id, itemID: "li_a"))
            try context.save()
        }

        let schema = Schema(versionedSchema: IsoraCurrentSchema.self)
        let container = try ModelContainer(
            for: schema,
            migrationPlan: IsoraMigrationPlan.self,
            configurations: [ModelConfiguration(schema: schema, url: url, cloudKitDatabase: .none)]
        )
        let context = container.mainContext
        let book = try #require(try context.fetch(FetchDescriptor<AudiobookModel>()).first)
        #expect(book.id == id)
        #expect(book.currentPosition == 1_234)
        #expect(book.chapters.map(\.title) == ["One"])
        #expect(try context.fetch(FetchDescriptor<CollectionModel>()).map(\.name) == ["Sci-fi"])
        #expect(try context.fetch(FetchDescriptor<AudiobookShelfLinkModel>()).map(\.itemID) == ["li_a"])

        context.insert(WantedBookModel(title: "Emma", source: .librarian))
        context.insert(ChapterNoteModel(
            audiobookID: id, start: 0, end: 600, text: "Paul leaves.", language: "en", writer: .device, writerVersion: 1
        ))
        context.insert(NameFixModel(audiobookID: id, heard: "Pol", written: "Paul"))
        try context.save()
    }

    @Test("A store written with schema V3 opens with the current plan")
    func v3StoreMigrates() throws {
        let url = URL.temporaryDirectory.appending(path: "\(UUID().uuidString).store")
        defer {
            for suffix in ["", "-shm", "-wal"] {
                try? FileManager.default.removeItem(at: URL(fileURLWithPath: url.path + suffix))
            }
        }
        let id = UUID()
        do {
            let schema = Schema(versionedSchema: IsoraSchemaV3.self)
            let container = try ModelContainer(
                for: schema,
                configurations: [ModelConfiguration(schema: schema, url: url, cloudKitDatabase: .none)]
            )
            let book = ModelsV7.AudiobookModel()
            book.id = id
            book.title = "Dune"
            container.mainContext.insert(book)
            try container.mainContext.save()
        }

        let schema = Schema(versionedSchema: IsoraCurrentSchema.self)
        let container = try ModelContainer(
            for: schema,
            migrationPlan: IsoraMigrationPlan.self,
            configurations: [ModelConfiguration(schema: schema, url: url, cloudKitDatabase: .none)]
        )
        let books = try container.mainContext.fetch(FetchDescriptor<AudiobookModel>())
        #expect(books.map(\.id) == [id])
        container.mainContext.insert(AudiobookShelfLinkModel(audiobookID: id, itemID: "li_a"))
        try container.mainContext.save()
    }

    @Test("A store migrated to an unversioned partial schema is repaired and opens with the plan")
    func unversionedStoreIsRepaired() throws {
        let url = URL.temporaryDirectory.appending(path: "\(UUID().uuidString).store")
        defer {
            for suffix in ["", "-shm", "-wal"] {
                try? FileManager.default.removeItem(at: URL(fileURLWithPath: url.path + suffix))
            }
        }
        let schema = Schema(versionedSchema: IsoraCurrentSchema.self)
        let id = UUID()
        do {
            let container = try ModelContainer(
                for: schema,
                migrationPlan: IsoraMigrationPlan.self,
                configurations: [ModelConfiguration(schema: schema, url: url, cloudKitDatabase: .none)]
            )
            container.mainContext.insert(AudiobookModel(id: id, title: "Dune"))
            try container.mainContext.save()
        }
        // What the old backup validation did to every backup.
        do {
            let partial = Schema([
                AudiobookModel.self,
                BookmarkModel.self,
                ChapterModel.self,
                ChapterTranscriptionModel.self,
                TranscriptWindowModel.self
            ])
            _ = try ModelContainer(
                for: partial,
                configurations: [ModelConfiguration(schema: partial, url: url, cloudKitDatabase: .none)]
            )
        }
        let configuration = ModelConfiguration(schema: schema, url: url, cloudKitDatabase: .none)
        #expect(throws: (any Error).self) {
            _ = try ModelContainer(for: schema, migrationPlan: IsoraMigrationPlan.self, configurations: [configuration])
        }

        try SwiftDataController.repairUnversionedStore(at: url)

        let container = try ModelContainer(
            for: schema,
            migrationPlan: IsoraMigrationPlan.self,
            configurations: [configuration]
        )
        #expect(try container.mainContext.fetch(FetchDescriptor<AudiobookModel>()).map(\.id) == [id])
        container.mainContext.insert(CollectionModel(name: "Sci-fi"))
        try container.mainContext.save()
    }
}
