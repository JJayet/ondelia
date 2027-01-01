import AudiobookShelfClient
import LibraryModels
import SwiftUI

/// A volume Hardcover lists that the shelf does not hold, dimmed, with the way to want it.
struct MissingVolumeRow: View {
    let volume: SeriesVolume
    let author: String?
    let entry: RowEntry

    var body: some View {
        let wanted = WantedBooks.shared.wanted(book.identity)
        CollectionLine(
            title: volume.title,
            status: wanted == nil
                ? NSLocalizedString("Not in your library", comment: "Series volume the reader does not own")
                : NSLocalizedString("In “Want to Read”", comment: "Series volume the reader wants"),
            entry: entry
        ) {
            AsyncImage(url: volume.artworkURL) { image in
                image.resizable().aspectRatio(contentMode: .fill)
            } placeholder: {
                RoundedRectangle(cornerRadius: 11, style: .continuous)
                    .fill(.quaternary)
                    .overlay {
                        Image(systemName: "questionmark")
                            .font(.system(size: 16, weight: .semibold))
                            .foregroundStyle(.tertiary)
                    }
            }
            .accessibilityHidden(true)
            .frame(width: 54, height: 54)
            .clipShape(RoundedRectangle(cornerRadius: 11, style: .continuous))
            .opacity(0.55)
            .modifier(RowCoverEntry(entry: entry))
        } trailing: {
            Button {
                withHapticFeedback {
                    withAnimation(.spring(response: 0.36, dampingFraction: 0.52)) {
                        if let wanted { WantedBooks.shared.remove(wanted.id) } else { WantedBooks.shared.add(book) }
                    }
                }
            } label: {
                Image(systemName: wanted == nil ? "plus" : "checkmark")
                    .font(.system(size: 17, weight: .semibold))
                    .foregroundStyle(wanted == nil ? AnyShapeStyle(.tint) : AnyShapeStyle(Color.okGreen))
                    .contentTransition(.symbolEffect(.replace))
                    .frame(width: 44, height: 44)
                    .contentShape(.rect)
            }
            .buttonStyle(.plain)
            .padding(.trailing, -12)
            .accessibilityLabel(String(
                format: wanted == nil
                    ? NSLocalizedString("Add to Want to Read: %@", comment: "Collection page: want a missing volume")
                    : NSLocalizedString("Remove from Want to Read: %@", comment: "Collection page: no longer want a missing volume"),
                volume.title
            ))
            .accessibilityIdentifier(AccessibilityIdentifiers.Library.wantVolume)
        }
        .foregroundStyle(.primary.opacity(0.72))
    }

    private var book: WantedBook {
        WantedBook(
            title: volume.title, author: author, coverURL: volume.artworkURL, source: .collection, hardcoverID: volume.bookID
        )
    }
}

/// How a row comes in as its page opens, or follows another series.
struct RowEntry {
    var order = 0
    /// Its cover flies there from the collection's tile.
    var isFlying = false
    var enters = false
}

struct RowCoverEntry: ViewModifier {
    let entry: RowEntry

    func body(content: Content) -> some View {
        content.rises(entry.order, by: 40, after: 0.22, when: entry.enters && !entry.isFlying)
    }
}

/// One of a collection's books: its cover, its title, where the listener is in it.
struct CollectionLine<Cover: View, Trailing: View>: View {
    let title: String
    let status: String
    /// Drawn once the book is started.
    var progress: Double = 0
    let entry: RowEntry
    @ViewBuilder let cover: Cover
    @ViewBuilder let trailing: Trailing

    var body: some View {
        RowOrColumn(spacing: 14, columnSpacing: 10) {
            cover
            HStack(spacing: 14) {
                VStack(alignment: .leading, spacing: 3) {
                    Text(title)
                        .scaledFont(16, weight: .semibold)
                        .wrapsWhenLarge(2)
                        .multilineTextAlignment(.leading)
                    Text(status)
                        .scaledFont(13.5)
                        .monospacedDigit()
                        .foregroundStyle(Color.quietText)
                        .wrapsWhenLarge()
                        .multilineTextAlignment(.leading)
                    if progress > 0 { ProgressLine(value: progress, height: 4).padding(.top, 4) }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                trailing
            }
            .rises(entry.order + 4, after: 0.09, when: entry.enters)
        }
        .padding(.vertical, 9)
        .frame(minHeight: 74)
        .overlay(alignment: .bottom) { RowHairline() }
        .contentShape(Rectangle())
    }
}

/// A server book that has not joined the Library, among those that have. Tapping it streams it,
/// which makes it join, or downloads it, as `TapAction` says; a long press offers the other.
struct CollectionServerRow: View {
    let item: AudiobookShelfAPI.Item
    let collection: UUID
    let entry: RowEntry

    @Environment(\.audiobookShelfPlay) private var play
    private let service = AudiobookShelfService.shared

    var body: some View {
        Button {
            withHapticFeedback { service.open(item, local: service.libraryBooks[item.id], with: play?.run) }
        } label: {
            CollectionLine(
                title: item.title.isEmpty ? AudiobookModel.unknownTitle : item.title,
                status: (item.media.duration ?? 0).hoursMinutesFormatted,
                entry: entry
            ) {
                AudiobookShelfCover(item: item.id, title: item.title, size: 54, cornerRadius: 11)
                    .accessibilityHidden(true)
                    .overlay { transferOverlay }
                    .modifier(RowCoverEntry(entry: entry))
                    .coverPlace(.row(collection), of: .server(item.id), cornerRadius: 11)
            } trailing: {
                if service.preparingStreams.contains(item.id) {
                    ProgressView()
                } else {
                    Image(systemName: "icloud")
                        .scaledSymbol(13, weight: .semibold)
                        .foregroundStyle(Color.quietText)
                        .accessibilityLabel(NSLocalizedString("On the server", comment: "Server audiobook not in the Library"))
                }
            }
        }
        .buttonStyle(.plain)
        .contextMenu { AudiobookShelfItemMenu(item: item, isOnDevice: false, joined: false) }
    }

    @ViewBuilder private var transferOverlay: some View {
        if let progress = service.downloads[item.id] {
            AudiobookShelfTransferOverlay(fraction: progress.fraction)
        } else if service.importing.contains(item.id) {
            AudiobookShelfTransferOverlay(fraction: nil)
        }
    }
}
