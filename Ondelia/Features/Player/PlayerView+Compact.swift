import LibraryModels
import SwiftUI
import TipKit

// MARK: - The phone's player (design 17h and 17i)
//
// Over the cover, the audiobook and all the time left in it; under it, the chapter and its own.
// The controls sit under the thumb. The slot below the last row is always there, so what comes
// and goes in it (credits to skip, a jump to undo, the next audiobook) moves nothing.
extension PlayerView {
    var compactLayout: some View {
        VStack(spacing: 0) {
            compactHeader
            compactCover.padding(.top, 12)
            chapterRow.padding(.top, 18)

            ChapterScrubber(
                position: currentTime,
                duration: duration,
                chapters: chapters,
                onSeek: { audioManager.seek(to: $0) },
                showsOnlyTimeLeft: true,
                rate: Double(playbackRate)
            )
            .padding(.horizontal, 12)
            .padding(.top, 22)

            compactTransport.padding(.top, 20)
            compactActions.padding(.top, 14)
            compactSlot.padding(.top, 4)
            playerTips
            Spacer(minLength: 8).layoutPriority(-2)
        }
        .frame(maxWidth: 520)
    }

    /// At the speed chosen, as every time left on this screen.
    var bookTimeLeft: TimeInterval {
        max(duration - currentTime, 0) / Double(max(playbackRate, 0.1))
    }

    // MARK: Header

    private var compactHeader: some View {
        HStack(spacing: 8) {
            Button {
                withHapticFeedback { closePlayer() }
            } label: {
                Image(systemName: "chevron.down")
                    .font(.system(size: 19, weight: .semibold))
                    .frame(width: 44, height: 44)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(NSLocalizedString("Close Player", comment: "Close player accessibility label"))
            .accessibilityIdentifier(AccessibilityIdentifiers.Player.closeButton)

            VStack(spacing: 2) {
                Text(audiobook.title ?? AudiobookModel.unknownTitle)
                    .scaledFont(14.5, weight: .semibold)
                    // "Dungeon Crawler Carl … Season 3": the volume is at the end.
                    .truncationMode(.middle)
                Text(audioManager.playbackNotice ?? bookTimeLeft.timeLeftLabel)
                    .scaledFont(13)
                    .monospacedDigit()
                    .foregroundStyle(.secondary)
            }
            .lineLimit(1)
            .frame(maxWidth: .infinity)
            .accessibilityElement(children: .combine)

            // As wide as the close button, so the title stays centred.
            Color.clear.frame(width: 44, height: 44)
        }
        .padding(.top, 4)
    }

    /// As large as the width allows, and the first thing to shrink on a short screen.
    private var compactCover: some View {
        GeometryReader { geometry in
            let side = min(geometry.size.width - 36, geometry.size.height)
            CoverArtView(audiobook: audiobook, size: max(side, 0), cornerRadius: 20)
                .id(audiobook.id)
                .accessibilityIdentifier(AccessibilityIdentifiers.Player.coverArt)
                .background {
                    if let playerRouter { PlayerCoverMarker(morph: playerRouter.morph).accessibilityHidden(true) }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .frame(minHeight: 90)
        .aspectRatio(1, contentMode: .fit)
        .layoutPriority(-1)
    }

    // MARK: Chapter

    /// The chapter between the two arrows that change it. Its name opens the list.
    private var chapterRow: some View {
        HStack(spacing: 8) {
            if !chapters.isEmpty {
                chapterButton(
                    "chevron.left",
                    label: NSLocalizedString("Previous Chapter", comment: "Previous chapter accessibility label"),
                    identifier: AccessibilityIdentifiers.Player.previousChapterButton
                ) { audioManager.skipToPreviousChapter() }
            }

            Button {
                withHapticFeedback { showingChapterList = true }
            } label: {
                VStack(spacing: 4) {
                    HStack(spacing: 7) {
                        Text(currentChapter?.displayTitle ?? audiobook.title ?? AudiobookModel.unknownTitle)
                            .scaledFont(20, weight: .bold)
                            .lineLimit(2)
                            .minimumScaleFactor(0.8)
                            .multilineTextAlignment(.center)
                        if !chapters.isEmpty {
                            Image(systemName: "chevron.right")
                                .font(.system(size: 13, weight: .semibold))
                                .foregroundStyle(.secondary)
                        }
                    }
                    Text(chapterPosition ?? credits)
                        .scaledFont(14)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
                .frame(maxWidth: .infinity, minHeight: 52)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .allowsHitTesting(!chapters.isEmpty)
            .accessibilityHint(chapters.isEmpty ? "" : NSLocalizedString("Chapters", comment: "Chapter list sheet title"))
            .accessibilityIdentifier(AccessibilityIdentifiers.Player.chaptersButton)

            if !chapters.isEmpty {
                chapterButton(
                    "chevron.right",
                    label: NSLocalizedString("Next Chapter", comment: "Next chapter accessibility label"),
                    identifier: AccessibilityIdentifiers.Player.nextChapterButton
                ) { audioManager.skipToNextChapter() }
            }
        }
    }

    /// "Chapter 14 of 42", nil when there are none to count.
    private var chapterPosition: String? {
        guard let index = chapters.currentIndex(at: currentTime) else { return nil }
        return String(
            format: NSLocalizedString("Chapter %d of %d", comment: "Player: which chapter is playing, of how many"),
            index + 1,
            chapters.count
        )
    }

    private func chapterButton(
        _ systemImage: String, label: String, identifier: String, action: @escaping () -> Void
    ) -> some View {
        Button {
            withHapticFeedback { action() }
        } label: {
            Image(systemName: systemImage)
                .font(.system(size: 16, weight: .semibold))
                .foregroundStyle(.tint)
                .frame(width: 44, height: 44)
                .background(.white.opacity(0.13), in: Circle())
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
        .accessibilityIdentifier(identifier)
    }

    // MARK: Transport

    private var compactTransport: some View {
        HStack {
            skipButton(
                "gobackward.\(themeManager.skipBackInterval.rawValue)",
                label: NSLocalizedString("Skip Backward", comment: "Skip backward accessibility label"),
                identifier: AccessibilityIdentifiers.Player.skipBackwardButton
            ) { audioManager.skipBackward(themeManager.skipBackInterval.seconds) }

            Spacer(minLength: 8)

            Button {
                withHapticFeedback(.medium) {
                    if audioManager.playbackState != .loading { audioManager.togglePlayback() }
                }
            } label: {
                PlayPauseIcon(tint: .black)
                    .font(.system(size: 36, weight: .bold))
                    .foregroundStyle(.black.opacity(0.85))
                    // A triangle looks off centre when it is centred.
                    .offset(x: audioManager.playbackState == .paused ? 3 : 0)
                    .frame(width: 94, height: 94)
                    .background(.tint, in: Circle())
                    .contentShape(Circle())
            }
            .buttonStyle(.plain)
            .disabled(audioManager.playbackState == .loading)
            .accessibilityLabel(PlayPauseIcon.label(for: audioManager.playbackState))
            .accessibilityIdentifier(AccessibilityIdentifiers.Player.playPauseButton)

            Spacer(minLength: 8)

            skipButton(
                "goforward.\(themeManager.skipForwardInterval.rawValue)",
                label: NSLocalizedString("Skip Forward", comment: "Skip forward accessibility label"),
                identifier: AccessibilityIdentifiers.Player.skipForwardButton
            ) { audioManager.skipForward(themeManager.skipForwardInterval.seconds) }
        }
        .padding(.horizontal, 34)
    }

    private func skipButton(
        _ systemImage: String, label: String, identifier: String, action: @escaping () -> Void
    ) -> some View {
        Button {
            withHapticFeedback { action() }
        } label: {
            Image(systemName: systemImage)
                .font(.system(size: 34, weight: .regular))
                .frame(width: 64, height: 64)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
        .accessibilityIdentifier(identifier)
    }
}
