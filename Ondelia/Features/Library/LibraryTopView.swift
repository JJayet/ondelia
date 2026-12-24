import LibraryModels
import SwiftUI

/// What to pick up, over the phone's shelf (design 19a): the audiobook in progress in evidence,
/// the others as cards, then Up Next and the audiobooks to link. Whatever is empty is not there.
struct LibraryTopView: View {
    let entries: [ContinueReadingEntry]
    let queued: [AudiobookModel]
    let books: [AudiobookModel]
    let onOpen: (AudiobookModel) -> Void
    let onPlay: (AudiobookModel) -> Void
    let onPlayQueued: (AudiobookModel) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            if let hero = entries.first?.book {
                LibraryHeroView(audiobook: hero) { onOpen(hero) }
            }
            if entries.count > 1 {
                Text(NSLocalizedString("Also in Progress", comment: "Library: the audiobooks started, after the one in evidence"))
                    .scaledFont(14, weight: .semibold)
                    .foregroundStyle(.secondary)
                    .padding(.top, 20)
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 10) {
                        ForEach(entries.dropFirst()) { entry in
                            ContinueCardView(audiobook: entry.book) { onPlay(entry.book) }
                        }
                    }
                }
                .scrollClipDisabled()
                // Clipped to the safe width: on iPhone Duo closed the sides hold the toolbar.
                .clipShape(SidesClip())
                .padding(.top, 9)
            }
            VStack(spacing: 0) {
                if !queued.isEmpty { UpNextRow(books: queued, onPlay: onPlayQueued) }
                BooksToLinkRow(books: books)
            }
            .padding(.top, 10)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// Lets a row run to the screen's edges, over the shelf's own margin, and no further.
private struct SidesClip: Shape {
    func path(in rect: CGRect) -> Path { Path(rect.insetBy(dx: -16, dy: -60)) }
}

/// The audiobook in progress: a tap on it opens its page, the button plays it in place.
private struct LibraryHeroView: View {
    let audiobook: AudiobookModel
    let onOpen: () -> Void
    private let audio = GlobalAudioManager.shared

    private var isLoaded: Bool { audio.currentAudiobook?.id == audiobook.id }

    var body: some View {
        HStack(alignment: .bottom, spacing: 12) {
            Button {
                withHapticFeedback { onOpen() }
            } label: {
                HStack(spacing: 16) {
                    CoverArtView(audiobook: audiobook, size: 132, cornerRadius: 16)
                    VStack(alignment: .leading, spacing: 5) {
                        Text(audiobook.title ?? AudiobookModel.unknownTitle)
                            .scaledFont(17, weight: .bold)
                            .lineLimit(2)
                            .truncationMode(.middle)
                            .multilineTextAlignment(.leading)
                        if let chapter = audiobook.sortedChapters.current(at: audiobook.currentPosition) {
                            Text(chapter.displayTitle)
                                .scaledFont(14)
                                .foregroundStyle(.secondary)
                                .lineLimit(1)
                        }
                        Spacer(minLength: 4)
                        ProgressLine(value: audiobook.progressFraction, height: 5)
                        Text(audiobook.timeLeft.timeLeftLabel)
                            .scaledFont(13)
                            .monospacedDigit()
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    }
                    .padding(.vertical, 4)
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                .frame(minHeight: 132)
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
                if isLoaded { PlayPauseIcon(tint: .black) } else { Image(systemName: "play.fill") }
            }
            .font(.system(size: 21, weight: .bold))
            .foregroundStyle(.black.opacity(0.85))
            .frame(width: 54, height: 54)
            .background(.tint, in: Circle())
            .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .standsInForMiniPlayer(isLoaded)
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
            .frame(width: 214)
            .background(Color.calmFill, in: .rect(cornerRadius: 18))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
    }
}

/// One line that opens a sheet.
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
    let onPlay: (AudiobookModel) -> Void
    @State private var showingQueue = false

    private var summary: String {
        let first = books.first?.title ?? AudiobookModel.unknownTitle
        guard books.count > 1 else { return first }
        return String(
            format: NSLocalizedString("%@, then %d more", comment: "Library, Up Next: the first audiobook, and how many follow"),
            first, books.count - 1
        )
    }

    var body: some View {
        TopRow(
            title: NSLocalizedString("Up Next", comment: "Section title for the play queue"),
            subtitle: summary
        ) {
            showingQueue = true
        } leading: {
            ZStack(alignment: .leading) {
                ForEach(Array(books.prefix(3).enumerated().reversed()), id: \.element.id) { index, book in
                    CoverArtView(audiobook: book, size: 24, cornerRadius: 5, shadowOpacity: 0.3)
                        .offset(x: CGFloat(index) * 4)
                }
            }
            .frame(width: 32, alignment: .leading)
        }
        .accessibilityIdentifier(AccessibilityIdentifiers.Library.upNextRow)
        .sheet(isPresented: $showingQueue) { PlayQueueView(chained: nil, onPlay: onPlay) }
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
