import LibraryModels
import SwiftUI

/// The news that a wanted book came: presented when it is the one, asked about when it might be.
/// Nothing at all the rest of the time.
struct WantedArrivalView: View {
    /// Around the card, and gone with it.
    var insets = EdgeInsets()
    /// The one shown when its answer was given, for as long as this screen is up.
    @State private var note: Note?
    @State private var isOpening = false
    private let wanted = WantedBooks.shared
    private let audio = GlobalAudioManager.shared
    @Environment(\.playerRouter) private var playerRouter
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private enum Note {
        /// `after` the one playing, if any.
        case queued(WantedArrival, AudiobookModel, after: String?, from: PlayQueue.Place)
        case declined(WantedArrival)
    }

    var body: some View {
        // A container, for `onDisappear` to mean the screen and not one card giving way to another.
        VStack(spacing: 0) {
            if let note {
                noteCard(note).padding(insets)
            } else if let (arrival, entry) = current {
                card(arrival, entry).padding(insets)
            }
        }
        .onDisappear { note = nil }
        // Out of the list, when that is what is under it.
        .onChange(of: current?.0.id) { _, id in
            guard let id, let (_, entry) = current else { return }
            CoverFlights.shared.fly(
                from: CoverSpot(spot: .wanted, cover: id.uuidString), to: CoverSpot(spot: .arrival, cover: entry.cover.id),
                along: Self.path(arc: CGSize(width: 0, height: -34), lean: -4), drops: true
            )
        }
    }

    private static func path(arc: CGSize, lean: Double = 0) -> CoverFlights.Path {
        CoverFlights.Path(spring: Spring(response: 0.46, dampingRatio: 0.84), arc: arc, lean: lean, swell: 0.1)
    }

    /// The first whose audiobook is here: iCloud can bring the news before the audiobook.
    private var current: (WantedArrival, LibraryEntry)? {
        for arrival in wanted.arrivals {
            if let entry = entry(of: arrival) { return (arrival, entry) }
        }
        return nil
    }

    private func entry(of arrival: WantedArrival) -> LibraryEntry? {
        switch arrival.place {
        case .library(let id): .inLibrary(id)
        case .server(let id): .onServer(id)
        }
    }

    // MARK: - Cards

    private func card(_ arrival: WantedArrival, _ entry: LibraryEntry) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            RowOrColumn(spacing: 14, columnSpacing: 10) {
                EntryCoverView(entry: entry, size: 72, cornerRadius: 11)
                    .accessibilityHidden(true)
                    .coverPlace(.arrival, of: entry.cover, cornerRadius: 11, pops: 1.16)
                VStack(alignment: .leading, spacing: 3) {
                    Text(arrival.isSure
                        ? NSLocalizedString("The book you wanted is here", comment: "Library: a book of Want to Read came")
                        : NSLocalizedString("Just arrived", comment: "Library: an audiobook that may be a wanted one"))
                        .scaledFont(13, weight: .semibold)
                        .accentText()
                        .rises(by: 14, after: 0.11)
                    Text(entry.title).scaledFont(18, weight: .bold).wrapsWhenLarge(3).rises(by: 14, after: 0.14)
                    Text([entry.author, entry.duration.hoursMinutesFormatted].filter { !$0.isEmpty }.joined(separator: " · "))
                        .scaledFont(13)
                        .foregroundStyle(Color.quietText)
                        .wrapsWhenLarge()
                        .rises(by: 14, after: 0.165)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .padding(.trailing, arrival.isSure ? 32 : 0)
            .accessibilityElement(children: .combine)

            if arrival.isSure { news(arrival, entry) } else { doubt(arrival, entry) }
        }
        .padding(16)
        .card(cornerRadius: 24)
        .overlay(alignment: .topTrailing) {
            if arrival.isSure { laterButton(arrival, entry) }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier(AccessibilityIdentifiers.WantToRead.arrivalCard)
    }

    @ViewBuilder
    private func news(_ arrival: WantedArrival, _ entry: LibraryEntry) -> some View {
        Text([arrival.wanted.origin + ".", arrival.wanted.reason].compactMap { $0 }.joined(separator: " "))
            .scaledFont(14.5)
            .rises(by: 14, after: 0.2)
        RowOrColumn(spacing: 8) {
            Button {
                open(arrival, entry) { book in
                    audio.loadAudiobook(book)
                    audio.startPlaybackAfterOpeningBook()
                    playerRouter?.present(book)
                }
            } label: {
                Label(NSLocalizedString("Start", comment: "Book page: play an audiobook never listened to"), systemImage: "play.fill")
            }
            .buttonStyle(.capsule(height: 46))
            .accessibilityIdentifier(AccessibilityIdentifiers.WantToRead.startButton)

            if entry.book == nil || audio.currentAudiobook?.id != entry.book?.id {
                Button {
                    open(arrival, entry) { book in
                        // It may have been waiting further down.
                        let place = PlayQueue.shared.place(of: book)
                        PlayQueue.shared.prepend(book)
                        CoverFlights.shared.fly(
                            from: CoverSpot(spot: .arrival, cover: entry.cover.id),
                            to: CoverSpot(spot: .upNext, cover: book.id.uuidString),
                            along: Self.path(arc: CGSize(width: 0, height: 10), lean: 6)
                        )
                        let current = audio.bookUnderway.map { $0.title ?? AudiobookModel.unknownTitle }
                        show(.queued(arrival, book, after: current, from: place))
                    }
                } label: {
                    if audio.bookUnderway == nil {
                        Label(NSLocalizedString("Up Next", comment: "Section title for the play queue"), systemImage: "plus")
                    } else {
                        Text(NSLocalizedString("Listen After", comment: "A book that came: play it after the current one"))
                    }
                }
                .buttonStyle(.capsule(.quiet, height: 46))
                .accessibilityIdentifier(AccessibilityIdentifiers.WantToRead.listenAfterButton)
            }
        }
        .frame(maxWidth: 420)
        .disabled(isOpening)
        .rises(by: 14, after: 0.235)
    }

    @ViewBuilder
    private func doubt(_ arrival: WantedArrival, _ entry: LibraryEntry) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(NSLocalizedString("Is this the one you wanted?", comment: "Library: an audiobook that may be a wanted one"))
                .scaledFont(17, weight: .bold)
            Text(hint(arrival, entry)).scaledFont(14.5)
        }
        RowOrColumn(spacing: 8) {
            Button(NSLocalizedString("Yes, That’s It", comment: "The audiobook that came is the one the listener wanted")) {
                withHapticFeedback(.medium) { animated { wanted.confirm(arrival) } }
            }
            .buttonStyle(.capsule(height: 46))
            .accessibilityIdentifier(AccessibilityIdentifiers.WantToRead.confirmButton)
            Button(NSLocalizedString("No, Another One", comment: "The audiobook that came is not the one the listener wanted")) {
                withHapticFeedback {
                    wanted.decline(arrival)
                    show(.declined(arrival))
                }
            }
            .buttonStyle(.capsule(.quiet, height: 46))
            .accessibilityIdentifier(AccessibilityIdentifiers.WantToRead.declineButton)
        }
        .frame(maxWidth: 420)
    }

    /// What the two have in common, and nothing that was not checked.
    private func hint(_ arrival: WantedArrival, _ entry: LibraryEntry) -> String {
        let found = BookIdentity(title: entry.title, author: entry.author, duration: entry.duration)
        let format = if BookLikeness(arrival.wanted.identity, found) == .maybe(.length) {
            NSLocalizedString(
                "You wanted “%@”. This one is by the same author and about as long.",
                comment: "Library: why an audiobook may be a wanted one, perhaps under a translated title"
            )
        } else {
            NSLocalizedString("You wanted “%@”. The titles look alike.", comment: "Library: why an audiobook may be a wanted one")
        }
        return String(format: format, arrival.wanted.title)
    }

    private func laterButton(_ arrival: WantedArrival, _ entry: LibraryEntry) -> some View {
        Button {
            withHapticFeedback { animated { wanted.dismiss(arrival, as: entry.book) } }
        } label: {
            Image(systemName: "xmark")
                .font(.system(size: 13, weight: .bold))
                .frame(width: 44, height: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .padding(4)
        .accessibilityLabel(NSLocalizedString("Later", comment: "Onboarding: leave without books"))
        .accessibilityIdentifier(AccessibilityIdentifiers.WantToRead.laterButton)
    }

    private func noteCard(_ note: Note) -> some View {
        let text = switch note {
        case .queued(_, let book, nil, _):
            String(
                format: NSLocalizedString("%@ is in “Up Next”", comment: "A book that came was put first in Up Next, with none playing"),
                book.title ?? AudiobookModel.unknownTitle
            )
        case .queued(_, let book, let current?, _):
            String(
                format: NSLocalizedString("%1$@ will follow %2$@", comment: "A book that came was put first in Up Next, after the current one"),
                book.title ?? AudiobookModel.unknownTitle, current
            )
        case .declined(let arrival):
            String(
                format: NSLocalizedString("%@ stays in Want to Read", comment: "The audiobook that came was not the wanted one"),
                arrival.wanted.title
            )
        }
        return RowOrColumn(spacing: 12, columnSpacing: 0) {
            HStack(spacing: 12) {
                if case .queued = note {
                    Image(systemName: "checkmark").scaledSymbol(14, weight: .bold).foregroundStyle(.tint).accessibilityHidden(true)
                }
                Text(text)
                    .scaledFont(15, weight: .medium)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            Button(NSLocalizedString("Undo", comment: "Up Next: put back what was just taken out")) {
                withHapticFeedback { undo(note) }
            }
            .buttonStyle(.text)
            .scaledFont(15, weight: .semibold)
            .accentText()
            .accessibilityIdentifier(AccessibilityIdentifiers.WantToRead.undoButton)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 7)
        .card(cornerRadius: 20)
    }

    // MARK: - Actions

    /// Hands over the Library's audiobook; a server's joins first. Then the news has been seen.
    private func open(_ arrival: WantedArrival, _ entry: LibraryEntry, then action: @escaping (AudiobookModel) -> Void) {
        withHapticFeedback(.medium) {}
        Task {
            isOpening = true
            defer { isOpening = false }
            guard let book = await entry.joined() else { return }
            action(book)
            animated { wanted.dismiss(arrival, as: book) }
        }
    }

    private func show(_ note: Note) { animated { self.note = note } }

    private func undo(_ note: Note) {
        animated {
            switch note {
            case .queued(let arrival, let book, _, let place):
                if let entry = entry(of: arrival) {
                    CoverFlights.shared.fly(
                        from: CoverSpot(spot: .upNext, cover: book.id.uuidString),
                        to: CoverSpot(spot: .arrival, cover: entry.cover.id), along: Self.path(arc: .zero)
                    )
                }
                PlayQueue.shared.putBack(book, at: place)
                wanted.restore(arrival)
            case .declined(let arrival):
                wanted.undoDecline(arrival)
            }
            self.note = nil
        }
    }

    private func animated(_ change: () -> Void) {
        withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.25), change)
    }
}
