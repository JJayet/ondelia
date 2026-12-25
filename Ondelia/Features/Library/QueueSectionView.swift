import LibraryModels
import SwiftUI

/// "Up Next" header + the vertical stack of queued books, for the library screen. A Collection
/// added whole is one of the rows; a tap on it opens the sheet, where its books are.
///
/// Reordering lives in the context menu and in the `PlayQueueView` sheet rather than a drag:
/// rows sit in the library's `LazyVStack`, which has no `onMove`.
struct QueueSectionView: View {
    let books: [AudiobookModel]
    /// Horizontal padding applied to the header and rows (`nil` = system default).
    let horizontalPadding: CGFloat?
    let onSelect: (AudiobookModel) -> Void

    @ScaledMetric(relativeTo: .subheadline) private var coverSize: CGFloat = 44
    @State private var showingQueue = false

    var body: some View {
        if !books.isEmpty {
            let rows = PlayQueue.shared.rows(books)
            VStack(alignment: .leading, spacing: 12) {
                HStack {
                    SectionLabel(NSLocalizedString("Up Next", comment: "Section title for the play queue"))
                    Button {
                        withHapticFeedback { showingQueue = true }
                    } label: {
                        Image(systemName: "list.bullet")
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundStyle(.tint)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(NSLocalizedString("Up Next", comment: "Section title for the play queue"))
                }
                .sheet(isPresented: $showingQueue) {
                    PlayQueueView(chained: nil, onPlay: onSelect)
                }

                ForEach(Array(rows.enumerated()), id: \.element.id) { index, row in
                    Button {
                        withHapticFeedback {
                            switch row {
                            case .book(let audiobook): onSelect(audiobook)
                            case .group: showingQueue = true
                            }
                        }
                    } label: {
                        switch row {
                        case .book(let audiobook): label(audiobook)
                        case .group(let group, let books): label(group, books: books)
                        }
                    }
                    .buttonStyle(.plain)
                    .contextMenu { menu(for: index, in: rows) }
                }
            }
            .padding(.horizontal, horizontalPadding)
        }
    }

    private func label(_ audiobook: AudiobookModel) -> some View {
        label(
            title: audiobook.title ?? AudiobookModel.unknownTitle,
            line: String(
                format: NSLocalizedString("%@ · %@", comment: "Author and duration"),
                audiobook.author ?? AudiobookModel.unknownAuthor,
                audiobook.duration.hoursMinutesFormatted
            )
        ) { CoverArtView(audiobook: audiobook, size: coverSize, cornerRadius: 11) }
    }

    private func label(_ group: PlayQueue.Group, books: [AudiobookModel]) -> some View {
        let duration: TimeInterval = books.reduce(0) { $0 + $1.duration }
        return label(
            title: group.name,
            line: PlayQueueView.countLabel(books.count) + " · " + duration.hoursMinutesFormatted
        ) { CollectionStack(sources: books.prefix(3).map(CollectionCovers.Source.book), size: coverSize) }
    }

    private func label(title: String, line: String, @ViewBuilder cover: () -> some View) -> some View {
        HStack(spacing: 13) {
            cover()

            VStack(alignment: .leading, spacing: 4) {
                Text(title)
                    .font(.subheadline.weight(.semibold))
                    .lineLimit(2)
                    .multilineTextAlignment(.leading)

                Text(line)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(16)
        .card()
    }

    @ViewBuilder
    private func menu(for index: Int, in rows: [PlayQueue.Row]) -> some View {
        if index > 0 {
            Button {
                PlayQueue.shared.move(rows, fromOffsets: [index], toOffset: index - 1)
            } label: {
                Label(
                    NSLocalizedString("Move Up", comment: "Move a book earlier in the play queue"),
                    systemImage: "arrow.up"
                )
            }
        }

        if index < rows.count - 1 {
            Button {
                PlayQueue.shared.move(rows, fromOffsets: [index], toOffset: index + 2)
            } label: {
                Label(
                    NSLocalizedString("Move Down", comment: "Move a book later in the play queue"),
                    systemImage: "arrow.down"
                )
            }
        }

        Button(role: .destructive) {
            _ = PlayQueue.shared.remove(rows[index])
        } label: {
            Label(
                NSLocalizedString("Remove from Queue", comment: "Remove from queue button"),
                systemImage: "minus.circle"
            )
        }
        .tint(.red)
    }
}

#Preview("Queue section") {
    QueueSectionView(
        books: [PreviewContent.audiobook(), PreviewContent.audiobookLong()],
        horizontalPadding: 20,
        onSelect: { _ in }
    )
}
