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
                .buttonStyle(.text)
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
                    .accessibilityHidden(true)
                    .modifier(RowCoverEntry(entry: entry))
                    .coverPlace(.row(group.id), of: .book(book), cornerRadius: 11)
            } trailing: {
                if book.isFinished {
                    Image(systemName: "checkmark")
                        .scaledSymbol(14, weight: .bold)
                        .foregroundStyle(Color.okGreen)
                        .accessibilityHidden(true)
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
        .modifier(ReorderedByDrag(id: book.id, isOn: isManual) { id in
            guard let dragged = group.books.first(where: { $0.id == id }) else { return false }
            withHapticFeedback { manager.move(dragged, before: book, in: collection) }
            return true
        })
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

/// A row that can be dragged, and that shows over it the place another would take.
private struct ReorderedByDrag: ViewModifier {
    let id: UUID
    let isOn: Bool
    /// Whether the one dropped could be moved before this one.
    let onDrop: (UUID) -> Bool
    @State private var isTargeted = false

    func body(content: Content) -> some View {
        if isOn {
            content
                .overlay(alignment: .top) {
                    if isTargeted { Capsule().fill(.tint).frame(height: 3).accessibilityHidden(true) }
                }
                .draggable(id.uuidString)
                .dropDestination(for: String.self) { items, _ in
                    guard let dropped = items.first.flatMap(UUID.init(uuidString:)) else { return false }
                    return onDrop(dropped)
                } isTargeted: { isTargeted = $0 }
        } else {
            content
        }
    }
}
