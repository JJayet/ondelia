import LibraryModels
import SwiftUI

/// The audiobook the Librarian offers, why, and what can be done with it at once.
struct LibrarianOfferView: View {
    enum Layout {
        /// Under the answer, the cover beside the title.
        case inline(cover: CGFloat)
        /// In a column of its own, the cover over the title.
        case beside(cover: CGFloat)
    }

    let offer: LibrarianConversation.Offer
    let layout: Layout
    @State private var isOpening = false
    @Environment(\.playerRouter) private var playerRouter
    private let audio = GlobalAudioManager.shared
    private let queue = PlayQueue.shared
    private let wanted = WantedBooks.shared

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            switch layout {
            case .inline(let cover):
                RowOrColumn(spacing: 16, columnSpacing: 14) {
                    LibrarianOfferCover(offer: offer, size: cover, cornerRadius: 14)
                    words(titleSize: 19).frame(maxWidth: .infinity, alignment: .leading)
                }
            case .beside(let cover):
                LibrarianOfferCover(offer: offer, size: cover, cornerRadius: 20)
                words(titleSize: 24).padding(.top, 20)
            }
            if !offer.why.isEmpty { Text(offer.why).scaledFont(15.5).padding(.top, 14) }
            actions.padding(.top, 14)
            if case .owned(let book) = offer.book { LibrarianCollectionsView(book: book) }
        }
    }

    private func words(titleSize: CGFloat) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            Text(offer.tag).scaledFont(13, weight: .semibold).accentText()
            Text(offer.title).scaledFont(titleSize, weight: .bold)
            if let meta { Text(meta).scaledFont(13.5).foregroundStyle(Color.quietText) }
        }
        .accessibilityElement(children: .combine)
    }

    private var meta: String? {
        let count: String? = if case .collection(let collection) = offer.book {
            String(format: NSLocalizedString("%d books", comment: "Number of books in a collection"), collection.bookCount)
        } else {
            nil
        }
        let length: String? = if case .elsewhere(let book) = offer.book {
            book.length
        } else {
            offer.duration > 0 ? offer.duration.hoursMinutesFormatted : nil
        }
        let parts = [offer.author, count, length].compactMap { $0 }
        return parts.isEmpty ? nil : parts.joined(separator: " · ")
    }

    // MARK: - Actions

    @ViewBuilder
    private var actions: some View {
        switch offer.book {
        case .owned(let book):
            // Gone from the Library or the server since: nothing to do with it.
            if let entry = LibraryEntry.entry(of: book) { listen(to: entry) }
        case .elsewhere(let book):
            if let listed = wanted.wanted(book.identity) { inWantToRead(listed) } else { addButton(book) }
        case .collection(let collection):
            // Gone from the server since: nothing to do with it.
            if let series = AudiobookShelfCatalog.shared.group(collection.id) { LibrarianCollectionActions(series: series) }
        }
    }

    @ViewBuilder
    private func listen(to entry: LibraryEntry) -> some View {
        Button {
            open(entry) { book in
                audio.loadAudiobook(book)
                audio.startPlaybackAfterOpeningBook()
                playerRouter?.present(book)
            }
        } label: {
            Label(
                (entry.book?.currentPosition ?? 0) > 0
                    ? NSLocalizedString("Resume", comment: "Resume button")
                    : NSLocalizedString("Start", comment: "Book page: play an audiobook never listened to"),
                systemImage: "play.fill"
            )
        }
        .buttonStyle(.capsule(height: 52))
        .disabled(isOpening)
        .accessibilityIdentifier(AccessibilityIdentifiers.Librarian.startButton)

        // The one in the player has nothing to wait for.
        if entry.book == nil || audio.currentAudiobook?.id != entry.book?.id {
            let isQueued = entry.book.map(queue.contains) ?? false
            Button {
                open(entry) { book in
                    if isQueued { queue.remove(book) } else { queue.prepend(book) }
                }
            } label: {
                HStack(spacing: 12) {
                    Text(PlayQueue.addTitle)
                    .scaledFont(15.5, weight: .semibold)
                    .multilineTextAlignment(.leading)
                    .lineLimit(2)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    Image(systemName: isQueued ? "checkmark" : "plus")
                        .scaledSymbol(17, weight: .bold)
                        .foregroundStyle(isQueued ? AnyShapeStyle(Color.okGreen) : AnyShapeStyle(.tint))
                        .accessibilityHidden(true)
                }
                .frame(minHeight: 52)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .disabled(isOpening)
            .accessibilityAddTraits(isQueued ? .isSelected : [])
            .accessibilityIdentifier(AccessibilityIdentifiers.Librarian.listenAfterButton)
        }
    }

    private func addButton(_ book: WantedBook) -> some View {
        Button(NSLocalizedString("Add to Want to Read", comment: "Keep a book the listener does not have")) {
            withHapticFeedback(.medium) { wanted.add(book) }
        }
        .buttonStyle(.capsule(height: 52))
        .accessibilityIdentifier(AccessibilityIdentifiers.Librarian.wantToReadButton)
    }

    private func inWantToRead(_ book: WantedBook) -> some View {
        HStack(spacing: 13) {
            Image(systemName: "checkmark").scaledSymbol(15, weight: .bold).foregroundStyle(Color.okGreen).accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(NSLocalizedString("In Want to Read", comment: "A book the listener does not have was kept")).scaledFont(15.5, weight: .semibold)
                Text(HardcoverService.shared.isLinked
                    ? NSLocalizedString("On your Hardcover too", comment: "Under In Want to Read: also on the shelf of the account")
                    : NSLocalizedString("Kept on this device", comment: "Under In Want to Read: not shared with anything"))
                    .scaledFont(13)
                    .foregroundStyle(Color.quietText)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            Button {
                withHapticFeedback { wanted.remove(book.id) }
            } label: {
                Text(NSLocalizedString("Undo", comment: "Up Next: put back what was just taken out"))
                    .scaledFont(15, weight: .semibold)
                    .accentText()
                    .frame(minHeight: 52)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
        }
        .padding(.horizontal, 18)
        .frame(minHeight: 58)
        .background(.primary.opacity(0.1), in: .rect(cornerRadius: 29, style: .continuous))
    }

    /// A server's audiobook joins the Library first.
    private func open(_ entry: LibraryEntry, then action: @escaping (AudiobookModel) -> Void) {
        withHapticFeedback(.medium) {}
        Task {
            isOpening = true
            defer { isOpening = false }
            if let book = await entry.joined() { action(book) }
        }
    }
}

struct LibrarianOfferCover: View {
    let offer: LibrarianConversation.Offer
    let size: CGFloat
    let cornerRadius: CGFloat

    var body: some View {
        Group {
            switch offer.book {
            case .owned(let book):
                if let entry = LibraryEntry.entry(of: book) {
                    EntryCoverView(entry: entry, size: size, cornerRadius: cornerRadius)
                } else {
                    placeholder
                }
            case .elsewhere(let book):
                WantedCoverView(book: book, size: size, cornerRadius: cornerRadius)
            case .collection(let collection):
                if let series = AudiobookShelfCatalog.shared.group(collection.id) {
                    // Fanned within the square.
                    CollectionCovers(sources: series.coverSources)
                } else {
                    placeholder
                }
            }
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }

    private var placeholder: some View {
        CoverPlaceholder(title: offer.title, author: offer.author, tint: .fallback, side: size)
            .clipShape(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
    }
}

extension LibrarianConversation.Offer {
    var tag: String {
        switch book {
        case .owned: NSLocalizedString("Already Yours", comment: "The Librarian: over an offered book the listener has")
        case .elsewhere: NSLocalizedString("New", comment: "The Librarian: over an offered book the listener does not have")
        case .collection: NSLocalizedString("Collection · server", comment: "Collections screen row: a server collection")
        }
    }
}
