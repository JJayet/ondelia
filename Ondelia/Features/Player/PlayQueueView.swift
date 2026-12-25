import LibraryModels
import SwiftUI

/// What plays after the current book, in order: the collection's next volume when one chains,
/// then Up Next. Rows can be dragged into a new order or swiped away; tapping one starts it now.
struct PlayQueueView: View {
    /// The book a collection names as next, if any. Shown first and not reorderable: its place
    /// is decided by the collection, not the queue. A server series can name one that has not
    /// joined the Library; playing it streams it, which makes it join.
    let chained: LibraryEntry?
    let onPlay: (AudiobookModel) -> Void

    private let queue = PlayQueue.shared
    private let library = AudiobookManager.shared
    @State private var editMode = EditMode.inactive
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        let queued = queue.books(in: library.audiobooks).filter { $0.id != chained?.book?.id }
        VStack(spacing: 0) {
            SheetHeader(
                subtitle: subtitle(queued), closeIdentifier: AccessibilityIdentifiers.Player.upNextCloseButton
            ) {
                Text(NSLocalizedString("Up Next", comment: "Section title for the play queue"))
                    .scaledFont(20, weight: .bold)
                    .accessibilityAddTraits(.isHeader)
            }
            if chained == nil, queued.isEmpty {
                ContentUnavailableView(
                    NSLocalizedString("Nothing queued", comment: "Play queue: empty state"),
                    systemImage: "text.line.first.and.arrowtriangle.forward"
                )
                .frame(maxHeight: .infinity)
            } else {
                list(queued)
                // Leaving the last two to one while editing keeps the way out.
                if queued.count > 1 || editMode.isEditing { footer }
            }
        }
        .listSheet()
    }

    /// "3 books · 21h 4m left".
    private func subtitle(_ queued: [AudiobookModel]) -> String? {
        let entries = (chained.map { [$0] } ?? []) + queued.map(LibraryEntry.book)
        guard !entries.isEmpty else { return nil }
        let count = String(
            format: NSLocalizedString("%d books", comment: "Number of books in a collection"), entries.count
        )
        let left: TimeInterval = entries.reduce(0) { $0 + listeningTime($1) }
        return count + " · " + left.timeLeftInline
    }

    /// What is left to hear of it, or all of it when it was queued to be heard again.
    private func listeningTime(_ entry: LibraryEntry) -> TimeInterval {
        guard let book = entry.book, !book.isFinished else { return entry.duration }
        return book.timeLeft
    }

    private func list(_ queued: [AudiobookModel]) -> some View {
        List {
            if let chained {
                row(chained, above: NSLocalizedString("From the collection", comment: "Play queue: book a collection plays next"))
            }
            ForEach(queued, id: \.id) { row(.book($0)) }
                .onMove { queue.move(queued, fromOffsets: $0, toOffset: $1) }
                .onDelete { offsets in
                    for book in offsets.map({ queued[$0] }) { queue.remove(book) }
                }
        }
        .listStyle(.plain)
        .scrollContentBackground(.hidden)
        .environment(\.editMode, $editMode)
    }

    private func row(_ entry: LibraryEntry, above: String? = nil) -> some View {
        Button {
            withHapticFeedback {
                switch entry {
                case .book(let book): onPlay(book)
                case .server(let item): AudiobookShelfService.shared.join(item) { onPlay($0) }
                }
                dismiss()
            }
        } label: {
            HStack(spacing: 14) {
                switch entry {
                case .book(let book): CoverArtView(audiobook: book, size: 48, cornerRadius: 10, shadowOpacity: 0.3)
                case .server(let item): AudiobookShelfCover(item: item.id, title: item.title, size: 48, cornerRadius: 10)
                }
                VStack(alignment: .leading, spacing: 3) {
                    if let above {
                        Text(above).scaledFont(12.5).foregroundStyle(.secondary)
                    }
                    Text(entry.title.isEmpty ? AudiobookModel.unknownTitle : entry.title)
                        .scaledFont(15.5, weight: .semibold)
                    Text(entry.author.isEmpty ? AudiobookModel.unknownAuthor : entry.author)
                        .scaledFont(13)
                        .foregroundStyle(.secondary)
                }
                .lineLimit(1)
                .frame(maxWidth: .infinity, alignment: .leading)
                // At the edge, as the length of a chapter is: a long author would push it out.
                Text(listeningTime(entry).hoursMinutesFormatted)
                    .scaledFont(13)
                    .monospacedDigit()
                    .foregroundStyle(.secondary)
                    .fixedSize()
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .listSheetRow()
    }

    private var footer: some View {
        HStack {
            Button {
                withHapticFeedback {
                    withAnimation { editMode = editMode.isEditing ? .inactive : .active }
                }
            } label: {
                Group {
                    if editMode.isEditing {
                        Label(NSLocalizedString("Done", comment: "Done button"), systemImage: "checkmark")
                    } else {
                        Label(
                            NSLocalizedString("Reorder", comment: "Up Next: move or remove audiobooks"),
                            systemImage: "arrow.up.arrow.down"
                        )
                    }
                }
                .frame(minHeight: 44)
                .contentShape(Rectangle())
            }
            Spacer()
        }
        .buttonStyle(.plain)
        .scaledFont(15, weight: .semibold)
        .accentText()
        .padding(.horizontal, 24)
        .padding(.vertical, 8)
        .overlay(alignment: .top) { SheetHairline() }
    }
}
