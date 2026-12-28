import AudiobookShelfClient
import Foundation
import LibraryModels
import Testing
@testable import Isora

/// What a series' page lists beside the Library's own: the server's books, the missing ones and the side stories.
extension CollectionGroupTests {
    @Test("The catalogue fills in missing volumes only when asked")
    func catalogueMarksMissingVolumes() throws {
        let seriesID = 9_001
        defer { SeriesCatalog.store([], for: seriesID) }
        SeriesCatalog.store(
            [SeriesVolume(bookID: 11, title: "One", position: 1), SeriesVolume(bookID: 22, title: "Two", position: 2)],
            for: seriesID
        )
        let owned = book("One", series: "Saga", position: 1, bookID: 11, seriesID: seriesID)
        let group = CollectionGroup(
            collection: CollectionModel(name: "Saga", hardcoverSeriesID: seriesID, bookIDs: [owned.id]),
            books: [owned]
        )

        let shown = group.volumes(showMissing: true)
        #expect(shown.count == 2)
        #expect(group.catalogueCount == 2)
        guard case .owned(let first, _) = shown[0], case .missing(let second) = shown[1] else {
            Issue.record("Expected the owned volume first and the missing one after it")
            return
        }
        #expect(first.title == "One")
        #expect(second.title == "Two")
        #expect(group.volumes(showMissing: false).count == 1)
    }

    @Test("A volume the server has is not missing, whatever its server adds to its name; a side story stays apart")
    func serverHoldsVolumes() throws {
        let seriesID = 9_002
        defer { SeriesCatalog.store([], for: seriesID) }
        SeriesCatalog.store(
            [
                SeriesVolume(bookID: 11, title: "The Final Empire", position: 1),
                SeriesVolume(bookID: 22, title: "The Well of Ascension", position: 2),
                SeriesVolume(bookID: 33, title: "The Hero of Ages", position: 3),
                SeriesVolume(bookID: 44, title: "The Eleventh Metal", position: 0.5)
            ],
            for: seriesID
        )
        let owned = book("The Final Empire", series: "Mistborn", position: 1, bookID: 11, seriesID: seriesID)
        owned.author = "Brandon Sanderson"
        let group = CollectionGroup(
            collection: CollectionModel(name: "Mistborn", hardcoverSeriesID: seriesID, bookIDs: [owned.id]), books: [owned]
        )
        let items = try JSONDecoder().decode([AudiobookShelfAPI.Item].self, from: Data("""
            [{"id": "well", "media": {"duration": 60, "metadata": {"title": "The Well of Ascension (1 of 3)", "authorName": "Brandon Sanderson, GraphicAudio"}}},
             {"id": "other", "media": {"duration": 60, "metadata": {"title": "The Hero of Ages", "authorName": "Somebody Else"}}},
             {"id": "metal", "media": {"duration": 60, "metadata": {"title": "The Eleventh Metal", "authorName": "Brandon Sanderson"}}}]
            """.utf8))
        let server = AudiobookShelfCatalog.Sorted(items)

        let all = group.volumes(showMissing: true, server: server)
        #expect(all.map(\.id) == ["server-metal", owned.id.uuidString, "server-well", "hardcover-33"])
        #expect(all.map(\.isMain) == [false, true, true, true])
        // Off, only what cannot be listened to goes.
        #expect(group.volumes(showMissing: false, server: server).map(\.id) == ["server-metal", owned.id.uuidString, "server-well"])
    }

    /// A series of two volumes the server has: "Tides" and "Ebb", by the author the books here have.
    private func tides(_ seriesID: Int, _ volumes: [SeriesVolume]) throws -> AudiobookShelfCatalog.Sorted {
        SeriesCatalog.store(volumes, for: seriesID)
        return AudiobookShelfCatalog.Sorted(try JSONDecoder().decode([AudiobookShelfAPI.Item].self, from: Data("""
            [{"id": "tides", "media": {"duration": 60, "metadata": {"title": "Tides", "authorName": "Ann Lee"}}},
             {"id": "ebb", "media": {"duration": 60, "metadata": {"title": "Ebb", "authorName": "Ann Lee"}}}]
            """.utf8)))
    }

    private func group(_ seriesID: Int, _ books: [AudiobookModel]) -> CollectionGroup {
        for book in books { book.author = "Ann Lee" }
        return CollectionGroup(
            collection: CollectionModel(name: "Sea", hardcoverSeriesID: seriesID, bookIDs: books.map(\.id)), books: books
        )
    }

    @Test("A book of the collection that the server has too is there once, at the place its name gives it")
    func linkedVolumesAreOwned() throws {
        let seriesID = 9_003
        defer { SeriesCatalog.store([], for: seriesID) }
        let server = try tides(seriesID, [
            SeriesVolume(bookID: 11, title: "Tides", position: 1), SeriesVolume(bookID: 22, title: "Ebb", position: 2)
        ])
        // Known to Hardcover as another edition, without its place in the series.
        let tides = book("Tides", series: "Sea", bookID: 99, seriesID: seriesID)
        let ebb = book("Ebb", series: "Sea", position: 2, bookID: 22, seriesID: seriesID)
        let volumes = group(seriesID, [ebb, tides]).volumes(
            showMissing: true, server: server, linked: ["tides": tides, "ebb": ebb]
        )
        #expect(volumes.map(\.id) == [tides.id.uuidString, ebb.id.uuidString])
        #expect(volumes.allSatisfy { $0.isMain })
    }

    @Test("Two volumes of the same name: the server's book is one of them, and the other is missing")
    func serverBookIsListedOnce() throws {
        let seriesID = 9_004
        defer { SeriesCatalog.store([], for: seriesID) }
        let server = try tides(seriesID, [
            SeriesVolume(bookID: 11, title: "Tides", position: 1), SeriesVolume(bookID: 12, title: "Tides", position: 1.5),
            SeriesVolume(bookID: 22, title: "Ebb", position: 2)
        ])
        let ebb = book("Ebb", series: "Sea", position: 2, bookID: 22, seriesID: seriesID)
        let volumes = group(seriesID, [ebb]).volumes(showMissing: true, server: server, linked: [:])
        #expect(volumes.map(\.id) == ["server-tides", "hardcover-12", ebb.id.uuidString])
    }

    @Test("The server's volumes are listed beside books that Hardcover has in no place of the series")
    func strayBooksHideNothing() throws {
        let seriesID = 9_005
        defer { SeriesCatalog.store([], for: seriesID) }
        let server = try tides(seriesID, [
            SeriesVolume(bookID: 11, title: "Tides", position: 1), SeriesVolume(bookID: 22, title: "Ebb", position: 2)
        ])
        let ebb = book("Ebb", series: "Sea", position: 2, bookID: 22, seriesID: seriesID)
        let again = book("Ebb, abridged", series: "Sea", bookID: 22, seriesID: seriesID)
        let atlas = book("Atlas", series: "Sea", bookID: 77, seriesID: seriesID)
        let volumes = group(seriesID, [ebb, again, atlas]).volumes(showMissing: false, server: server, linked: [:])
        #expect(Set(volumes.map(\.id)) == ["server-tides", ebb.id.uuidString, again.id.uuidString, atlas.id.uuidString])
        #expect(volumes.count == 4)
    }

    @Test("A server series is added to the Collections without one of its audiobooks, once, and after a refusal")
    func addsServerSeries() throws {
        let manager = manager(with: [])
        let series = AudiobookShelfAPI.Series(id: "ser_tides", name: "Tides")
        #expect(!manager.hasCollection(for: series))
        manager.addCollection(for: series)
        manager.addCollection(for: series)
        #expect(manager.collections.map(\.name) == ["Tides"])
        #expect(manager.hasCollection(for: series))
        #expect(manager.audiobooks.isEmpty)
        // Nothing of it in the Library is no reason to take it away.
        manager.fetchAudiobooks()
        #expect(manager.hasCollection(for: series))
    }

    @Test("Side stories are what Hardcover does not count: before the first, between two, or without a number")
    func sideStories() {
        let volumes = [1, 2, 0, 0.5, 2.5, nil].enumerated().map { index, position in
            SeriesVolume(bookID: index + 1, title: "Volume \(index)", position: position)
        }
        #expect(volumes.map { CollectionGroup.Volume.missing($0).isMain } == [true, true, false, false, false, false])
    }
}
