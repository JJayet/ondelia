import LibraryModels
import SwiftUI

// MARK: - The page (design 18)
//
// What the audiobook is, the one button that plays it, then rows for the rest. Playing never
// leaves the page: the button turns into Pause, and a tap on the cover opens the player.
extension BookDetailView {
    var page: some View {
        ScrollView {
            VStack(spacing: 0) {
                pageHeader
                pagePlayback.padding(.top, 20)
                VStack(spacing: 0) {
                    listenAfterRow
                    if audiobook.currentPosition > 0 {
                        downloadRow
                        chaptersRow
                        if !audiobook.bookmarks.isEmpty { bookmarksRow }
                        hardcoverRow
                        BookSummaryView(text: audiobook.hardcover?.summary ?? "", isClamped: true)
                        details
                    } else {
                        BookSummaryView(text: audiobook.hardcover?.summary ?? "", isClamped: false)
                        downloadRow
                        chaptersRow
                        hardcoverRow
                        details
                    }
                }
                .padding(.top, 18)
                WatchSendRowView(audiobook: audiobook).padding(.top, 18)
            }
            .padding(.horizontal, 24)
            .padding(.top, 4)
            .padding(.bottom, 30)
            .frame(maxWidth: 640)
            .frame(maxWidth: .infinity)
        }
        // The title is under the cover: the bar takes over once that has gone by.
        .onScrollGeometryChange(for: Bool.self) { geometry in
            geometry.contentOffset.y + geometry.contentInsets.top > 290
        } action: { _, isPast in
            withAnimation(.easeInOut(duration: 0.2)) { showsBarTitle = isPast }
        }
    }

    var isLoaded: Bool { audioManager.currentAudiobook?.id == audiobook.id }

    // MARK: Header

    private var pageHeader: some View {
        VStack(spacing: 0) {
            Button {
                withHapticFeedback { playerRouter?.present(audiobook) }
            } label: {
                CoverArtView(audiobook: audiobook, size: 236, cornerRadius: 18)
            }
            .buttonStyle(.plain)
            // Presenting an audiobook loads it, which would stop the one playing.
            .allowsHitTesting(isLoaded)
            .accessibilityLabel(NSLocalizedString("Open Player", comment: "Book page: the cover, while its audiobook is loaded"))
            .accessibilityHidden(!isLoaded)
            .accessibilityIdentifier(AccessibilityIdentifiers.Library.openPlayerButton)

            Text(audiobook.title ?? AudiobookModel.unknownTitle)
                .scaledFont(22, weight: .bold)
                .multilineTextAlignment(.center)
                .padding(.top, 20)
            BookCreditsLine(audiobook: audiobook).padding(.top, 5)
            lastListened
        }
    }

    /// "Last listened 12 days ago", on coming back to it: after a day away it says more than the
    /// position does.
    @ViewBuilder
    private var lastListened: some View {
        let last = audiobook.lastPlayed
        if !isLoaded, audiobook.currentPosition > 0, !audiobook.isFinished,
           last > .distantPast, last.timeIntervalSinceNow < -24 * 3600 {
            Text(String(
                format: NSLocalizedString("Last listened %@", comment: "Book page: how long ago, as in \"12 days ago\""),
                last.formatted(.relative(presentation: .numeric))
            ))
            .scaledFont(14)
            .foregroundStyle(.secondary)
        }
    }

    // MARK: Playback

    @ViewBuilder
    private var pagePlayback: some View {
        let hasFile = AudiobookManager.shared.hasFile(audiobook)
        if hasFile || AudiobookShelfService.shared.canStream(audiobook) {
            VStack(spacing: 0) {
                pagePlayButton
                progressLine
            }
        } else {
            VStack(spacing: 8) {
                Label(NSLocalizedString("Not on this device", comment: "Missing audio badge"), systemImage: "icloud.and.arrow.down")
                    .scaledFont(15.5, weight: .semibold)
                    .frame(maxWidth: .infinity, minHeight: 54)
                    .background(.primary.opacity(0.1), in: Capsule())
                Text(NSLocalizedString(
                    "Import the same audio file on this device to play it here.",
                    comment: "Missing audio explanation"
                ))
                .scaledFont(12.5)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                progressLine
            }
        }
    }

    private var pagePlayButton: some View {
        Button(action: togglePlayback) {
            HStack(spacing: 9) {
                if isLoaded {
                    PlayPauseIcon(tint: .onAccent).font(.system(size: 16, weight: .bold))
                } else {
                    Image(systemName: "play.fill").font(.system(size: 16, weight: .bold))
                }
                Text(playTitle)
                    .scaledFont(16.5, weight: .bold)
                    .lineLimit(1)
            }
            .foregroundStyle(Color.onAccent)
            .padding(.horizontal, 20)
            .frame(maxWidth: .infinity, minHeight: 54)
            .background(.tint, in: Capsule())
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier(AccessibilityIdentifiers.Library.resumeButton)
    }

    private var playTitle: String {
        if isLoaded, audioManager.playbackState == .playing {
            return NSLocalizedString("Pause", comment: "Pause playback")
        }
        // Played again, it starts from its beginning.
        if audiobook.isFinished {
            return NSLocalizedString("Listen Again", comment: "Book page: play a finished audiobook from its start")
        }
        guard audiobook.currentPosition > 0 else {
            return NSLocalizedString("Start", comment: "Book page: play an audiobook never listened to")
        }
        let resume = NSLocalizedString("Resume", comment: "Wide shelf: eyebrow over the book to pick up")
        return currentChapter.map { "\(resume) · \($0.displayTitle)" } ?? resume
    }

    private func togglePlayback() {
        withHapticFeedback(.medium) {}
        // "Listen Again". Playing its last seconds, a finished one is paused like any other.
        let startsOver = audiobook.isFinished && !(isLoaded && audioManager.playbackState == .playing)
        if isLoaded {
            guard audioManager.playbackState != .loading else { return }
            if startsOver { audioManager.playFromStart(audiobook) } else { audioManager.togglePlayback() }
            return
        }
        interrupted = audioManager.playbackState == .playing ? audioManager.currentAudiobook : nil
        if startsOver {
            audioManager.playFromStart(audiobook)
        } else {
            audioManager.loadAudiobook(audiobook)
            audioManager.startPlaybackAfterOpeningBook()
        }
    }

    @ViewBuilder
    private var progressLine: some View {
        if audiobook.currentPosition > 0 {
            VStack(spacing: 8) {
                ProgressLine(value: audiobook.latestProgress, height: 5)
                HStack {
                    Text(String(
                        format: NSLocalizedString("%d%% listened", comment: "Percent of the book heard"),
                        Int(audiobook.latestProgress * 100)
                    ))
                    Spacer()
                    Text(audiobook.timeLeft.timeLeftLabel)
                }
                .scaledFont(13)
                .monospacedDigit()
                .foregroundStyle(.secondary)
            }
            .padding(.top, 18)
        } else {
            Text(
                [
                    audiobook.duration.hoursMinutesFormatted,
                    chapters.isEmpty ? nil : String(
                        format: NSLocalizedString("%d chapters", comment: "Chapter count chip"), chapters.count
                    )
                ].compactMap { $0 }.joined(separator: " · ")
            )
            .scaledFont(13.5)
            .foregroundStyle(.secondary)
            .padding(.top, 14)
        }
    }
}
