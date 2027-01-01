import Accessibility
import LibraryModels
import SwiftUI
import WatchKit

/// The three chips under the transport: speed, sleep timer, bookmark.
struct WatchPlayerChipsView: View {
    let book: AudiobookModel
    @Binding var showSpeed: Bool
    @Binding var showSleep: Bool

    private var audio: WatchAudioManager { .shared }

    var body: some View {
        HStack(spacing: 6) {
            chip { showSpeed = true } label: { Text(speedLabel) }
                .accessibilityLabel(String(localized: "Playback Speed"))
                .accessibilityValue(speedLabel)
            chip(highlighted: audio.sleepTimer.isActive) { showSleep = true } label: { Text(sleepLabel) }
                .accessibilityLabel(String(localized: "Sleep Timer"))
                .accessibilityValue(audio.sleepTimeRemaining?.spelledOut ?? audio.sleepTimer.label)
            chip(action: addBookmark) { Image(systemName: "bookmark") }
                .accessibilityLabel(String(localized: "Add Bookmark"))
                // The player may still hold another book, or nothing yet.
                .disabled(audio.currentBook?.id != book.id || !audio.isReady)
        }
    }

    private var speedLabel: String {
        let rate = audio.currentBook?.id == book.id ? audio.player.playbackRate : book.speed
        return PlaybackSpeed.displayName(rate)
    }

    private var sleepLabel: String {
        guard let remaining = audio.sleepTimeRemaining else { return String(localized: "Timer") }
        return "\(Int((remaining / 60).rounded(.up))) min"
    }

    /// Small as drawn, and 44 pt high under the finger.
    private func chip(
        highlighted: Bool = false, action: @escaping () -> Void, @ViewBuilder label: () -> some View
    ) -> some View {
        Button(action: action) {
            label()
                .font(.caption2.weight(.semibold))
                .lineLimit(1)
                .padding(.horizontal, 8)
                .padding(.vertical, 5)
                .background(highlighted ? AnyShapeStyle(.tint) : AnyShapeStyle(.quaternary), in: Capsule())
                .frame(minWidth: 38, minHeight: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private func addBookmark() {
        WKInterfaceDevice.current().play(.click)
        audio.addBookmark()
        AccessibilityNotification.Announcement(String(localized: "Bookmark added")).post()
    }
}
