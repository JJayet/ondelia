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

            ForEach(rows) { row in
                Group {
                    switch row {
                    case .book(let book): single(book, row: row, among: rows, showsRemove: showsRemove)
                    case .group(let group, let books): block(group, books: books, row: row, among: rows)
                    }
                }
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
            if showsRemove {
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
            handle(row, among: rows)
        }
        .listRowInsets(Self.insets)
        .listRowBackground(Color.clear)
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

    /// A Collection added whole: its covers, its name and what is left of it, then, opened, its
    /// books and what can be done with them all.
    private func block(
        _ group: PlayQueue.Group, books: [AudiobookModel], row: PlayQueue.Row, among rows: [PlayQueue.Row]
    ) -> some View {
        let isExpanded = expandedID == group.id
        // Renamed since, it goes by its new name.
        let name = library.collections.first { $0.id == group.id }?.name ?? group.name
        let left = listeningTime(books.map(LibraryEntry.book)).hoursMinutesFormatted
        return VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 13) {
                Button {
                    withHapticFeedback { withAnimation { expandedID = isExpanded ? nil : group.id } }
                } label: {
                    HStack(spacing: 13) {
                        CollectionStack(sources: books.prefix(3).map(CollectionCovers.Source.book), size: 54)
                        labels(title: name, line: Self.countLabel(books.count) + " · " + left)
                        Image(systemName: "chevron.down")
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundStyle(.secondary)
                            .rotationEffect(.degrees(isExpanded ? 180 : 0))
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .contextMenu { menu(row, among: rows) }
                .accessibilityIdentifier(AccessibilityIdentifiers.Player.upNextGroup)
                .accessibilityHint(isExpanded
                    ? NSLocalizedString("Hides its books", comment: "Up Next: hint of an open collection")
                    : NSLocalizedString("Shows its books", comment: "Up Next: hint of a closed collection"))
                handle(row, among: rows)
            }

            if isExpanded {
                VStack(alignment: .leading, spacing: 16) {
                    ForEach(books, id: \.id) { bookRow(.book($0), size: 42, showsAuthor: false) }
                }
                .padding(.top, 18)
                .padding(.leading, 10)

                HStack(spacing: 20) {
                    textButton(NSLocalizedString("Separate Books", comment: "Up Next: a collection's books become rows like the others")) {
                        queue.separate(group)
                    }
                    .accentText()
                    .accessibilityIdentifier(AccessibilityIdentifiers.Player.upNextSeparate)
                    textButton(Self.removeTitle) { remove(row) }
                        .foregroundStyle(Color.deleteRed)
                        .accessibilityIdentifier(AccessibilityIdentifiers.Player.upNextRemoveGroup)
                }
                .padding(.top, 6)
                .padding(.leading, 10)
            }
        }
        .listRowInsets(EdgeInsets(top: 12, leading: 24, bottom: isExpanded ? 4 : 12, trailing: 24))
        .listRowBackground(
            RoundedRectangle(cornerRadius: 20, style: .continuous)
                .fill(Color.calmFill)
                .padding(.horizontal, 12)
                .padding(.vertical, 3)
        )
    }

    private func bookRow(
        _ entry: LibraryEntry, above: String? = nil, size: CGFloat = 54, showsAuthor: Bool = true
    ) -> some View {
        Button {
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
                case .book(let book): CoverArtView(audiobook: book, size: size, cornerRadius: 10, shadowOpacity: 0.3)
                case .server(let item): AudiobookShelfCover(item: item.id, title: item.title, size: size, cornerRadius: 10)
                }
                labels(
                    above: above,
                    title: entry.title.isEmpty ? AudiobookModel.unknownTitle : entry.title,
                    line: line(entry, showsAuthor: showsAuthor)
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
    private func line(_ entry: LibraryEntry, showsAuthor: Bool) -> String {
        if let book = entry.book, book.latestPosition > 0, !book.isFinished { return book.timeLeft.timeLeftLabel }
        let time = listeningTime(entry).hoursMinutesFormatted
        return showsAuthor && !entry.author.isEmpty ? entry.author + " · " + time : time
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
        Button(role: .destructive) { remove(row) } label: {
            Label(Self.removeTitle, systemImage: "minus.circle")
        }
        .tint(.red)
    }

    private func remove(_ row: PlayQueue.Row) {
        withAnimation { removed = queue.remove(row) }
    }

    func undoCard(_ removed: PlayQueue.Removed) -> some View {
        HStack(spacing: 12) {
            Text(removedLabel(removed.row))
                .scaledFont(14.5)
                .lineLimit(2)
                .frame(maxWidth: .infinity, alignment: .leading)
            textButton(NSLocalizedString("Undo", comment: "Up Next: put back what was just taken out")) {
                queue.putBack(removed)
                self.removed = nil
            }
            .accentText()
            .accessibilityIdentifier(AccessibilityIdentifiers.Player.upNextUndo)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 4)
        .background(Color.calmFill, in: .rect(cornerRadius: 18))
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

    private func textButton(_ title: String, action: @escaping () -> Void) -> some View {
        Button {
            withHapticFeedback { withAnimation { action() } }
        } label: {
            Text(title)
                .scaledFont(14.5, weight: .semibold)
                .frame(minHeight: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

/// The audiobook in the player, over what follows it in the sheet, filled as far as it has been heard.
/// A view of its own: it reads the position, and the list has no need to redraw with it.
struct PlayingRow: View {
    let audiobook: AudiobookModel

    var body: some View {
        HStack(spacing: 13) {
            CoverArtView(audiobook: audiobook, size: 54, cornerRadius: 10, shadowOpacity: 0)
            VStack(alignment: .leading, spacing: 3) {
                Text(audiobook.title ?? AudiobookModel.unknownTitle).scaledFont(15.5, weight: .semibold)
                Text(audiobook.timeLeft.timeLeftLabel)
                    .scaledFont(13)
                    .monospacedDigit()
                    .foregroundStyle(.secondary)
            }
            .lineLimit(1)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 9)
        .background {
            GeometryReader { geometry in
                ZStack(alignment: .leading) {
                    Color.calmFill
                    Rectangle()
                        .fill(.tint.opacity(0.22))
                        .frame(width: geometry.size.width * audiobook.latestProgress)
                }
            }
            .clipShape(.rect(cornerRadius: 18))
        }
        .accessibilityElement(children: .combine)
        .listRowInsets(EdgeInsets(top: 4, leading: 12, bottom: 6, trailing: 12))
    }
}

/// On a Mac, a handle takes the focus and the arrow keys move its row.
private struct ArrowKeys: ViewModifier {
    let move: (Int) -> Void

    func body(content: Content) -> some View {
        if Platform.isMac {
            content
                .focusable()
                .onKeyPress(keys: [.upArrow, .downArrow]) { press in
                    move(press.key == .upArrow ? -1 : 1)
                    return .handled
                }
        } else {
            content
        }
    }
}
