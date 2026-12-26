import LibraryModels
import SwiftUI

// MARK: - The page (design 18)
//
// What the audiobook is, the one button that plays it, then rows for the rest. Playing never
// leaves the page: the button turns into Pause, and a tap on the cover opens the player.
//
// Either side of iPhone Duo's fold, and in the two columns of iPad and Mac, the audiobook stays on the
// left and the rows go to the right.
extension BookDetailView {
    var layouts: some View {
        FoldSplit {
            scroll(titleHeight: 270) { about(coverSize: 212) }
        } secondary: {
            scroll { if showsRecap { RecapInPage(size: 18) } else { foldRows } }
        } fallback: {
            WideColumns(leading: 320, spacing: 52) { width in
                scroll(margin: 0, titleHeight: 320) { about(coverSize: min(268, width - 40)) }
            } secondary: {
                scroll(margin: 0) { if showsRecap { RecapInPage() } else { wideRows } }
            } narrow: {
                page
            }
        }
    }

    /// `titleHeight`: how far the title is down the page. The bar takes over once that has gone by.
    private func scroll(
        margin: CGFloat = 24, titleHeight: CGFloat? = nil, @ViewBuilder content: () -> some View
    ) -> some View {
        let bleed = margin == 0 ? WideLayout.bleed : 0
        return ScrollView {
            VStack(spacing: 0) { content() }
                .padding(.horizontal, margin + bleed)
                .padding(.top, 4)
                .padding(.bottom, 30)
                .frame(maxWidth: 760 + bleed * 2)
                .frame(maxWidth: .infinity)
        }
        .padding(.horizontal, -bleed)
        .scrollIndicators(margin == 0 ? .hidden : .automatic)
        .onScrollGeometryChange(for: Bool.self) { geometry in
            guard let titleHeight else { return false }
            return geometry.contentOffset.y + geometry.contentInsets.top > titleHeight
        } action: { _, isPast in
            withAnimation(.easeInOut(duration: 0.2)) { showsBarTitle = isPast }
        }
    }

    private var page: some View {
        scroll(titleHeight: isShortScreen ? 130 : 290) {
            Group {
                if isShortScreen { flatHeader } else { header(coverSize: 236) }
                pagePlayback(recapInPage: false).padding(.top, 20)
                VStack(spacing: 0) {
                    listenAfterRow
                    if audiobook.currentPosition > 0 {
                        downloadRow
                        chaptersRow
                        if !audiobook.bookmarks.isEmpty { bookmarksRow }
                        notesRow
                        hardcoverRow
                        BookSummaryView(text: summary, isClamped: true)
                        AboutTheBookSection(audiobook: audiobook)
                        details
                    } else {
                        BookSummaryView(text: summary, isClamped: false)
                        downloadRow
                        chaptersRow
                        hardcoverRow
                        AboutTheBookSection(audiobook: audiobook)
                        details
                    }
                }
                .padding(.top, 18)
                WatchSendRowView(audiobook: audiobook).padding(.top, 18)
            }
            .frame(maxWidth: 592)
        }
    }

    /// The left side: the audiobook and what plays it.
    @ViewBuilder
    private func about(coverSize: CGFloat) -> some View {
        header(coverSize: coverSize)
        pagePlayback(recapInPage: true).padding(.top, 20)
        listenAfterRow.padding(.top, 12)
        WatchSendRowView(audiobook: audiobook).padding(.top, 18)
    }

    @ViewBuilder
    private var foldRows: some View {
        chaptersRow
        bookmarksRow
        notesRow
        downloadRow
        hardcoverRow
        BookSummaryView(text: summary, isClamped: false, size: 15.5)
        AboutTheBookSection(audiobook: audiobook)
        details
    }

    @ViewBuilder
    private var wideRows: some View {
        BookSummaryView(text: summary, isClamped: false, size: 16.5)
        AboutTheBookSection(audiobook: audiobook, isWide: true)
        chapterCard
        bookmarksRow
        notesRow
        downloadRow
        hardcoverRow
        details
    }

    private var summary: String { audiobook.hardcover?.summary ?? "" }

    /// The recap takes the place of what is beside the audiobook.
    private var showsRecap: Bool { recap.isInPage && recap.isActive(for: audiobook) }

    var isLoaded: Bool { audioManager.currentAudiobook?.id == audiobook.id }

    // MARK: Header

    private func header(coverSize: CGFloat) -> some View {
        VStack(spacing: 0) {
            cover(size: coverSize)
            Text(audiobook.title ?? AudiobookModel.unknownTitle)
                .scaledFont(22, weight: .bold)
                .multilineTextAlignment(.center)
                .padding(.top, 20)
            BookCreditsLine(audiobook: audiobook).padding(.top, 5)
            if let lastListened {
                Text(String(
                    format: NSLocalizedString("Last listened %@", comment: "Book page: how long ago, as in \"12 days ago\""),
                    lastListened
                ))
                .scaledFont(14)
                .foregroundStyle(.secondary)
            }
        }
        .frame(maxWidth: .infinity)
    }

    /// iPhone Duo closed is hardly taller than wide: the cover goes beside the title, or the button
    /// would be off the screen.
    private var flatHeader: some View {
        HStack(spacing: 16) {
            cover(size: 128)
            VStack(alignment: .leading, spacing: 0) {
                Text(audiobook.title ?? AudiobookModel.unknownTitle)
                    .scaledFont(21, weight: .bold)
                    .lineLimit(3)
                BookCreditsLine(audiobook: audiobook, alignment: .leading).padding(.top, 5)
                if let lastListened {
                    Text(lastListened.prefix(1).localizedUppercase + lastListened.dropFirst())
                        .scaledFont(13)
                        .foregroundStyle(.secondary)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private func cover(size: CGFloat) -> some View {
        Button {
            withHapticFeedback { playerRouter?.present(audiobook) }
        } label: {
            CoverArtView(audiobook: audiobook, size: size, cornerRadius: 18)
        }
        .buttonStyle(.plain)
        // Presenting an audiobook loads it, which would stop the one playing.
        .allowsHitTesting(isLoaded)
        .accessibilityLabel(NSLocalizedString("Open Player", comment: "Book page: the cover, while its audiobook is loaded"))
        .accessibilityHidden(!isLoaded)
        .accessibilityIdentifier(AccessibilityIdentifiers.Library.openPlayerButton)
    }

    /// "12 days ago", on coming back to it: after a day away it says more than the position does.
    private var lastListened: String? {
        let last = audiobook.lastPlayed
        guard !isLoaded, audiobook.currentPosition > 0, !audiobook.isFinished,
              last > .distantPast, last.timeIntervalSinceNow < -24 * 3600 else { return nil }
        // "12 days ago", not "1 week ago".
        return last.formatted(Date.RelativeFormatStyle(allowedFields: [.year, .month, .day], presentation: .numeric))
    }

    // MARK: Playback

    @ViewBuilder
    private func pagePlayback(recapInPage: Bool) -> some View {
        let hasFile = AudiobookManager.shared.hasFile(audiobook)
        if hasFile || AudiobookShelfService.shared.canStream(audiobook) {
            VStack(spacing: 0) {
                pagePlayButton
                RecapButton(audiobook: audiobook, inPage: recapInPage).padding(.top, 10)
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
