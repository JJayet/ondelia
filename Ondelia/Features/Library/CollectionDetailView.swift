import LibraryModels
import SwiftUI
import TipKit

/// A collection on its own screen (design 3b): its covers, the one to hear next in front, what is
/// left of it, the button that resumes it, the way to Up Next, then its books in its order.
struct CollectionDetailView: View {
    let collection: CollectionModel
    let bookActions: BookActions
    let onSelectBook: (AudiobookModel) -> Void
    let onShowUpNext: () -> Void
    let onRename: (CollectionModel) -> Void
    let onDelete: (CollectionModel) -> Void
    var embedded = false

    var body: some View {
        // Here, and handed down: the screen reads it a dozen times, once per row among others,
        // and working it out sorts the books.
        let books = AudiobookShelfCatalog.shared.visible(
            // Streamed books hide while the server is off, as on the shelf.
            AudiobookManager.shared.orderedBooks(in: collection), linked: AudiobookShelfService.shared.libraryBooks
        )
        CollectionDetailContent(
            group: CollectionGroup(collection: collection, books: books),
            bookActions: bookActions,
            onSelectBook: onSelectBook,
            onShowUpNext: onShowUpNext,
            onRename: onRename,
            onDelete: onDelete,
            embedded: embedded
        )
    }
}

/// The screen itself, for the books `CollectionDetailView` found.
struct CollectionDetailContent: View {
    let group: CollectionGroup
    let bookActions: BookActions
    let onSelectBook: (AudiobookModel) -> Void
    let onShowUpNext: () -> Void
    let onRename: (CollectionModel) -> Void
    let onDelete: (CollectionModel) -> Void
    /// The right half of the Collections screen on iPhone Duo (design 10b): the screen's bar
    /// is the list's, so the menu sits in the pane.
    var embedded = false

    @Environment(\.playerRouter) private var playerRouter
    @Environment(\.isShortScreen) private var isShortScreen
    @AppStorage(CollectionGroup.showMissingKey) var showMissing = true
    let manager = AudiobookManager.shared
    private let audioManager = GlobalAudioManager.shared

    var collection: CollectionModel { group.collection }

    var body: some View {
        if embedded {
            content
        } else {
            content
                .navigationTitle("")
                .navigationBarTitleDisplayMode(.inline)
                .toolbarBackground(.hidden, for: .navigationBar)
                .toolbar {
                    ToolbarItem(placement: .topBarTrailing) { moreMenu }
                }
        }
    }

    private var content: some View {
        // The covers, the button and Up Next on the left, the books on the right: either side of
        // iPhone Duo's fold (design 9b), and on iPad and Mac.
        FoldSplit {
            scroll {
                hero(coverSize: 180)
                actions
            }
        } secondary: {
            scroll { booksSection }
        } fallback: {
            WideColumns(leading: 320, spacing: 52) { width in
                scroll(margin: 0) {
                    hero(coverSize: min(196, width / 1.4))
                    actions
                }
            } secondary: {
                scroll(margin: 0) {
                    booksSection
                        .padding(.horizontal, 18)
                        .padding(.vertical, 4)
                        .card()
                }
            } narrow: {
                scroll {
                    if embedded {
                        moreMenu
                            .frame(width: 40, height: 40)
                            .glassEffect(.regular, in: Circle())
                            .frame(maxWidth: .infinity, alignment: .trailing)
                    }
                    if isShortScreen { flatHero } else { hero(coverSize: 180) }
                    actions
                    booksSection
                }
            }
        }
        // Embedded, the Collections screen's backdrop runs under both halves: a second one here
        // drew a seam beside the fold instead of on it.
        .background {
            if !embedded { BookBackdrop(audiobook: group.currentBook ?? group.books.first) }
        }
        .scrollContentBackground(.hidden)
    }

    private func scroll(margin: CGFloat = 24, @ViewBuilder content: () -> some View) -> some View {
        let bleed = margin == 0 ? WideLayout.bleed : 0
        return ScrollView {
            VStack(spacing: 0) { content() }
                .padding(.horizontal, margin + bleed)
                .padding(.bottom, 30)
                .frame(maxWidth: 640 + bleed * 2)
                .frame(maxWidth: .infinity)
        }
        .padding(.horizontal, -bleed)
        .scrollIndicators(margin == 0 ? .hidden : .automatic)
    }

    // MARK: - Hero

    private func hero(coverSize: CGFloat) -> some View {
        VStack(spacing: 0) {
            CollectionStack(sources: group.stackSources, size: coverSize)
                .padding(.top, 8)
            name.padding(.top, 22)
            Text(summary)
                .scaledFont(14.5)
                .foregroundStyle(.secondary)
                .padding(.top, 7)
        }
        .multilineTextAlignment(.center)
        .frame(maxWidth: .infinity)
        .padding(.bottom, 16)
    }

    /// The covers beside the name, where a screen is hardly taller than wide.
    private var flatHero: some View {
        HStack(spacing: 16) {
            CollectionStack(sources: group.stackSources, size: 104)
            VStack(alignment: .leading, spacing: 5) {
                name.lineLimit(3)
                Text(summary)
                    .scaledFont(14)
                    .foregroundStyle(.secondary)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.bottom, 18)
    }

    private var name: some View {
        Text(group.name)
            .scaledFont(24, weight: .bold)
            .accessibilityAddTraits(.isHeader)
            .accessibilityIdentifier(AccessibilityIdentifiers.Library.collectionTitle)
    }

    /// "5 books · 55h 6m left", or its whole length once there is nothing left.
    private var summary: String {
        let remaining = group.remaining
        return group.countLabel + " · "
            + (remaining > 0 ? remaining.timeLeftInline : group.totalDuration.hoursMinutesFormatted)
    }

    // MARK: - Listening

    @ViewBuilder
    private var actions: some View {
        if let current = group.currentBook {
            Button { play(current) } label: {
                HStack(spacing: 11) {
                    Image(systemName: "play.fill").font(.system(size: 15, weight: .bold))
                    Text(resumeTitle(for: current))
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
            .padding(.bottom, 6)
        }
        upNextRows
    }

    /// Hear what is left of it after the audiobook in the player; once that is so, see where it
    /// stands among what follows.
    @ViewBuilder
    private var upNextRows: some View {
        let isInUpNext = group.isInUpNext
        if let playing = audioManager.currentAudiobook, isInUpNext || !group.toHear.isEmpty {
            BookPageRow(
                title: String(
                    format: NSLocalizedString("Listen after %@", comment: "Book page: put it first in Up Next, after the audiobook playing"),
                    playing.title ?? AudiobookModel.unknownTitle
                ),
                symbol: isInUpNext ? "checkmark" : "plus",
                symbolStyle: isInUpNext ? AnyShapeStyle(Color.okGreen) : AnyShapeStyle(.tint)
            ) {
                withAnimation { isInUpNext ? group.removeFromUpNext() : group.addToUpNext(next: true) }
            }
            .accessibilityAddTraits(isInUpNext ? .isSelected : [])
            .accessibilityIdentifier(AccessibilityIdentifiers.Library.listenAfterRow)
        }
        if isInUpNext {
            BookPageRow(
                title: NSLocalizedString("See Up Next", comment: "Collection page: open Up Next, which it was added to"),
                value: UpNextView.countLabel(PlayQueue.shared.books(in: manager.audiobooks).count)
            ) { onShowUpNext() }
                .accessibilityIdentifier(AccessibilityIdentifiers.Library.collectionUpNextRow)
        }
    }

    // MARK: - Helpers

    /// "Resume · Iron Gold", or "Start · Iron Gold" for a book never listened to.
    private func resumeTitle(for book: AudiobookModel) -> String {
        let verb = book.currentPosition > 0
            ? NSLocalizedString("Resume", comment: "Wide shelf: eyebrow over the book to pick up")
            : NSLocalizedString("Start", comment: "Book page: play an audiobook never listened to")
        return "\(verb) · \(book.title ?? AudiobookModel.unknownTitle)"
    }

    func play(_ book: AudiobookModel) {
        withHapticFeedback(.medium) {}
        audioManager.loadAudiobook(book)
        audioManager.startPlaybackAfterOpeningBook()
        playerRouter?.present(book)
    }
}
