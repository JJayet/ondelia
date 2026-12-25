import LibraryModels
import SwiftUI

// MARK: - The page's rows (design 18)
extension BookDetailView {
    // MARK: Rows

    /// Another audiobook is playing: hear this one after it. Once this one has taken its place,
    /// the way back.
    @ViewBuilder
    var listenAfterRow: some View {
        if let current = audioManager.currentAudiobook, current.id != audiobook.id, audioManager.playbackState == .playing {
            let isNext = PlayQueue.shared.next == audiobook.id
            BookPageRow(
                title: String(
                    format: NSLocalizedString("Listen after %@", comment: "Book page: put it first in Up Next, after the audiobook playing"),
                    current.title ?? AudiobookModel.unknownTitle
                ),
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

    var bookmarksRow: some View {
        BookPageRow(
            title: NSLocalizedString("Bookmarks", comment: "Bookmarks button title"),
            value: "\(audiobook.bookmarks.count)"
        ) { showingBookmarks = true }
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
            if CreditsScanMark.isShown(for: audiobook) {
                BookDetailLine(
                    title: NSLocalizedString("Credits", comment: "Book page: whether opening and closing credits were looked for"),
                    value: NSLocalizedString("Detected", comment: "Book page: the credits scan is done")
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
