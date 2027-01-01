import Foundation
import LibraryModels
import Testing
@testable import Isora

/// What VoiceOver is told when playback does something by itself.
@MainActor
@Suite("Playback announcements", .serialized, .tags(.manager))
struct PlaybackAnnouncementTests {
    @MainActor private final class Heard { var texts: [String] = [] }

    /// What is announced while `body` runs, on a manager with nothing loaded.
    private func announcements(_ body: (GlobalAudioManager) -> Void) -> [String] {
        let manager = GlobalAudioManager.shared
        manager.unload()
        let (announce, state) = (manager.announce, manager.playbackState)
        defer { (manager.announce, manager.playbackState) = (announce, state) }
        let heard = Heard()
        manager.announce = { heard.texts.append($0) }
        body(manager)
        return heard.texts
    }

    @Test("A playback that fails says so, in the words of the player")
    func failure() {
        var notice: String?
        let heard = announcements {
            $0.handlePlaybackFailed()
            notice = $0.playbackNotice
        }
        #expect(notice != nil)
        #expect(heard == [notice].compactMap { $0 })
    }

    @Test("Nothing is said while nothing has failed")
    func noFailure() {
        let heard = announcements { $0.announceFailure() }
        #expect(heard.isEmpty)
    }

    @Test("Skipped credits are told apart")
    func skippedCredits() {
        func title(_ kind: CreditsSpan.Kind) -> String {
            SkippedCredits(origin: 0, spans: [CreditsSpan(id: UUID(), start: 0, end: 30, kind: kind)]).title
        }
        #expect(title(.opening) != title(.closing))
    }
}
