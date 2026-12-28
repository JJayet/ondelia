import AudiobookShelfClient
import LibraryModels
import SwiftUI

// MARK: - The books
extension CollectionDetailContent {
    var booksSection: some View {
        let parts = group.parts(showMissing: showMissing)
        let flying = Set(group.coverSources.map(\.id))
        let changed = firstSeries != nil && firstSeries != group.seriesID
        // Lazy: a series of twenty is as quick to open as one of three.
        return LazyVStack(spacing: 0) {
            ForEach(Array(parts.main.enumerated()), id: \.element.id) { index, volume in
                row(volume, entry: RowEntry(order: index, isFlying: flying.contains(volume.id), enters: arrives || changed))
            }
            if !parts.side.isEmpty { sideStories(parts.side).rises(min(parts.main.count, 9), after: 0.22, when: arrives || changed) }
        }
        .id(group.seriesID)
    }

    /// What Hardcover lists around the series: those in the library, then a couple of the others until the
    /// listener wants them all.
    private func sideStories(_ volumes: [CollectionGroup.Volume]) -> some View {
        let (held, missing) = (volumes.filter { !$0.isMissing }, volumes.filter(\.isMissing))
        let shown = showsAllSide || volumes.count <= 3 ? volumes : Array((held + missing).prefix(max(held.count, 2)))
        return VStack(spacing: 0) {
            Text(NSLocalizedString("Side Stories", comment: "Collection page: novellas, prequels and guides around a series"))
                .scaledFont(18, weight: .bold)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.top, 24)
                .padding(.bottom, 4)
                .accessibilityAddTraits(.isHeader)
                .accessibilityIdentifier(AccessibilityIdentifiers.Library.sideStories)
            ForEach(shown) { row($0, entry: RowEntry()) }
            if shown.count < volumes.count {
                Button(String(format: NSLocalizedString("And %d more", comment: "Collection page: show the other side stories"), volumes.count - shown.count)) {
                    withHapticFeedback { withAnimation(.snappy) { showsAllSide = true } }
                }
                .scaledFont(14.5, weight: .semibold)
                .accentText()
                .buttonStyle(.plain)
                .frame(minHeight: 44)
                .padding(.top, 6)
            }
        }
    }

    @ViewBuilder
    private func row(_ volume: CollectionGroup.Volume, entry: RowEntry) -> some View {
        switch volume {
        case .owned(let book, _): bookRow(book, entry: entry)
        case .missing(let listing): MissingVolumeRow(volume: listing, author: group.author, entry: entry)
        case .server(let item, _): CollectionServerRow(item: item, collection: group.id, entry: entry)
        }
    }

    private var isManual: Bool { collection.sort == .manual }

    @ViewBuilder
    private func bookRow(_ book: AudiobookModel, entry: RowEntry) -> some View {
        let index = group.books.firstIndex { $0.id == book.id } ?? 0
        let isStarted = book.currentPosition > 0 && !book.isFinished
        Button {
            withHapticFeedback { onSelectBook(book) }
        } label: {
            CollectionLine(
                title: book.title ?? AudiobookModel.unknownTitle,
                status: status(book),
                progress: isStarted ? book.latestProgress : 0,
                entry: entry
            ) {
                CoverArtView(audiobook: book, size: 54, cornerRadius: 11, shadowOpacity: 0)
                    .modifier(RowCoverEntry(entry: entry))
                    .coverPlace(.row(group.id), of: .book(book), cornerRadius: 11)
            } trailing: {
                if book.isFinished {
                    Image(systemName: "checkmark")
                        .font(.system(size: 14, weight: .bold))
                        .foregroundStyle(Color.okGreen)
                }
                RowChevron()
            }
        }
        .buttonStyle(.plain)
        .contextMenu {
            BookActionsMenu(audiobook: book, actions: bookActions)
            Divider()
            // Reachable without a drag, and the only way with VoiceOver. Picking one on a sorted
            // collection switches it to manual order.
            Button { withHapticFeedback { manager.move(book, by: -1, in: collection) } } label: {
                Label(NSLocalizedString("Move Up", comment: "Move a book one step up in a collection"), systemImage: "arrow.up")
            }
            .disabled(isManual && index == 0)
            Button { withHapticFeedback { manager.move(book, by: 1, in: collection) } } label: {
                Label(NSLocalizedString("Move Down", comment: "Move a book one step down in a collection"), systemImage: "arrow.down")
            }
            .disabled(isManual && index == group.books.count - 1)
            // Series membership is Hardcover's call; only a hand-made collection lets go of a book.
            if !group.isSeries {
                Button { manager.remove(book, from: collection) } label: {
                    Label(NSLocalizedString("Remove from Collection", comment: "Take a book out of a collection"), systemImage: "minus.circle")
                }
            }
        }
        // Drag to reorder, in manual order only: a sorted list would snap straight back.
        .draggable(book.id.uuidString)
        .dropDestination(for: String.self) { items, _ in
            guard isManual, let id = items.first.flatMap(UUID.init),
                  let dragged = group.books.first(where: { $0.id == id }) else { return false }
            withHapticFeedback { manager.move(dragged, before: book, in: collection) }
            return true
        }
        .accessibilityIdentifier(AccessibilityIdentifiers.Library.audiobookCell)
    }

    /// "10h 6m left" once started, "11h 24m" before, "Completed · 11h 24m" after, or "Not on this
    /// device" when there is nothing to play.
    private func status(_ book: AudiobookModel) -> String {
        let duration = book.duration.hoursMinutesFormatted
        if book.isFinished {
            return String(format: NSLocalizedString("Completed · %@", comment: "Finished book with its duration"), duration)
        }
        guard manager.isOnDevice(book) || AudiobookShelfService.shared.canStream(book) else {
            return NSLocalizedString("Not on this device", comment: "Missing audio badge")
        }
        return book.currentPosition > 0 ? book.timeLeft.timeLeftLabel : duration
    }
}

/// A volume Hardcover lists that the shelf does not hold, dimmed, with the way to want it.
private struct MissingVolumeRow: View {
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

private struct RowCoverEntry: ViewModifier {
    let entry: RowEntry

    func body(content: Content) -> some View {
        content.rises(entry.order, by: 40, after: 0.22, when: entry.enters && !entry.isFlying)
    }
}

/// One of a collection's books: its cover, its title, where the listener is in it.
private struct CollectionLine<Cover: View, Trailing: View>: View {
    let title: String
    let status: String
    /// Drawn once the book is started.
    var progress: Double = 0
    let entry: RowEntry
    @ViewBuilder let cover: Cover
    @ViewBuilder let trailing: Trailing

    var body: some View {
        HStack(spacing: 14) {
            cover
            HStack(spacing: 14) {
                VStack(alignment: .leading, spacing: 3) {
                    Text(title)
                        .scaledFont(16, weight: .semibold)
                        .lineLimit(2)
                        .multilineTextAlignment(.leading)
                    Text(status)
                        .scaledFont(13.5)
                        .monospacedDigit()
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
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
private struct CollectionServerRow: View {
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
                    .overlay { transferOverlay }
                    .modifier(RowCoverEntry(entry: entry))
                    .coverPlace(.row(collection), of: .server(item.id), cornerRadius: 11)
            } trailing: {
                if service.preparingStreams.contains(item.id) {
                    ProgressView()
                } else {
                    Image(systemName: "icloud")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(.secondary)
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
