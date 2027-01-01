import LibraryModels
import SwiftUI

/// What to pick up, over the shelf (design 19a): the audiobook in progress in evidence, then Up Next and
/// the audiobooks to link. Whatever is empty is not there.
struct LibraryTopView: View {
    /// A phone, half of iPhone Duo open, or iPad and Mac, which put the links beside the audiobook.
    enum Layout { case phone, fold, wide }

    let layout: Layout
    let hero: AudiobookModel?
    let queued: [AudiobookModel]
    let books: [AudiobookModel]
    let onOpen: (AudiobookModel) -> Void
    let onShowUpNext: () -> Void
    @State private var width: CGFloat = 900

    /// A window made narrow puts them under it again.
    private var isSideBySide: Bool { layout == .wide && hero != nil && width >= 560 }

    private var coverSize: CGFloat {
        switch layout {
        case .phone: 132
        case .fold: 136
        case .wide: width >= 820 ? 176 : 150
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            if layout != .phone { WantedArrivalView(insets: EdgeInsets(top: 0, leading: 0, bottom: 18, trailing: 0)) }
            if let hero {
                HStack(spacing: 34) {
                    LibraryHeroView(audiobook: hero, coverSize: coverSize) { onOpen(hero) }
                        .opens(0)
                        .frame(maxWidth: .infinity)
                    if isSideBySide {
                        links.frame(width: (width - 34) * 0.45)
                    }
                }
            }
            if layout == .phone { WantedArrivalView(insets: EdgeInsets(top: 18, leading: 0, bottom: 0, trailing: 0)) }
            if !isSideBySide { links.padding(.top, 10) }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width = $0 }
    }

    private var links: some View {
        VStack(spacing: 0) {
            // Beside the audiobook it is always there, or half the row would be a hole.
            if !queued.isEmpty || isSideBySide { UpNextRow(books: queued, onTap: onShowUpNext) }
            BooksToLinkRow(books: books, isUnderAnother: !queued.isEmpty || isSideBySide)
        }
        .opens(2)
    }
}

/// The audiobook in progress: a tap on it opens its page, the button plays it in place.
struct LibraryHeroView: View {
    let audiobook: AudiobookModel
    var coverSize: CGFloat = 132
    let onOpen: () -> Void
    private let audio = GlobalAudioManager.shared

    private var isLoaded: Bool { audio.currentAudiobook?.id == audiobook.id }

    var body: some View {
        ZStack(alignment: .bottomTrailing) {
            Button {
                withHapticFeedback { onOpen() }
            } label: {
                RowOrColumn(spacing: 16, columnSpacing: 12) {
                    CoverArtView(audiobook: audiobook, size: coverSize, cornerRadius: 16)
                        .accessibilityHidden(true)
                        .coverPlace(.hero, of: .book(audiobook), cornerRadius: 16)
                    VStack(alignment: .leading, spacing: 5) {
                        Text(audiobook.title ?? AudiobookModel.unknownTitle)
                            .scaledFont(coverSize > 140 ? 21 : 17, weight: .bold)
                            .wrapsWhenLarge(2)
                            .truncationMode(.middle)
                            .multilineTextAlignment(.leading)
                        if !audiobook.isFinished, let chapter = audiobook.sortedChapters.current(at: audiobook.latestPosition) {
                            Text(chapter.displayTitle)
                                .scaledFont(14)
                                .foregroundStyle(Color.quietText)
                                .wrapsWhenLarge()
                                .multilineTextAlignment(.leading)
                        }
                        Spacer(minLength: 4)
                        VStack(alignment: .leading, spacing: 5) {
                            ProgressLine(value: audiobook.latestProgress, height: 5)
                            Text(audiobook.isFinished
                                ? NSLocalizedString("Completed", comment: "Filter: completed books")
                                : audiobook.timeLeft.timeLeftLabel)
                                .scaledFont(13)
                                .monospacedDigit()
                                .foregroundStyle(Color.quietText)
                                .wrapsWhenLarge()
                                .multilineTextAlignment(.leading)
                        }
                        // The button beside them.
                        .padding(.trailing, 66)
                    }
                    .padding(.vertical, 4)
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                .frame(minHeight: coverSize)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityElement(children: .combine)
            .accessibilityIdentifier(AccessibilityIdentifiers.Library.heroBook)

            playButton
        }
    }

    private var playButton: some View {
        Button {
            withHapticFeedback(.medium) {
                if isLoaded {
                    if audio.playbackState != .loading { audio.togglePlayback() }
                } else {
                    audio.loadAudiobook(audiobook)
                    audio.startPlaybackAfterOpeningBook()
                }
            }
        } label: {
            Group {
                if audiobook.isFinished {
                    Image(systemName: "arrow.counterclockwise")
                } else if isLoaded {
                    PlayPauseIcon(tint: .onAccent)
                } else {
                    Image(systemName: "play.fill")
                }
            }
            .font(.system(size: 21, weight: .bold))
            .foregroundStyle(Color.onAccent)
            .frame(width: 54, height: 54)
            .background(.tint, in: Circle())
            .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(audiobook.isFinished
            ? NSLocalizedString("Listen Again", comment: "Book page: play a finished audiobook from its start")
            : PlayPauseIcon.label(for: isLoaded ? audio.playbackState : .paused))
        .accessibilityValue(isLoaded ? audio.waitNotice : "")
        .accessibilityIdentifier(AccessibilityIdentifiers.Library.heroPlayButton)
    }
}

/// One line that opens something else.
private struct TopRow<Leading: View>: View {
    let title: String
    var subtitle: String?
    let action: () -> Void
    @ViewBuilder let leading: Leading

    var body: some View {
        Button { withHapticFeedback { action() } } label: {
            HStack(spacing: 12) {
                leading.frame(width: 28, alignment: .leading).accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 2) {
                    Text(title).scaledFont(15, weight: .semibold)
                    if let subtitle {
                        Text(subtitle).scaledFont(13).foregroundStyle(Color.quietText)
                    }
                }
                .wrapsWhenLarge()
                .multilineTextAlignment(.leading)
                Spacer(minLength: 8)
                RowChevron()
            }
            .frame(minHeight: 58)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

private struct UpNextRow: View {
    let books: [AudiobookModel]
    let onTap: () -> Void

    private var summary: String {
        guard let book = books.first else {
            return NSLocalizedString("Nothing for now", comment: "Library, Up Next: the list is empty")
        }
        let first = book.title ?? AudiobookModel.unknownTitle
        guard books.count > 1 else { return first }
        return String(
            format: NSLocalizedString("%@, then %d more", comment: "Library, Up Next: the first audiobook, and how many follow"),
            first, books.count - 1
        )
    }

    var body: some View {
        TopRow(
            title: NSLocalizedString("Up Next", comment: "Section title for the play queue"),
            subtitle: summary,
            action: onTap
        ) {
            ZStack(alignment: .leading) {
                if books.isEmpty { Image(systemName: "text.line.first.and.arrowtriangle.forward").scaledSymbol(17).foregroundStyle(.tint) }
                ForEach(Array(books.prefix(3).enumerated().reversed()), id: \.element.id) { index, book in
                    CoverArtView(audiobook: book, size: 24, cornerRadius: 5, shadowOpacity: 0.3)
                        .coverPlace(.upNext, of: .book(book), cornerRadius: 5, pops: 1.3)
                        .offset(x: CGFloat(index) * 4)
                }
            }
            .frame(width: 32, alignment: .leading)
        }
        .accessibilityIdentifier(AccessibilityIdentifiers.Library.upNextRow)
    }
}

/// "3 books to link", while there are any the listener has not waved away. A view of its own:
/// it reads the link of every audiobook, and nothing else should redraw with them.
private struct BooksToLinkRow: View {
    let books: [AudiobookModel]
    let isUnderAnother: Bool
    @State private var linking: LinkSession?

    private struct LinkSession: Identifiable {
        let id = UUID()
        let books: [AudiobookModel]
    }

    var body: some View {
        let unlinked = HardcoverService.shared.isLinked
            ? books.filter { $0.hardcover == nil && !HardcoverDeclined.shared.contains($0) }
            : []
        // Kept while the sheet is up: its last book linked, the row would take the sheet with it.
        if !unlinked.isEmpty || linking != nil {
            TopRow(title: String(localized: "\(unlinked.count) books to link", comment: "Library: audiobooks with no Hardcover link")) {
                linking = LinkSession(books: unlinked)
            } leading: {
                Circle().fill(Color.hardcoverAmber).frame(width: 9, height: 9)
            }
            .overlay(alignment: .top) {
                if isUnderAnother { Rectangle().fill(.primary.opacity(0.1)).frame(height: 0.5) }
            }
            .sheet(item: $linking) { LinkBooksView(books: $0.books) }
        }
    }
}
