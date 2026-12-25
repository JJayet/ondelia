import SwiftUI
import UIKit

extension PlayerView {
    // MARK: - Playback Controls
    //
    // The design's minimal transport: two glass seek circles around one accent-coloured play target.
    // Chapter skips stay as bare glyphs at the edges — the mock drops them, but nothing else
    // on this screen moves a chapter at a time.
    @ViewBuilder
    func playbackControls(chapterSkips: Bool = true) -> some View {
        HStack(spacing: 0) {
            if chapterSkips {
            Button {
                withHapticFeedback { audioManager.skipToPreviousChapter() }
            } label: {
                Image(systemName: "backward.end.fill")
                    .font(.system(size: 15))
                    .foregroundStyle(.secondary)
                    .frame(width: 40, height: 44)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .disabled(chapters.isEmpty)
            .accessibilityLabel(NSLocalizedString("Previous Chapter", comment: "Previous chapter accessibility label"))
            .accessibilityIdentifier(AccessibilityIdentifiers.Player.previousChapterButton)

            Spacer(minLength: 8)
            }

            Button {
                withHapticFeedback { audioManager.skipBackward(themeManager.skipBackInterval.seconds) }
            } label: {
                seekLabel("gobackward.\(themeManager.skipBackInterval.rawValue)")
            }
            .buttonStyle(.plain)
            .accessibilityLabel(NSLocalizedString("Skip Backward", comment: "Skip backward accessibility label"))
            .accessibilityIdentifier(AccessibilityIdentifiers.Player.skipBackwardButton)

            Spacer(minLength: 8)

            playPauseButton

            Spacer(minLength: 8)

            Button {
                withHapticFeedback { audioManager.skipForward(themeManager.skipForwardInterval.seconds) }
            } label: {
                seekLabel("goforward.\(themeManager.skipForwardInterval.rawValue)")
            }
            .buttonStyle(.plain)
            .accessibilityLabel(NSLocalizedString("Skip Forward", comment: "Skip forward accessibility label"))
            .accessibilityIdentifier(AccessibilityIdentifiers.Player.skipForwardButton)

            if chapterSkips {
            Spacer(minLength: 8)

            Button {
                withHapticFeedback { audioManager.skipToNextChapter() }
            } label: {
                Image(systemName: "forward.end.fill")
                    .font(.system(size: 15))
                    .foregroundStyle(.secondary)
                    .frame(width: 40, height: 44)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .disabled(chapters.isEmpty)
            .accessibilityLabel(NSLocalizedString("Next Chapter", comment: "Next chapter accessibility label"))
            .accessibilityIdentifier(AccessibilityIdentifiers.Player.nextChapterButton)
            }
        }
    }

    @ViewBuilder
    private func seekLabel(_ systemImage: String) -> some View {
        Image(systemName: systemImage)
            .font(.system(size: 17, weight: .medium))
            .frame(width: 48, height: 48)
            .glassEffect(.regular, in: Circle())
    }

    @ViewBuilder
    var playPauseButton: some View {
        Button {
            withHapticFeedback(.medium) {
                if audioManager.playbackState != .loading {
                    audioManager.togglePlayback()
                }
            }
        } label: {
            ZStack {
                Circle()
                    .fill(themeManager.accentColor.color)
                    .shadow(color: themeManager.accentColor.color.opacity(0.6), radius: 28)
                    .shadow(color: .black.opacity(0.45), radius: 18, y: 8)

                PlayPauseIcon(tint: .white)
                    .font(.system(size: 26, weight: .heavy))
                    .foregroundStyle(.white)
                    // A triangle looks off centre when it is centred.
                    .offset(x: audioManager.playbackState == .paused ? 2 : 0)
            }
            .frame(width: 76, height: 76)
        }
        .buttonStyle(.plain)
        .disabled(audioManager.playbackState == .loading)
        .accessibilityLabel(PlayPauseIcon.label(for: audioManager.playbackState))
        .accessibilityIdentifier(AccessibilityIdentifiers.Player.playPauseButton)
    }

    // MARK: - Chips
    //
    // Speed, sleep timer, bookmarks and the transcript, as the wide glass pills under the panel.
    @ViewBuilder
    var chipRow: some View {
        HStack(spacing: 9) {
            SpeedMenu(style: .chip).equatable()
                .accessibilityIdentifier(AccessibilityIdentifiers.Player.speedControl)

            SleepTimerMenu(style: .chip).equatable()

            Button {
                withHapticFeedback { showingBookmarks = true }
            } label: {
                PlayerChip(systemImage: "bookmark")
            }
            .buttonStyle(.plain)
            .accessibilityLabel(NSLocalizedString("Bookmarks", comment: "Bookmarks button title"))
            .accessibilityIdentifier(AccessibilityIdentifiers.Player.bookmarksButton)

            Button {
                withHapticFeedback { showingTranscription = true }
            } label: {
                PlayerChip(systemImage: "text.alignleft")
            }
            .buttonStyle(.plain)
            .accessibilityLabel(NSLocalizedString("Transcript", comment: "Transcription button title"))
        }
    }

    // MARK: - Helper Methods
    func loadAudiobook() {
        audioManager.loadAudiobook(audiobook)
    }
}
