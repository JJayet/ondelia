import CoreGraphics
import LibraryModels
import Observation
import Testing
@testable import Isora

/// The playback position moves four times a second. What shows it runs again each time; the
/// screens around it must not, or an open menu flickers and everything is laid out for nothing.
@MainActor
@Suite("Player redraws", .serialized)
struct PlayerRedrawTests {
    private let manager = GlobalAudioManager.shared

    private final class Flag: @unchecked Sendable { var isSet = false }

    /// Whether a view that does what `read` does runs again when the position moves.
    private func followsPosition(_ read: () -> Void) -> Bool {
        let flag = Flag()
        withObservationTracking {
            read()
        } onChange: {
            flag.isSet = true
        }
        manager.player?.seek(to: manager.getCurrentTime() == 1 ? 0.5 : 1)
        return flag.isSet
    }

    @Test("Only what shows the playback position follows it")
    func layoutsLeavePositionAlone() async throws {
        let book = try await loadFixtureBook(into: manager)
        defer { manager.unload() }
        book.chapters = (0..<2).map {
            ChapterModel(
                title: "\($0)", chapterNumber: Int16($0 + 1),
                startTime: Double($0) * 1800, endTime: Double($0 + 1) * 1800
            )
        }

        // That this can tell at all.
        let position = followsPosition { _ = manager.getCurrentTime() }
        #expect(position)
        let slot = followsPosition { _ = PlayerSlot(audiobook: book).body }
        #expect(slot)

        let player = PlayerView(openedBook: book)
        let compact = followsPosition { _ = player.compactLayout }
        #expect(!compact)
        let wide = followsPosition { _ = player.wideLayout(in: CGSize(width: 1000, height: 700)) }
        #expect(!wide)
        let fold = followsPosition { _ = player.foldControls }
        #expect(!fold)
        let miniPlayer = followsPosition { _ = MiniPlayerBar().wideBar }
        #expect(!miniPlayer)
    }
}
