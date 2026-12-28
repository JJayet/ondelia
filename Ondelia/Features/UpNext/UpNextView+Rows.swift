import LibraryModels
import SwiftUI

// MARK: - The list
extension UpNextView {
    /// `header` is what one column shows over the rows, and a wider screen beside them.
    func list(
        _ rows: [PlayQueue.Row], chained: LibraryEntry?, showsRemove: Bool = false, @ViewBuilder header: () -> some View
    ) -> some View {
        List {
            Group {
                header()
                if let chained {
                    bookRow(chained, above: NSLocalizedString("From the collection", comment: "Play queue: book a collection plays next"))
                        .listRowInsets(Self.insets)
                }
                if rows.isEmpty, chained == nil {
                    Text(NSLocalizedString(
                        "Up Next is empty. Add a book or a Collection from its page.", comment: "Up Next: empty state"
                    ))
                    .scaledFont(15.5)
                    .foregroundStyle(.secondary)
                    .listRowInsets(Self.insets)
                }
            }
            .moveDisabled(true)
            .listRowBackground(Color.clear)
            .listRowSeparator(.hidden)

            ForEach(Array(rows.enumerated()), id: \.element.id) { index, row in
                Group {
                    switch row {
                    case .book(let book): single(book, row: row, among: rows, showsRemove: showsRemove)
                    case .group(let group, let books): block(group, books: books, row: row, among: rows, showsRemove: showsRemove)
                    }
                }
                .rises(min(index, 12), by: 84, every: 0.04, after: 0.08, when: isEntering)
                .swipeActions(edge: .trailing) {
                    // A Mac's swipe leaves the row pushed aside, and its rows have a button.
                    if !Platform.isMac { removeButton(row) }
                }
            }
            .onMove { queue.move(rows, fromOffsets: $0, toOffset: $1) }
            .listRowSeparator(.hidden)
        }
        .listStyle(.plain)
        .scrollContentBackground(.hidden)
    }

    private static let insets = EdgeInsets(top: 8, leading: 24, bottom: 8, trailing: 24)

    // MARK: Rows

    private func single(
        _ book: AudiobookModel, row: PlayQueue.Row, among rows: [PlayQueue.Row], showsRemove: Bool
    ) -> some View {
        HStack(spacing: 13) {
            bookRow(.book(book)).contextMenu { menu(row, among: rows) }
            if showsRemove { cross(row) }
            handle(row, among: rows)
        }
        .listRowInsets(Self.insets)
        .listRowBackground(Color.clear)
    }

    private func cross(_ row: PlayQueue.Row) -> some View {
        Button { withHapticFeedback { remove(row) } } label: {
            Image(systemName: "xmark")
                .font(.system(size: 13, weight: .bold))
                .foregroundStyle(.secondary)
                .frame(width: 32, height: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Self.removeTitle)
        .accessibilityIdentifier(AccessibilityIdentifiers.Player.upNextRemoveBook)
    }

    /// Says that a row moves. Drawn here rather than the list's own, which come with its edit mode:
    /// in that one, the rows no longer answer to a tap.
    @ViewBuilder
    private func handle(_ row: PlayQueue.Row, among rows: [PlayQueue.Row]) -> some View {
        if rows.count > 1 {
            Image(systemName: "line.3.horizontal")
                .font(.system(size: 17, weight: .medium))
                .foregroundStyle(.secondary)
                .frame(width: 24, height: 44)
                .contentShape(Rectangle())
                .modifier(ArrowKeys { move(row, by: $0, among: rows) })
                .accessibilityHidden(true)
        }
    }

    private func move(_ row: PlayQueue.Row, by step: Int, among rows: [PlayQueue.Row]) {
        guard let index = rows.firstIndex(where: { $0.id == row.id }), rows.indices.contains(index + step) else { return }
        withAnimation { queue.move(rows, fromOffsets: [index], toOffset: step > 0 ? index + 2 : index - 1) }
    }

    /// What a drag and a swipe do, for those who cannot make them.
    @ViewBuilder
    private func menu(_ row: PlayQueue.Row, among rows: [PlayQueue.Row]) -> some View {
        // The sheet's rows do it at a tap.
        if case .book(let book) = row, !isSheet {
            Button { withHapticFeedback(.medium) { play(book) } } label: {
                Label(NSLocalizedString("Listen", comment: "Search: play the result"), systemImage: "play.fill")
            }
        }
        if let index = rows.firstIndex(where: { $0.id == row.id }) {
            if index > 0 {
                Button { move(row, by: -1, among: rows) } label: {
                    Label(NSLocalizedString("Move Up", comment: "Move a book earlier in the play queue"), systemImage: "arrow.up")
                }
            }
            if index < rows.count - 1 {
                Button { move(row, by: 1, among: rows) } label: {
                    Label(NSLocalizedString("Move Down", comment: "Move a book later in the play queue"), systemImage: "arrow.down")
                }
            }
        }
        if case .group(let group, _) = row {
            Button { withAnimation { queue.separate(group) } } label: {
                Label(
                    NSLocalizedString("Separate Books", comment: "Up Next: a collection's books become rows like the others"),
                    systemImage: "rectangle.expand.vertical"
                )
            }
        }
        removeButton(row)
    }

    /// A Collection added whole: its covers, its name and what is left of it. A tap opens its page.
    private func block(
        _ group: PlayQueue.Group, books: [AudiobookModel], row: PlayQueue.Row, among rows: [PlayQueue.Row], showsRemove: Bool
    ) -> some View {
        // Renamed since, it goes by its new name.
        let collection = library.collections.first { $0.id == group.id }
        let left = listeningTime(books.map(LibraryEntry.book)).hoursMinutesFormatted
        return HStack(spacing: 13) {
            Button {
                withHapticFeedback {
                    // Deleted while its books wait, it has no page left: they are shown here.
                    guard let collection else { return withAnimation { queue.separate(group) } }
                    if isSheet { dismiss() }
                    playerRouter?.openPage(of: collection)
                }
            } label: {
                HStack(spacing: 13) {
                    CollectionStack(sources: books.prefix(3).map(CollectionCovers.Source.book), size: 52)
                    labels(title: collection?.name ?? group.name, line: Self.countLabel(books.count) + " · " + left)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .contextMenu { menu(row, among: rows) }
            .accessibilityIdentifier(AccessibilityIdentifiers.Player.upNextGroup)
            if showsRemove { cross(row) }
            handle(row, among: rows)
        }
        .listRowInsets(Self.insets)
        .listRowBackground(Color.clear)
    }

    private func bookRow(
        _ entry: LibraryEntry, above: String? = nil, size: CGFloat = 52
    ) -> some View {
        Button {
            // The list takes a swipe for a tap while the row swiped just before is still leaving.
            guard removedAt.timeIntervalSinceNow < -0.6 else { return }
            withHapticFeedback {
                switch entry {
                case .book(let book): pick(book)
                // Either way it is about an audiobook of the Library, so a tap makes it join.
                case .server(let item): AudiobookShelfService.shared.join(item) { pick($0) }
                }
                if isSheet { dismiss() }
            }
        } label: {
            HStack(spacing: 13) {
                switch entry {
                case .book(let book):
                    CoverArtView(audiobook: book, size: size, cornerRadius: 11, shadowOpacity: 0.3)
                        .coverPlace(.shelf, of: .book(book), cornerRadius: 11)
                case .server(let item): AudiobookShelfCover(item: item.id, title: item.title, size: size, cornerRadius: 11)
                }
                labels(
                    above: above,
                    title: entry.title.isEmpty ? AudiobookModel.unknownTitle : entry.title,
                    line: line(entry)
                )
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private func pick(_ book: AudiobookModel) {
        if let onOpen { onOpen(book) } else { play(book) }
    }

    /// "10h 6m left" once started, "Patrick Radden Keefe · 12h 59m" before.
    private func line(_ entry: LibraryEntry) -> String {
        if let book = entry.book, book.latestPosition > 0, !book.isFinished { return book.timeLeft.timeLeftLabel }
        let time = listeningTime(entry).hoursMinutesFormatted
        return !entry.author.isEmpty ? entry.author + " · " + time : time
    }

    private func labels(above: String? = nil, title: String, line: String) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            if let above {
                Text(above).scaledFont(12.5).foregroundStyle(.secondary)
            }
            Text(title).scaledFont(15.5, weight: .semibold)
            Text(line)
                .scaledFont(13)
                .monospacedDigit()
                .foregroundStyle(.secondary)
        }
        .lineLimit(1)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    // MARK: Taking out

    private static var removeTitle: String {
        NSLocalizedString("Remove from Queue", comment: "Remove from queue button")
    }

    private func removeButton(_ row: PlayQueue.Row) -> some View {
        Button(role: .destructive) { withHapticFeedback { remove(row) } } label: {
            Label(NSLocalizedString("Remove", comment: "Up Next: take an audiobook or a collection out"), systemImage: "minus.circle")
        }
        .tint(.red)
        .accessibilityIdentifier(AccessibilityIdentifiers.Player.upNextRemove)
    }

    private func remove(_ row: PlayQueue.Row) {
        removedAt = .now
        withAnimation { removed = queue.remove(row) }
    }

    /// For a few seconds, over the end of the list: what was taken out, and the way back.
    func undoPill(_ removed: PlayQueue.Removed) -> some View {
        HStack(spacing: 6) {
            Text(removedLabel(removed.row))
                .scaledFont(15, weight: .medium)
                .lineLimit(2)
                .frame(maxWidth: .infinity, alignment: .leading)
            Button {
                withHapticFeedback {
                    withAnimation(reduceMotion ? nil : .spring(response: 0.44, dampingFraction: 0.82)) {
                        queue.putBack(removed)
                        self.removed = nil
                    }
                }
            } label: {
                Text(NSLocalizedString("Undo", comment: "Up Next: put back what was just taken out"))
                    .scaledFont(15, weight: .bold)
                    .padding(.horizontal, 12)
                    .frame(minHeight: 44)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier(AccessibilityIdentifiers.Player.upNextUndo)
        }
        .foregroundStyle(Color(uiColor: .systemBackground))
        .padding(.leading, 18)
        .padding(.trailing, 6)
        .padding(.vertical, 3)
        .background(Color.primary, in: .rect(cornerRadius: 25))
        .shadow(color: .black.opacity(0.3), radius: 15, y: 10)
        .frame(maxWidth: 460)
        .padding(.horizontal, 16)
        .padding(.bottom, 12)
        .id(removed.row.id)
        .transition(reduceMotion ? .opacity : .scale(scale: 0.86).combined(with: .opacity))
    }

    private func removedLabel(_ row: PlayQueue.Row) -> String {
        switch row {
        case .group(let group, _):
            String(format: NSLocalizedString("%@ removed from Up Next", comment: "Up Next: a collection was taken out"), group.name)
        case .book(let book):
            String(
                format: NSLocalizedString("%@ is no longer in Up Next", comment: "Up Next: an audiobook was taken out"),
                book.title ?? AudiobookModel.unknownTitle
            )
        }
    }
}
