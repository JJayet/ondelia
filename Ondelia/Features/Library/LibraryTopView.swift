import LibraryModels
import SwiftUI

/// What to pick up, over the shelf (design 19a): the audiobook in progress in evidence, the others as
/// cards, then Up Next and the audiobooks to link. Whatever is empty is not there.
struct LibraryTopView: View {
    /// A phone, half of iPhone Duo open, or iPad and Mac, which put the links beside the audiobook.
    enum Layout { case phone, fold, wide }

    let layout: Layout
    let entries: [ContinueReadingEntry]
    let queued: [AudiobookModel]
    let books: [AudiobookModel]
    let onOpen: (AudiobookModel) -> Void
    let onPlay: (AudiobookModel) -> Void
    let onShowUpNext: () -> Void
    let onShowLibrarian: () -> Void
    @AppStorage(LibrarianConversation.isOnKey) private var isLibrarianOn = true
    @State private var width: CGFloat = 900

    /// A window made narrow puts them under it again.
    private var isSideBySide: Bool { layout == .wide && !entries.isEmpty && width >= 560 }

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
            if let hero = entries.first?.book {
                HStack(spacing: 34) {
                    LibraryHeroView(audiobook: hero, coverSize: coverSize) { onOpen(hero) }
                        .frame(maxWidth: .infinity)
                    if isSideBySide {
                        links.frame(width: (width - 34) * 0.45)
                    }
                }
            }
            if layout == .phone { WantedArrivalView(insets: EdgeInsets(top: 18, leading: 0, bottom: 0, trailing: 0)) }
            if entries.count > 1 {
                Text(NSLocalizedString("Also in Progress", comment: "Library: the audiobooks started, after the one in evidence"))
                    .scaledFont(14, weight: .semibold)
                    .foregroundStyle(.secondary)
                    .padding(.top, 20)
                cards.padding(.top, 9)
            }
            if !isSideBySide { links.padding(.top, 10) }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width = $0 }
    }

    @ViewBuilder
    private var cards: some View {
        if layout == .phone {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 10) {
                    ForEach(entries.dropFirst().prefix(2)) { entry in
                        ContinueCardView(audiobook: entry.book) { onPlay(entry.book) }.frame(width: 214)
                    }
                }
            }
            .scrollClipDisabled()
            // Clipped to the safe width: on iPhone Duo closed the sides hold the toolbar.
            .clipShape(SidesClip())
        } else {
            // Nothing scrolls sideways into the fold, and a large window has room for them all.
            HStack(spacing: 10) {
                ForEach(entries.dropFirst().prefix(isSideBySide ? 3 : 2)) { entry in
                    ContinueCardView(audiobook: entry.book) { onPlay(entry.book) }.frame(maxWidth: 340)
                }
            }
        }
    }

    private var links: some View {
        VStack(spacing: 0) {
            // Beside the audiobook it is always there, or half the row would be a hole.
            if !queued.isEmpty || isSideBySide { UpNextRow(books: queued, onTap: onShowUpNext) }
            if isLibrarianOn { LibrarianRow(onTap: onShowLibrarian) }
            BooksToLinkRow(books: books)
        }
    }
}

/// Lets a row run to the screen's edges, over the shelf's own margin, and no further.
private struct SidesClip: Shape {
    func path(in rect: CGRect) -> Path { Path(rect.insetBy(dx: -16, dy: -60)) }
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
                HStack(spacing: 16) {
                    CoverArtView(audiobook: audiobook, size: coverSize, cornerRadius: 16)
                    VStack(alignment: .leading, spacing: 5) {
                        Text(audiobook.title ?? AudiobookModel.unknownTitle)
                            .scaledFont(coverSize > 140 ? 21 : 17, weight: .bold)
                            .lineLimit(2)
                            .truncationMode(.middle)
                            .multilineTextAlignment(.leading)
                        if let chapter = audiobook.sortedChapters.current(at: audiobook.latestPosition) {
                            Text(chapter.displayTitle)
                                .scaledFont(14)
                                .foregroundStyle(.secondary)
                                .lineLimit(1)
                        }
                        Spacer(minLength: 4)
                        VStack(alignment: .leading, spacing: 5) {
                            ProgressLine(value: audiobook.latestProgress, height: 5)
                            Text(audiobook.timeLeft.timeLeftLabel)
                                .scaledFont(13)
                                .monospacedDigit()
                                .foregroundStyle(.secondary)
                                .lineLimit(1)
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
                if isLoaded { PlayPauseIcon(tint: .onAccent) } else { Image(systemName: "play.fill") }
            }
            .font(.system(size: 21, weight: .bold))
            .foregroundStyle(Color.onAccent)
            .frame(width: 54, height: 54)
            .background(.tint, in: Circle())
            .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(PlayPauseIcon.label(for: isLoaded ? audio.playbackState : .paused))
        .accessibilityIdentifier(AccessibilityIdentifiers.Library.heroPlayButton)
    }
}

private struct ContinueCardView: View {
    let audiobook: AudiobookModel
    let onTap: () -> Void

    var body: some View {
        Button(action: onTap) {
            HStack(spacing: 12) {
                CoverArtView(audiobook: audiobook, size: 56, cornerRadius: 10, shadowOpacity: 0)
                VStack(alignment: .leading, spacing: 3) {
                    Text(audiobook.title ?? AudiobookModel.unknownTitle)
                        .scaledFont(14.5, weight: .semibold)
                        .lineLimit(1)
                        .truncationMode(.middle)
                    Text(audiobook.timeLeft.timeLeftLabel)
                        .scaledFont(13)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .padding(8)
            .background(Color.calmFill, in: .rect(cornerRadius: 18))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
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
                leading.frame(width: 28).accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 2) {
                    Text(title).scaledFont(15, weight: .semibold)
                    if let subtitle {
                        Text(subtitle).scaledFont(13).foregroundStyle(.secondary)
                    }
                }
                .lineLimit(1)
                Spacer(minLength: 8)
                Image(systemName: "chevron.right")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(.secondary)
            }
            .frame(minHeight: 58)
            .overlay(alignment: .bottom) { Rectangle().fill(.primary.opacity(0.1)).frame(height: 0.5) }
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
                if books.isEmpty { Image(systemName: "text.line.first.and.arrowtriangle.forward").foregroundStyle(.tint) }
                ForEach(Array(books.prefix(3).enumerated().reversed()), id: \.element.id) { index, book in
                    CoverArtView(audiobook: book, size: 24, cornerRadius: 5, shadowOpacity: 0.3)
                        .offset(x: CGFloat(index) * 4)
                }
            }
            .frame(width: 32, alignment: .leading)
        }
        .accessibilityIdentifier(AccessibilityIdentifiers.Library.upNextRow)
    }
}

private struct LibrarianRow: View {
    let onTap: () -> Void

    private var subtitle: String {
        guard let title = GlobalAudioManager.shared.currentAudiobook?.title else {
            return NSLocalizedString("An idea for your next audiobook", comment: "Library: what the Librarian is for")
        }
        return String(
            format: NSLocalizedString("An idea for after %@", comment: "Library: what the Librarian is for; the audiobook in the player"),
            title
        )
    }

    var body: some View {
        TopRow(
            title: NSLocalizedString("The Librarian", comment: "Who recommends books, in a conversation"),
            subtitle: subtitle,
            action: onTap
        ) {
            LibrarianOrb(size: 22)
        }
        .accessibilityIdentifier(AccessibilityIdentifiers.Library.librarianRow)
    }
}

/// "3 books to link", while there are any the listener has not waved away. A view of its own:
/// it reads the link of every audiobook, and nothing else should redraw with them.
private struct BooksToLinkRow: View {
    let books: [AudiobookModel]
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
            .sheet(item: $linking) { LinkBooksView(books: $0.books) }
        }
    }
}
