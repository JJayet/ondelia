import AudiobookShelfClient
import LibraryModels
import SwiftUI

// MARK: - The books
extension CollectionDetailContent {
    var booksSection: some View {
        VStack(spacing: 0) {
            ForEach(group.volumes(showMissing: showMissing)) { volume in
                switch volume {
                case .owned(let book): bookRow(book)
                case .missing(let listing): missingRow(listing)
                case .server(let item): CollectionServerRow(item: item)
                }
            }
        }
    }

    private var isManual: Bool { collection.sort == .manual }

    @ViewBuilder
    private func bookRow(_ book: AudiobookModel) -> some View {
        let index = group.books.firstIndex { $0.id == book.id } ?? 0
        let isStarted = book.currentPosition > 0 && !book.isFinished
        Button {
            withHapticFeedback { onSelectBook(book) }
        } label: {
            CollectionLine(
                title: book.title ?? AudiobookModel.unknownTitle,
                status: status(book),
                progress: isStarted ? book.latestProgress : 0
            ) {
                CoverArtView(audiobook: book, size: 54, cornerRadius: 11, shadowOpacity: 0)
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

    /// A volume Hardcover lists that the shelf does not hold.
    private func missingRow(_ volume: SeriesVolume) -> some View {
        CollectionLine(
            title: volume.title,
            status: NSLocalizedString("Not in your library", comment: "Series volume the reader does not own")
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
        } trailing: {
            EmptyView()
        }
        .opacity(0.65)
        .accessibilityElement(children: .combine)
    }
}

/// One of a collection's books: its cover, its title, where the listener is in it.
private struct CollectionLine<Cover: View, Trailing: View>: View {
    let title: String
    let status: String
    /// Drawn once the book is started.
    var progress: Double = 0
    @ViewBuilder let cover: Cover
    @ViewBuilder let trailing: Trailing

    var body: some View {
        HStack(spacing: 14) {
            cover
            VStack(alignment: .leading, spacing: 3) {
                Text(title)
                    .scaledFont(15.5, weight: .semibold)
                    .lineLimit(2)
                    .multilineTextAlignment(.leading)
                Text(status)
                    .scaledFont(13.5)
                    .monospacedDigit()
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                if progress > 0 { ProgressLine(value: progress).padding(.top, 4) }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            trailing
        }
        .padding(.vertical, 9)
        .frame(minHeight: 72)
        .overlay(alignment: .bottom) { RowHairline() }
        .contentShape(Rectangle())
    }
}

/// A server book that has not joined the Library, among those that have. Tapping it streams it,
/// which makes it join, or downloads it, as `TapAction` says; a long press offers the other.
private struct CollectionServerRow: View {
    let item: AudiobookShelfAPI.Item

    @Environment(\.audiobookShelfPlay) private var play
    private let service = AudiobookShelfService.shared

    var body: some View {
        Button {
            withHapticFeedback { service.open(item, local: nil, with: play?.run) }
        } label: {
            CollectionLine(
                title: item.title.isEmpty ? AudiobookModel.unknownTitle : item.title,
                status: (item.media.duration ?? 0).hoursMinutesFormatted
            ) {
                AudiobookShelfCover(item: item.id, title: item.title, size: 54, cornerRadius: 11)
                    .overlay { transferOverlay }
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
