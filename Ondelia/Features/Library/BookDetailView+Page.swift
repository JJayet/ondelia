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
            scroll { RisingParts { foldRows } }
        } fallback: {
            WideColumns(leading: 320, spacing: 52) { width in
                scroll(margin: 0, titleHeight: 320) { about(coverSize: min(268, width - 40)) }
            } secondary: {
                scroll(margin: 0) { RisingParts { wideRows } }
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
                // The way back from a jump pushes the rows down, then lets them up again.
                .animation(.snappy(duration: 0.2), value: audioManager.undoSeekOrigin)
                .animation(.snappy(duration: 0.2), value: CreditsDetector.shared.isBusy(with: audiobook.id))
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
                pagePlayback.padding(.top, 20).rises(2, by: 70, after: 0.07, when: arrives)
                VStack(spacing: 0) {
                    RisingParts(after: 3) {
                        UndoSeekRow(audiobook: audiobook)
                        BookCreditsActivityRow(audiobook: audiobook)
                        listenAfterRow
                        if audiobook.currentPosition > 0 {
                            downloadRow
                            chaptersRow
                            if !audiobook.bookmarks.isEmpty { bookmarksRow }
                            notesRow
                            hardcoverRow
                            BookSummaryView(text: summary)
                            AboutTheBookSection(audiobook: audiobook)
                            details
                        } else {
                            // Over the summary, even unfolded: how far a download is shows without scrolling.
                            downloadRow
                            BookSummaryView(text: summary)
                            chaptersRow
                            hardcoverRow
                            AboutTheBookSection(audiobook: audiobook)
                            details
                        }
                    }
                }
                .padding(.top, 18)
                WatchSendRowView(audiobook: audiobook).padding(.top, 18).rises(10, by: 70, after: 0.07, when: arrives)
            }
            .frame(maxWidth: 592)
        }
    }

    /// The left side: the audiobook and what plays it.
    @ViewBuilder
    private func about(coverSize: CGFloat) -> some View {
        header(coverSize: coverSize)
        RisingParts(after: 2) {
            pagePlayback.padding(.top, 20)
            UndoSeekRow(audiobook: audiobook).padding(.top, 12)
            BookCreditsActivityRow(audiobook: audiobook).padding(.top, 12)
            listenAfterRow.padding(.top, 12)
            WatchSendRowView(audiobook: audiobook).padding(.top, 18)
        }
    }

    @ViewBuilder
    private var foldRows: some View {
        chaptersRow
        bookmarksRow
        notesRow
        downloadRow
        hardcoverRow
        BookSummaryView(text: summary, size: 15.5)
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

    var isLoaded: Bool { audioManager.currentAudiobook?.id == audiobook.id }

    private var arrives: Bool { PageFlights.shared.isArriving }

    // MARK: Header

    private func header(coverSize: CGFloat) -> some View {
        VStack(spacing: 0) {
            cover(size: coverSize)
            Text(audiobook.title ?? AudiobookModel.unknownTitle)
                .scaledFont(22, weight: .bold)
                .multilineTextAlignment(.center)
                .padding(.top, 20)
                .rises(0, by: 70, after: 0.07, when: arrives)
            BookCreditsLine(audiobook: audiobook).padding(.top, 5).rises(1, by: 70, after: 0.07, when: arrives)
            if let lastListened {
                Text(String(
                    format: NSLocalizedString("Last listened %@", comment: "Book page: how long ago, as in \"12 days ago\""),
                    lastListened
                ))
                .scaledFont(14)
                .foregroundStyle(Color.quietText)
                .multilineTextAlignment(.center)
                .rises(1, by: 70, after: 0.07, when: arrives)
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
                        .foregroundStyle(Color.quietText)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .rises(0, by: 70, after: 0.07, when: arrives)
        }
    }

    private func cover(size: CGFloat) -> some View {
        Button {
            withHapticFeedback { playerRouter?.present(audiobook) }
        } label: {
            CoverArtView(audiobook: audiobook, size: size, cornerRadius: 18)
                .coverPlace(.page, of: .book(audiobook), cornerRadius: 18)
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
}
