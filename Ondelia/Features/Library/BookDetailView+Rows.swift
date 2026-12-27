import LibraryModels
import SwiftUI

// MARK: - The page's rows (design 18)
extension BookDetailView {
    // MARK: Rows

    /// Another audiobook is playing: hear this one after it. None is under way: plan it all the same. Once this one has taken its place,
    /// the way back.
    @ViewBuilder
    var listenAfterRow: some View {
        if audioManager.currentAudiobook?.id != audiobook.id,
           audioManager.bookUnderway == nil || audioManager.playbackState == .playing {
            let isNext = PlayQueue.shared.next == audiobook.id
            BookPageRow(
                title: PlayQueue.addTitle,
                value: isNext ? NSLocalizedString("Added", comment: "Book page: it is first in Up Next") : "",
                symbol: isNext ? "checkmark" : "plus",
                symbolStyle: isNext ? AnyShapeStyle(Color.okGreen) : AnyShapeStyle(.tint)
            ) {
                if isNext { PlayQueue.shared.remove(audiobook) } else { PlayQueue.shared.prepend(audiobook) }
            }
        } else if isLoaded, let interrupted {
            BookPageRow(
                title: String(
                    format: NSLocalizedString("Back to %@", comment: "Player: undo the last seek, with the position it left"),
                    interrupted.title ?? AudiobookModel.unknownTitle
                ),
                value: NSLocalizedString("Paused", comment: "Book page: the audiobook this one interrupted"),
                symbol: "arrow.uturn.backward"
            ) {
                audioManager.loadAudiobook(interrupted)
                audioManager.startPlaybackAfterOpeningBook()
                self.interrupted = nil
            }
        }
    }

    /// A server's audiobook that was not on this device when the page opened: get it, see it come,
    /// then that it is here. It plays from the server meanwhile, and keeps its entry and position.
    @ViewBuilder
    var downloadRow: some View {
        let service = AudiobookShelfService.shared
        if wasRemote, let item = service.itemID(for: audiobook) {
            Group {
                if let progress = service.downloads[item] {
                    BookPageRow(
                        title: progress.isWaiting
                            ? progress.status
                            : NSLocalizedString("Downloading...", comment: "AudiobookShelf download status in the library"),
                        value: progress.fraction?.formatted(.percent.precision(.fractionLength(0)))
                            ?? progress.received.formatted(.byteCount(style: .file)),
                        symbol: progress.isPaused ? "play.circle.fill" : "pause.circle.fill"
                    ) {
                        if progress.isPaused { service.resumeDownload(id: item) } else { service.pauseDownload(id: item) }
                    }
                } else if service.importing.contains(item) {
                    BookPageRow(title: NSLocalizedString("Importing...", comment: "Importing audiobook status"))
                } else if AudiobookManager.shared.hasFile(audiobook) {
                    BookPageRow(
                        title: NSLocalizedString("On This Device", comment: "Library source: books on this device"),
                        value: fileBytes.map { $0.formatted(.byteCount(style: .file)) } ?? "",
                        symbol: "checkmark",
                        symbolStyle: AnyShapeStyle(Color.okGreen)
                    )
                } else if service.canStream(audiobook) {
                    BookPageRow(
                        title: NSLocalizedString("Download", comment: "AudiobookShelf: download item button"),
                        value: remoteBytes(item).map { $0.formatted(.byteCount(style: .file)) } ?? "",
                        symbol: "icloud.and.arrow.down"
                    ) { service.download(audiobook) }
                }
            }
            .accessibilityIdentifier(AccessibilityIdentifiers.Library.downloadRow)
        }
    }

    /// What the server says its files weigh.
    private func remoteBytes(_ item: String) -> Int64? {
        AudiobookShelfCatalog.shared.items.first { $0.id == item }?.size.flatMap { $0 > 0 ? $0 : nil }
    }

    @ViewBuilder
    var chaptersRow: some View {
        if !chapters.isEmpty {
            BookPageRow(
                title: NSLocalizedString("Chapters", comment: "Chapter list sheet title"),
                value: chaptersValue
            ) { showingChapters = true }
                .accessibilityIdentifier(AccessibilityIdentifiers.Library.chaptersRow)
        }
    }

    private var chaptersValue: String {
        guard audiobook.currentPosition > 0, let index = chapters.currentIndex(at: audiobook.latestPosition) else {
            return "\(chapters.count)"
        }
        return String(
            format: NSLocalizedString("%d of %d", comment: "Position in a count: chapter 51 of 75, book 1 of 3"),
            index + 1, chapters.count
        )
    }

    /// iPad and Mac have room for the chapters around the one to resume, each a tap from playing. The
    /// others are in the sheet the last line opens.
    @ViewBuilder
    var chapterCard: some View {
        if !chapters.isEmpty {
            let items = chapters.map { ChapterListItem($0) }
            let current = audiobook.currentPosition > 0 ? items.currentIndex(at: audiobook.latestPosition) : nil
            let shown = items.window(around: current ?? 0, limit: 6, before: 3)
            HStack {
                Text(NSLocalizedString("Chapters", comment: "Chapter list sheet title"))
                    .accessibilityAddTraits(.isHeader)
                Spacer()
                Text(chaptersValue).monospacedDigit()
            }
            .scaledFont(14, weight: .semibold)
            .foregroundStyle(.secondary)
            .padding(.top, 12)
            .padding(.bottom, 9)
            VStack(spacing: 0) {
                ForEach(shown, id: \.self) { index in
                    BookChapterLine(
                        chapter: items[index],
                        isHeard: audiobook.isFinished || index < (current ?? 0),
                        isCurrent: index == current && !audiobook.isFinished
                    ) { play(from: items[index].startTime) }
                    if index + 1 < items.endIndex { RowHairline() }
                }
                if shown.count < items.count {
                    Button(NSLocalizedString("See All", comment: "Library: open the Collections screen")) {
                        withHapticFeedback { showingChapters = true }
                    }
                    .buttonStyle(.plain)
                    .scaledFont(14.5, weight: .semibold)
                    .accentText()
                    .frame(maxWidth: .infinity, minHeight: 48)
                    .contentShape(Rectangle())
                    .accessibilityIdentifier(AccessibilityIdentifiers.Library.chaptersRow)
                }
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 2)
            .card()
            .padding(.bottom, 12)
        }
    }

    /// The place belongs to this audiobook, which is not necessarily the one playing.
    private func play(from time: TimeInterval) {
        interrupted = !isLoaded && audioManager.playbackState == .playing ? audioManager.currentAudiobook : interrupted
        audioManager.loadAudiobook(audiobook)
        audioManager.seek(to: time)
        audioManager.startPlaybackAfterOpeningBook()
    }

    var bookmarksRow: some View {
        BookPageRow(
            title: NSLocalizedString("Bookmarks", comment: "Bookmarks button title"),
            value: "\(audiobook.bookmarks.count)"
        ) { showingBookmarks = true }
    }

    /// What was kept of the chapters heard, or can be.
    @ViewBuilder
    var notesRow: some View {
        let notes = ChapterNotes.shared
        // Two devices, or two writers, may each have one on a chapter.
        let written = Set(notes.notes(for: audiobook.id).map { Int($0.range.lowerBound) }).count
        if written > 0 || !notes.unwritten(in: audiobook).isEmpty {
            BookPageRow(
                title: NSLocalizedString("The Story So Far", comment: "The page with a few lines on each chapter heard"),
                value: written > 0 ? "\(written)" : ""
            ) { openRecap(on: .chapters) }
                .accessibilityIdentifier(AccessibilityIdentifiers.Recap.notesRow)
        }
    }

    /// Only while there is a link to make. Once made it says so here, and on the next visit it
    /// is a detail like the others.
    @ViewBuilder
    var hardcoverRow: some View {
        if HardcoverService.shared.isLinked, wasUnlinked {
            let link = audiobook.hardcover
            BookPageRow(
                title: "Hardcover",
                value: link.map(linkedTo) ?? NSLocalizedString("Not linked", comment: "Book page: no Hardcover link"),
                valueStyle: AnyShapeStyle(Color.okGreen),
                needsAttention: link == nil
            ) { actions.linkHardcover(audiobook) }
        }
    }

    private func linkedTo(_ link: HardcoverLink) -> String {
        String(format: NSLocalizedString("Linked to %@", comment: "Book page: the Hardcover book it is linked to"), link.title)
    }

    @ViewBuilder
    var details: some View {
        VStack(spacing: 0) {
            // Before it is started, its length is under the button.
            if audiobook.currentPosition > 0 {
                BookDetailLine(
                    title: NSLocalizedString("Duration", comment: "Book page: detail"),
                    value: audiobook.duration.hoursMinutesFormatted
                )
            }
            if let fileBytes, fileBytes > 0, !wasRemote {
                BookDetailLine(
                    title: NSLocalizedString("On This Device", comment: "Library source: books on this device"),
                    value: fileBytes.formatted(.byteCount(style: .file))
                )
            }
            // Asked for from the menu, a scan shows nothing else on this page.
            let isDetecting = CreditsDetector.shared.isBusy(with: audiobook.id)
            if isDetecting || CreditsScanMark.isShown(for: audiobook) {
                BookDetailLine(
                    title: NSLocalizedString("Credits", comment: "Book page: whether opening and closing credits were looked for"),
                    value: isDetecting
                        ? NSLocalizedString("Detecting…", comment: "Book page: the credits scan is running")
                        : NSLocalizedString("Detected", comment: "Book page: the credits scan is done")
                )
            }
            if let date = audiobook.hardcover?.releaseDate {
                BookDetailLine(
                    title: NSLocalizedString("Published", comment: "Book page: first publication date"),
                    value: date.formatted(date: .long, time: .omitted)
                )
            }
            if let link = audiobook.hardcover {
                seriesRow(link)
                if !wasUnlinked {
                    BookDetailLine(title: "Hardcover", value: linkedTo(link)) { actions.linkHardcover(audiobook) }
                }
            }
        }
        .padding(.top, 12)
    }

    /// Tapping asks Hardcover which series the book is in, and offers a choice when there are
    /// several: a shared universe or an omnibus can put it in the wrong one.
    private func seriesRow(_ link: HardcoverLink) -> some View {
        BookDetailLine(
            title: NSLocalizedString("Series", comment: "Series picker title"),
            value: link.seriesName.map { [$0, link.volumeBadge].compactMap { $0 }.joined(separator: " · ") }
                ?? NSLocalizedString("None", comment: "Book page: the audiobook is in no series")
        ) { Task { await openSeriesPicker() } }
            .accessibilityHint(NSLocalizedString("Choose the series", comment: "Hardcover chip hint"))
            .confirmationDialog(
                NSLocalizedString("Series", comment: "Series picker title"),
                isPresented: $showingSeriesPicker,
                titleVisibility: .visible
            ) { seriesPickerButtons }
    }
}

/// A chapter on the audiobook's page: heard, being heard, or still to come.
private struct BookChapterLine: View {
    let chapter: ChapterListItem
    let isHeard: Bool
    let isCurrent: Bool
    let onTap: () -> Void

    var body: some View {
        Button {
            withHapticFeedback { onTap() }
        } label: {
            HStack(spacing: 14) {
                Text(verbatim: "\(chapter.number)")
                    .scaledFont(13.5)
                    .monospacedDigit()
                    .foregroundStyle(isCurrent ? AnyShapeStyle(Color.chosenAccent) : AnyShapeStyle(.secondary))
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                    .frame(width: 26, alignment: .trailing)
                Text(chapter.displayTitle)
                    .scaledFont(15, weight: isCurrent ? .bold : .medium)
                    .lineLimit(1)
                    .truncationMode(.middle)
                    .frame(maxWidth: .infinity, alignment: .leading)
                if isCurrent {
                    Text(NSLocalizedString("In Progress", comment: "Filter: books in progress"))
                        .scaledFont(13, weight: .semibold)
                } else if isHeard {
                    Image(systemName: "checkmark")
                        .font(.system(size: 13, weight: .bold))
                        .foregroundStyle(.secondary)
                        .accessibilityLabel(NSLocalizedString("Listened", comment: "Book page: a chapter already heard"))
                }
            }
            .foregroundStyle(isCurrent ? AnyShapeStyle(Color.chosenAccent) : AnyShapeStyle(.primary))
            .frame(minHeight: 48)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
    }
}
