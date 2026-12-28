import LibraryModels
import Testing

@Suite("Chapters around the current one")
struct ChapterWindowTests {
    private func window(_ count: Int, _ current: Int, _ limit: Int, before: Int) -> Range<Int> {
        let chapters = (0..<count).map { ChapterModel(chapterNumber: Int16($0 + 1)) }
        return chapters.window(around: current, limit: limit, before: before)
    }

    @Test("All of them when there is room")
    func fits() {
        #expect(window(10, 3, 12, before: 3) == 0..<10)
        #expect(window(0, 0, 12, before: 3) == 0..<0)
    }

    @Test("Otherwise the ones around it, and as many at either end of the audiobook")
    func around() {
        #expect(window(100, 0, 12, before: 3) == 0..<12)
        #expect(window(100, 50, 12, before: 3) == 47..<59)
        #expect(window(100, 99, 12, before: 3) == 88..<100)
        #expect(window(7, 3, 6, before: 3) == 0..<6)
    }
}
