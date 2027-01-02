import AudiobookShelfClient
import SwiftUI

/// Under an offered audiobook: the server's series and collections that hold it.
struct LibrarianCollectionsView: View {
    let book: ShelfBook

    var body: some View {
        let groups = AudiobookShelfCatalog.shared.groups(holding: book).prefix(3)
        if !groups.isEmpty {
            VStack(alignment: .leading, spacing: 0) {
                Text(groups.count == 1
                    ? NSLocalizedString("Part of this collection, which you might also like", comment: "The Librarian: over the server collection that holds the offered book")
                    : NSLocalizedString("Part of these collections, which you might also like", comment: "The Librarian: over the server collections that hold the offered book"))
                    .scaledFont(13.5)
                    .foregroundStyle(Color.quietText)
                    .padding(.bottom, 4)
                    .accessibilityAddTraits(.isHeader)
                ForEach(groups) { LibrarianCollectionRow(series: $0) }
            }
            .padding(.top, 18)
        }
    }
}

extension EnvironmentValues {
    /// The server collection opened over the Librarian. State, not a value link, as in `CollectionsView`: its page
    /// would land under the Librarian's.
    @Entry var openedServerSeries: Binding<AudiobookShelfAPI.Series?> = .constant(nil)
}

/// One of them: a tap opens its page, where it can be added to the Collections.
struct LibrarianCollectionRow: View {
    let series: AudiobookShelfAPI.Series
    @Environment(\.openedServerSeries) private var opened

    var body: some View {
        Button {
            withHapticFeedback { opened.wrappedValue = series }
        } label: {
            HStack(spacing: 14) {
                CollectionStack(sources: series.coverSources, size: 44)
                VStack(alignment: .leading, spacing: 2) {
                    Text(series.name).scaledFont(15.5, weight: .semibold).lineLimit(2)
                    Text(series.facts).scaledFont(13).foregroundStyle(Color.quietText).lineLimit(2)
                }
                .multilineTextAlignment(.leading)
                .frame(maxWidth: .infinity, alignment: .leading)
                RowChevron()
            }
            .frame(minHeight: 60)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier(AccessibilityIdentifiers.Librarian.collectionRow)
    }
}

/// What can be done with a collection offered whole.
struct LibrarianCollectionActions: View {
    let series: AudiobookShelfAPI.Series
    @State private var isOpening = false
    @Environment(\.playerRouter) private var playerRouter
    @Environment(\.openedServerSeries) private var opened
    private let audio = GlobalAudioManager.shared
    private let queue = PlayQueue.shared

    var body: some View {
        if let first = series.toHear.first {
            Button {
                withHapticFeedback(.medium) {}
                Task {
                    isOpening = true
                    defer { isOpening = false }
                    guard let book = await first.joined() else { return }
                    audio.loadAudiobook(book)
                    audio.startPlaybackAfterOpeningBook()
                    playerRouter?.present(book)
                }
            } label: {
                Label(NSLocalizedString("Play the First", comment: "Server series: play its first book"), systemImage: "play.fill")
            }
            .buttonStyle(.capsule(height: 52))
            .disabled(isOpening)
            .accessibilityIdentifier(AccessibilityIdentifiers.Librarian.startButton)

            let isQueued = queue.holds(AudiobookShelfCatalog.collectionID(for: series))
            Button {
                withHapticFeedback(.medium) { series.addToUpNext() }
            } label: {
                row(NSLocalizedString("Listen in a Row", comment: "Collection page: put its remaining books in Up Next")) {
                    Image(systemName: isQueued ? "checkmark" : "plus")
                        .scaledSymbol(17, weight: .bold)
                        .foregroundStyle(isQueued ? AnyShapeStyle(Color.okGreen) : AnyShapeStyle(.tint))
                        .accessibilityHidden(true)
                }
            }
            .buttonStyle(.plain)
            .disabled(isQueued)
            .accessibilityAddTraits(isQueued ? .isSelected : [])
        }
        Button {
            withHapticFeedback { opened.wrappedValue = series }
        } label: {
            row(NSLocalizedString("See Its Books", comment: "The Librarian: open the collection it offers")) { RowChevron() }
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier(AccessibilityIdentifiers.Librarian.collectionRow)
    }

    private func row(_ title: String, @ViewBuilder mark: () -> some View) -> some View {
        HStack(spacing: 12) {
            Text(title).scaledFont(15.5, weight: .semibold).frame(maxWidth: .infinity, alignment: .leading)
            mark()
        }
        .frame(minHeight: 52)
        .contentShape(Rectangle())
    }
}

extension AudiobookShelfAPI.Series {
    /// "3 books · 43h 53m".
    var facts: String {
        let books = books ?? []
        let count = String(format: NSLocalizedString("%d books", comment: "Number of books in a collection"), books.count)
        let duration = books.reduce(0) { $0 + ($1.media.duration ?? 0) }
        return duration > 0 ? count + " · " + duration.hoursMinutesFormatted : count
    }
}
