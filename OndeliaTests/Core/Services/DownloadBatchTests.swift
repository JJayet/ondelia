import Foundation
import Testing
@testable import Isora

@Suite("Downloads as one progress")
struct DownloadBatchTests {
    @Test("One download counts its bytes, then its import")
    func single() {
        var batch = DownloadBatch()
        batch.add("a", title: "Dune", expected: 1_000)
        #expect(batch.title == "Dune")
        #expect(batch.completedUnits == 0)
        batch.set(.downloading(received: 500, expected: 1_000), for: "a")
        #expect(batch.completedUnits == 475)
        // More than announced is still not in the Library.
        batch.set(.downloading(received: 2_000, expected: 1_000), for: "a")
        #expect(batch.completedUnits == 950)
        batch.set(.importing, for: "a")
        #expect(batch.completedUnits == 950)
        #expect(!batch.isOver)
        #expect(batch.downloading.isEmpty)
        batch.set(.done, for: "a")
        #expect(batch.completedUnits == batch.totalUnits)
        #expect(batch.isOver)
    }

    @Test("A download of unknown size keeps moving and never claims to be complete")
    func unknownSize() {
        var batch = DownloadBatch()
        batch.add("a", title: "Dune", expected: nil)
        var last: Int64 = 0
        for megabytes in [10, 100, 1_000, 10_000] as [Int64] {
            batch.set(.downloading(received: megabytes * 1_000_000, expected: nil), for: "a")
            #expect(batch.completedUnits > last)
            #expect(batch.completedUnits < 950)
            last = batch.completedUnits
        }
    }

    @Test("Several are over when the last one is, and a cancelled one is not waited for")
    func several() {
        var batch = DownloadBatch()
        for id in ["a", "b", "c"] { batch.add(id, title: id, expected: 100) }
        #expect(batch.totalUnits == 3_000)
        batch.set(.done, for: "a")
        batch.set(.failed, for: "b")
        #expect(!batch.isOver)
        #expect(batch.downloading == ["c"])
        batch.remove("c")
        #expect(batch.isOver)
        #expect(batch.hasFailure)
        #expect(batch.totalUnits == 2_000)
    }

    @Test("News of a download that is not in it changes nothing")
    func stranger() {
        var batch = DownloadBatch()
        batch.set(.done, for: "a")
        #expect(batch == DownloadBatch())
        #expect(batch.totalUnits > 0)
    }
}
