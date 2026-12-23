import LibraryModels
import SwiftUI
import TipKit

/// A collection on its own screen: fanned covers, the totals, one progress bar per book, the
/// resume button, the back-to-back toggle, then the books in the collection's order.
struct CollectionDetailView: View {
    let collection: CollectionModel
    let bookActions: BookActions
    let onSelectBook: (AudiobookModel) -> Void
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
    let onRename: (CollectionModel) -> Void
    let onDelete: (CollectionModel) -> Void
    /// The right half of the Collections screen on iPhone Duo (design 10b): the screen's bar
    /// is the list's, so the label and the menu sit in the pane.
    var embedded = false

    @Environment(\.playerRouter) private var playerRouter
    @Environment(\.isFoldSplit) private var isFoldSplit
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
                    // The bar's centre is the fold: the label moves into the left half there.
                    if !isFoldSplit {
                        ToolbarItem(placement: .principal) { kindLabel }
                    }
                    ToolbarItem(placement: .topBarTrailing) { moreMenu }
                }
        }
    }

    private var content: some View {
        // iPhone Duo around its fold (design 9b): the stack, progress and resume on the left,
        // the books on the right.
        FoldSplit {
            ScrollView {
                VStack(spacing: 14) {
                    kindLabel
                    hero
                    TipView(AutoContinueTip())
                    progressCard
                }
                .padding(.horizontal, 16)
                .padding(.bottom, 30)
            }
        } secondary: {
            ScrollView {
                booksSection
                    .padding(.horizontal, 16)
                    .padding(.bottom, 30)
            }
        } fallback: {
            ScrollView {
                VStack(spacing: 14) {
                    if embedded {
                        HStack {
                            kindLabel
                            Spacer()
                            moreMenu
                                .frame(width: 40, height: 40)
                                .glassEffect(.regular, in: Circle())
                        }
                    }
                    hero
                    TipView(AutoContinueTip())
                    progressCard
                    booksSection
                }
                .padding(.horizontal, 16)
                .padding(.bottom, 30)
                .frame(maxWidth: 640)
                .frame(maxWidth: .infinity)
            }
        }
        // Embedded, the Collections screen's backdrop runs under both halves: a second one here
        // drew a seam beside the fold instead of on it.
        .background {
            if !embedded { TintedBackground(tint: CoverTintCache.tint(for: group.books.first), intensity: 1) }
        }
        .scrollContentBackground(.hidden)
    }

    // MARK: - Hero

    private var hero: some View {
        VStack(spacing: 8) {
            ZStack {
                // First book on top, each next one a step behind it.
                // Server books too: a server series may hold one Library book among many.
                let covers = group.coverSources
                ForEach(Array(covers.enumerated()), id: \.element.id) { index, source in
                    let spread = Double(index) - Double(covers.count - 1) / 2
                    CollectionCover(source: source, size: 118, cornerRadius: 18)
                        .rotationEffect(.degrees(spread * 12))
                        .offset(x: spread * 62, y: abs(spread) * 6)
                        .zIndex(Double(-index))
                }
            }
            .frame(height: 150)
            .padding(.top, 8)

            Text(group.name)
                .scaledFont(28, weight: .bold)
                .multilineTextAlignment(.center)

            Text(credits)
                .scaledFont(14)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)

            if group.isSeries {
                Label(
                    NSLocalizedString("Series and volumes filled in by Hardcover", comment: "Collection detail: source badge"),
                    systemImage: "checkmark"
                )
                .scaledFont(12, weight: .semibold)
                .foregroundStyle(.green)
                .padding(.horizontal, 12)
                .frame(minHeight: 30)
                .background(.green.opacity(0.14), in: Capsule())
                .padding(.top, 4)
            }
        }
    }

    /// "Brandon Sanderson · 3 volumes · 68h 32m".
    private var credits: String {
        [group.author, group.countLabel, group.totalDuration.hoursMinutesFormatted]
            .compactMap { $0 }
            .joined(separator: " · ")
    }

    // MARK: - Progress

    private var progressCard: some View {
        VStack(spacing: 0) {
            HStack(alignment: .firstTextBaseline) {
                Text(String(
                    format: group.isSeries
                        ? NSLocalizedString("%d%% of the series", comment: "Series progress")
                        : NSLocalizedString("%d%% listened", comment: "Percent of the book heard"),
                    Int(group.progressFraction * 100)
                ))
                .scaledFont(13.5, weight: .semibold)

                Spacer()

                Text(String(
                    format: NSLocalizedString("%@ left", comment: "Remaining listening time"),
                    group.remaining.hoursMinutesFormatted
                ))
                .scaledFont(12.5)
                .foregroundStyle(.secondary)
            }
            .padding(.bottom, 10)

            segmentedProgress

            if let current = group.currentBook {
                Button { play(current) } label: {
                    HStack(spacing: 9) {
                        Image(systemName: "play.fill").font(.system(size: 14, weight: .bold))
                        Text(resumeTitle(for: current))
                            .scaledFont(15.5, weight: .semibold)
                            .lineLimit(1)
                            .minimumScaleFactor(0.8)
                    }
                    .foregroundStyle(.black)
                    .frame(maxWidth: .infinity)
                    .frame(minHeight: 52)
                    .background(.tint, in: Capsule())
                }
                .buttonStyle(.plain)
                .padding(.top, 16)
            }

            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 3) {
                    Text(NSLocalizedString("Play back to back", comment: "Collection toggle: chain the books"))
                        .scaledFont(15)
                    Text(NSLocalizedString("The next book starts when this one ends", comment: "Collection toggle explanation"))
                        .scaledFont(11.5)
                        .foregroundStyle(.secondary)
                }
                Spacer(minLength: 8)
                Toggle(NSLocalizedString("Play back to back", comment: "Collection toggle: chain the books"), isOn: Binding(
                    get: { collection.autoContinue },
                    set: { manager.setAutoContinue($0, for: collection) }
                ))
                .labelsHidden()
            }
            .padding(.top, 16)
        }
        .padding(18)
        .glassCard(cornerRadius: 28)
    }

    /// One bar per book, as wide as the book is long, with its volume label underneath.
    private var segmentedProgress: some View {
        let total = max(group.totalDuration, 1)
        let gap: CGFloat = 4
        let books = group.books
        return GeometryReader { geometry in
            let available = geometry.size.width - gap * CGFloat(max(books.count - 1, 0))
            VStack(spacing: 6) {
                HStack(spacing: gap) {
                    ForEach(books, id: \.id) { book in
                        ProgressLine(value: book.progressFraction, height: 6, color: book.isFinished ? .green : nil)
                            .frame(width: max(available * book.duration / total, 6), height: 6)
                    }
                }
                HStack(spacing: gap) {
                    ForEach(Array(books.enumerated()), id: \.element.id) { index, book in
                        Text(volumeLabel(book, index: index))
                            .font(.system(size: 9, weight: .semibold))
                            .tracking(1)
                            .lineLimit(1)
                            .foregroundStyle(.tertiary)
                            .frame(width: max(available * book.duration / total, 6), alignment: .leading)
                    }
                }
            }
        }
        .frame(height: 26)
    }

    // MARK: - Helpers

    /// Hardcover's volume badge in a series; the row's position in a hand-made collection,
    /// where a badge from some other series would mean nothing.
    func volumeLabel(_ book: AudiobookModel, index: Int) -> String {
        (group.isSeries ? book.hardcover?.volumeBadge : nil) ?? "#\(index + 1)"
    }

    /// "Resume #1 · ch. 14", or "Play #1" for a book not started.
    private func resumeTitle(for book: AudiobookModel) -> String {
        let index = group.books.firstIndex { $0.id == book.id } ?? 0
        let label = volumeLabel(book, index: index)
        guard book.currentPosition > 0 else {
            return String(format: NSLocalizedString("Play %@", comment: "Collection: start a volume"), label)
        }
        if let chapter = chapterPosition(in: book)?.number {
            return String(format: NSLocalizedString("Resume %@ · ch. %d", comment: "Collection: resume a volume at a chapter"), label, chapter)
        }
        return String(format: NSLocalizedString("Resume %@", comment: "Collection: resume a volume"), label)
    }

    /// 1-based chapter the saved position sits in, out of how many; nil without chapters. Both at
    /// once: each look at the chapters reads and sorts them all.
    func chapterPosition(in book: AudiobookModel) -> (number: Int, count: Int)? {
        let chapters = book.sortedChapters
        guard !chapters.isEmpty else { return nil }
        return ((chapters.currentIndex(at: book.currentPosition) ?? 0) + 1, chapters.count)
    }

    func play(_ book: AudiobookModel) {
        withHapticFeedback(.medium) {}
        audioManager.loadAudiobook(book)
        audioManager.startPlaybackAfterOpeningBook()
        playerRouter?.present(book)
    }
}
