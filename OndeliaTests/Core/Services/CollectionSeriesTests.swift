import Foundation
import LibraryModels
import Testing
@testable import Isora

/// A collection that follows another of the series Hardcover lists its books in.
extension CollectionGroupTests {
    private static let (sea, world) = (9_101, 9_102)

    private func seaCollection(_ manager: AudiobookManager, _ seriesID: Int = sea) throws -> CollectionModel {
        try #require(manager.collections.first { $0.hardcoverSeriesID == seriesID })
    }

    @Test("It takes over the collection of that series, with the order, the chaining and the place in Up Next it had")
    func turnsIntoItsTwin() throws {
        UserDefaults.standard.removeObject(forKey: AudiobookManager.autoSeriesCollectionsKey)
        let tides = book("Tides", series: "Sea", position: 1, bookID: 11, seriesID: Self.sea)
        let atlas = book("Atlas", series: "World", position: 1, bookID: 12, seriesID: Self.world)
        let globe = book("Globe", series: "World", position: 2, bookID: 13, seriesID: Self.world)
        let manager = manager(with: [tides, atlas, globe])
        let (collection, twin) = (try seaCollection(manager), try seaCollection(manager, Self.world))
        manager.move(globe, before: atlas, in: twin)
        manager.setAutoContinue(true, for: twin)
        let queue = PlayQueue.shared
        queue.add([globe, atlas], of: twin.id, named: "World", next: false)
        defer { queue.remove([globe, atlas], of: collection.id) }

        manager.turn(collection, into: Self.world, named: "World")
        #expect(manager.collections.map(\.id) == [collection.id])
        #expect(collection.hardcoverSeriesID == Self.world)
        #expect(collection.sort == .manual)
        #expect(collection.bookIDs == [globe.id, atlas.id, tides.id])
        #expect(collection.autoContinue)
        #expect(queue.holds(collection.id))
        #expect(!queue.holds(twin.id))
    }

    @Test("What the listener chose for the collection itself stays")
    func keepsItsOwnOrder() throws {
        UserDefaults.standard.removeObject(forKey: AudiobookManager.autoSeriesCollectionsKey)
        let tides = book("Tides", series: "Sea", position: 1, bookID: 11, seriesID: Self.sea)
        let atlas = book("Atlas", series: "World", position: 1, bookID: 12, seriesID: Self.world)
        let manager = manager(with: [tides, atlas])
        let (collection, twin) = (try seaCollection(manager), try seaCollection(manager, Self.world))
        manager.setSort(.title, for: collection)
        manager.setSort(.author, for: twin)
        manager.turn(collection, into: Self.world, named: "World")
        #expect(collection.sort == .title)
        #expect(!collection.autoContinue)
    }

    @Test("Another series is followed once Hardcover said where the books are in it, and not before")
    func follows() async throws {
        UserDefaults.standard.removeObject(forKey: AudiobookManager.autoSeriesCollectionsKey)
        defer { for id in [Self.sea, Self.world] { SeriesCatalog.store([], for: id) } }
        let tides = book("Tides", series: "Sea", position: 1, bookID: 11, seriesID: Self.sea)
        let manager = manager(with: [tides])
        let collection = try seaCollection(manager)
        // One of its own each time: the choice is remembered.
        let world = HardcoverAPI.SeriesRef(id: .random(in: 1_000_000...9_000_000), name: "World", position: nil)
        defer { SeriesCatalog.store([], for: world.id) }

        // Nobody is signed in here: nothing is known of that series.
        #expect(await !HardcoverService.shared.follow(world, in: collection, of: manager))
        #expect(!SeriesCatalog.isChosen(world.id))
        #expect(collection.hardcoverSeriesID == Self.sea)

        SeriesCatalog.store([SeriesVolume(bookID: 11, title: "Tides", position: 4)], for: world.id)
        #expect(await HardcoverService.shared.follow(world, in: collection, of: manager))
        #expect(SeriesCatalog.isChosen(world.id))
        #expect(manager.collections.map(\.id) == [collection.id])
        #expect(collection.hardcoverSeriesID == world.id)
        #expect(tides.hardcover?.seriesPosition == 4)
    }

    @Test("Another series is not followed while Hardcover does not say whether each of the books is in it")
    func waitsForEveryBook() async throws {
        UserDefaults.standard.removeObject(forKey: AudiobookManager.autoSeriesCollectionsKey)
        let tides = book("Tides", series: "Sea", position: 1, bookID: 11, seriesID: Self.sea)
        let ebb = book("Ebb", series: "Sea", position: 2, bookID: 14, seriesID: Self.sea)
        let manager = manager(with: [tides, ebb])
        let collection = try seaCollection(manager)
        let world = HardcoverAPI.SeriesRef(id: .random(in: 1_000_000...9_000_000), name: "World", position: nil)
        SeriesCatalog.store([SeriesVolume(bookID: 11, title: "Tides", position: 4)], for: world.id)
        defer { for id in [Self.sea, world.id] { SeriesCatalog.store([], for: id) } }

        // Nobody is signed in here: there is no answer about the second one.
        #expect(await !HardcoverService.shared.follow(world, in: collection, of: manager))
        #expect(!SeriesCatalog.isChosen(world.id))
        #expect(collection.hardcoverSeriesID == Self.sea)
        #expect(Set(collection.bookIDs) == [tides.id, ebb.id])
        #expect(tides.hardcover?.seriesID == Self.sea)
    }

    @Test("A collection the listener added stays when its last audiobook leaves the Library")
    func addedCollectionStays() throws {
        UserDefaults.standard.removeObject(forKey: AudiobookManager.autoSeriesCollectionsKey)
        let tides = book("Tides", series: "Sea", position: 1, bookID: 11, seriesID: Self.sea)
        let manager = manager(with: [tides])
        let id = try seaCollection(manager).id
        manager.addedServerSeries.insert(id.uuidString)
        defer { manager.addedServerSeries.remove(id.uuidString) }
        manager.deleteAudiobook(tides)
        #expect(manager.collections.map(\.id) == [id])
    }
}
