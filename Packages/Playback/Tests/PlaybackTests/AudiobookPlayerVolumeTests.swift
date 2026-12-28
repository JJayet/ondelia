import Playback
import Testing

@MainActor
@Suite("AudiobookPlayer volume")
struct AudiobookPlayerVolumeTests {
    private let player = AudiobookPlayer()

    @Test("The sleep timer fades what the listener set, and gives it back")
    func fade() {
        player.volume = 0.5
        #expect(player.player.volume == 0.5)

        player.fade(to: 0.5)
        #expect(player.player.volume == 0.25)
        #expect(player.volume == 0.5)

        player.fade(to: 1)
        #expect(player.player.volume == 0.5)
    }

    @Test("Never louder than full, nor under silence")
    func bounds() {
        player.volume = 2
        #expect(player.player.volume == 1)
        player.fade(to: -1)
        #expect(player.player.volume == 0)
    }
}
