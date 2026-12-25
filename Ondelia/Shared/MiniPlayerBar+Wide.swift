import LibraryModels
import SwiftUI

extension MiniPlayerBar {
    // MARK: - Wide accessory (design 6a / 7a)
    //
    // Regular width: the accessory is the transport for the Now Playing pane, so it carries the
    // chapter and its times, both skips, and the speed and sleep menus.
    @ViewBuilder
    var wideBar: some View {
        // Sorted here, once: the position that finds the current one moves four times a second.
        let chapters = book?.sortedChapters ?? []
        HStack(spacing: 16) {
            CoverArtView(audiobook: book, size: 40, cornerRadius: 9)

            AtPlayhead { time in
                let chapter = chapters.current(at: time)
                VStack(alignment: .leading, spacing: 2) {
                    Text(chapterOrTitle(chapter))
                        .scaledFont(14.5, weight: .semibold)
                        .lineLimit(1)
                    Text(chapterTimes(chapter, at: time))
                        .scaledFont(12.5)
                        .monospacedDigit()
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
            }
            // Docked, the half has no room for the fixed column nor the menus after the skips.
            .frame(width: docked ? nil : 220, alignment: .leading)

            Spacer(minLength: 8)

            transportButton("gobackward.\(ThemeManager.shared.skipBackInterval.rawValue)", label: NSLocalizedString("Skip Backward", comment: "Skip backward accessibility label")) {
                audio.skipBackward()
            }

            Button {
                if audio.playbackState != .loading {
                    withHapticFeedback(.medium) { audio.togglePlayback() }
                }
            } label: {
                PlayPauseIcon(tint: .onAccent)
                    .font(.system(size: 18, weight: .heavy))
                    .foregroundStyle(Color.onAccent)
                    .frame(width: 46, height: 46)
                    .background(.tint, in: Circle())
            }
            .accessibilityLabel(PlayPauseIcon.label(for: audio.playbackState))
            .accessibilityIdentifier(AccessibilityIdentifiers.MiniPlayer.playPauseButton)

            transportButton("goforward.\(ThemeManager.shared.skipForwardInterval.rawValue)", label: NSLocalizedString("Skip Forward", comment: "Skip forward accessibility label")) {
                audio.skipForward()
            }

            if !docked {
                Spacer(minLength: 8)

                SpeedMenu(style: .miniPlayer).equatable()

                SleepTimerMenu(style: .miniPlayer).equatable()
            }
        }
        .buttonStyle(.plain)
        .padding(.horizontal, 14)
    }

    private func transportButton(_ systemImage: String, label: String, action: @escaping () -> Void) -> some View {
        Button {
            withHapticFeedback { action() }
        } label: {
            Image(systemName: systemImage)
                .font(.system(size: 16, weight: .medium))
                .frame(width: 40, height: 40)
                .glassEffect(.regular, in: Circle())
        }
        .accessibilityLabel(label)
    }

    private func chapterOrTitle(_ chapter: ChapterModel?) -> String {
        if let chapter {
            return chapter.displayTitle
        }
        return book?.title ?? NSLocalizedString("Unknown Title", comment: "Default title for audiobooks without title")
    }

    /// "17:22 · -33:38" inside the chapter, or the book's own position and time left.
    private func chapterTimes(_ chapter: ChapterModel?, at now: TimeInterval) -> String {
        let start = chapter?.startTime ?? 0
        let end = chapter?.endTime ?? audio.getDuration()
        let left = String(format: NSLocalizedString("-%@", comment: "Player: time remaining, negative clock format"), max(end - now, 0).clockFormatted)
        return "\((now - start).clockFormatted) · \(left)"
    }
}
