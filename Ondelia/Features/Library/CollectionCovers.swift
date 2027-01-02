import AudiobookShelfClient
import LibraryModels
import SwiftUI

/// Up to three covers of a collection, each overlapping the one before: the Library's books and,
/// for a server series or collection, the server's books it has not joined yet.
struct CollectionCovers: View {
    enum Source: Identifiable {
        case book(AudiobookModel)
        case server(String)

        var id: String {
            switch self {
            case .book(let book): book.id.uuidString
            case .server(let item): "server-\(item)"
            }
        }
    }

    let sources: [Source]
    /// Each cover's side; nil fans them across a square as wide as the space given, as a grid
    /// cell's cover does.
    var size: CGFloat?
    /// How much of each cover the next one hides.
    var overlap: CGFloat = 0.6
    /// Whose they are: they fly to its page.
    var collection: UUID?

    var body: some View { fan.accessibilityHidden(true) }

    @ViewBuilder
    private var fan: some View {
        if let size {
            HStack(spacing: -size * overlap) { covers(size: size) }
                .frame(height: size, alignment: .leading)
        } else {
            GeometryReader { geometry in
                let width = geometry.size.width
                // One cover fills the square; more step across it, the front one largest.
                let side = sources.count > 1 ? width * 0.78 : width
                let step = sources.count > 1 ? (width - side) / CGFloat(sources.count - 1) : 0
                ZStack(alignment: .bottomLeading) {
                    ForEach(Array(sources.enumerated()), id: \.element.id) { index, source in
                        cover(source, size: side, cornerRadius: side * 0.09)
                            .offset(x: step * CGFloat(index), y: -step * CGFloat(sources.count - 1 - index))
                    }
                }
                .frame(width: width, height: width, alignment: .bottomLeading)
            }
            .aspectRatio(1, contentMode: .fit)
        }
    }

    private func covers(size: CGFloat) -> some View {
        ForEach(sources) { cover($0, size: size, cornerRadius: size * 0.17) }
    }

    @ViewBuilder
    private func cover(_ source: Source, size: CGFloat, cornerRadius: CGFloat) -> some View {
        let cover = CollectionCover(source: source, size: size, cornerRadius: cornerRadius)
        if let collection {
            cover.coverPlace(.tile(collection), of: source, cornerRadius: cornerRadius)
        } else {
            cover
        }
    }
}

/// One cover: a Library book's, or a server book's. Its shadow is a dark one, to tell it from the
/// cover it lies on.
struct CollectionCover: View {
    let source: CollectionCovers.Source
    let size: CGFloat
    let cornerRadius: CGFloat
    var shadowOpacity = 0.7

    var body: some View {
        switch source {
        case .book(let book): CoverArtView(audiobook: book, size: size, cornerRadius: cornerRadius, shadowOpacity: shadowOpacity)
        case .server(let item): AudiobookShelfCover(item: item, size: size, cornerRadius: cornerRadius, shadowOpacity: shadowOpacity)
        }
    }
}

/// A collection's covers as one object: the first in front, two more behind it to its right, each
/// a little smaller.
struct CollectionStack: View {
    let sources: [CollectionCovers.Source]
    let size: CGFloat

    var body: some View {
        let shown = Array(sources.prefix(3).enumerated())
        ZStack(alignment: .leading) {
            ForEach(Array(shown.reversed()), id: \.element.id) { index, source in
                let step = CGFloat(index)
                CollectionCover(source: source, size: size * (1 - 0.12 * step), cornerRadius: size * 0.14)
                    .opacity(index == 2 ? 0.75 : 1)
                    .offset(x: size * 0.24 * step)
            }
        }
        .frame(width: size * (1 + 0.12 * CGFloat(max(shown.count - 1, 0))), height: size, alignment: .leading)
        .accessibilityHidden(true)
    }
}

extension CollectionGroup {
    /// The cover of the book to hear next, then those after it.
    @MainActor
    var stackSources: [CollectionCovers.Source] {
        let sources = allCoverSources
        guard let current = currentBook?.id.uuidString,
              let index = sources.firstIndex(where: { $0.id == current }) else { return Array(sources.prefix(3)) }
        return Array((sources[index...] + sources[..<index]).prefix(3))
    }

    /// The first three covers, in the collection's order, server books included.
    @MainActor
    var coverSources: [CollectionCovers.Source] { Array(allCoverSources.prefix(3)) }

    @MainActor
    private var allCoverSources: [CollectionCovers.Source] {
        coverSources(of: volumes(showMissing: false))
    }

    func coverSources(of volumes: [Volume]) -> [CollectionCovers.Source] {
        volumes.compactMap { volume in
            switch volume {
            case .owned(let book, _): .book(book)
            case .server(let item, _): .server(item.id)
            case .missing: nil
            }
        }
    }
}

extension AudiobookShelfAPI.Series {
    var coverSources: [CollectionCovers.Source] {
        (books ?? []).prefix(3).map { .server($0.id) }
    }
}

/// A collection in the Collections grid, sized like the Library's book cells.
struct CollectionGridItemView: View {
    let group: CollectionGroup
    var columns = 2
    let onOpen: () -> Void

    var body: some View {
        let card = group.card
        Button {
            withHapticFeedback { onOpen() }
        } label: {
            CollectionGridCell(
                covers: card.covers,
                collection: group.id,
                name: group.name,
                meta: card.summary,
                progress: group.progressFraction,
                columns: columns
            )
        }
        .buttonStyle(.plain)
        .accessibilityLabel(group.name)
        .accessibilityValue(group.spoken(card))
    }
}

/// A server collection or series with nothing in the Library yet, in the Collections grid.
struct ServerOnlyCollectionGridItemView: View {
    let series: AudiobookShelfAPI.Series
    var columns = 2
    let onOpen: () -> Void

    var body: some View {
        Button {
            withHapticFeedback { onOpen() }
        } label: {
            CollectionGridCell(
                covers: series.coverSources,
                name: series.name,
                meta: String(
                    format: NSLocalizedString("%d books · none here", comment: "Collections screen: server books, none of them in the Library"),
                    series.books?.count ?? 0
                ),
                progress: 0,
                columns: columns,
                coverOpacity: 0.7
            )
        }
        .buttonStyle(.plain)
        .audiobookShelfDownloadAllMenu(.series(series), name: series.name)
    }
}

/// The cell itself, laid out like `AudiobookGridItemView`: the covers, a progress hairline on
/// their bottom edge, the name and the count.
private struct CollectionGridCell: View {
    let covers: [CollectionCovers.Source]
    var collection: UUID?
    let name: String
    let meta: String
    let progress: Double
    let columns: Int
    var coverOpacity = 1.0

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            CollectionCovers(sources: covers, collection: collection)
                .opacity(coverOpacity)
                .overlay(alignment: .bottom) {
                    if progress > 0 { ProgressLine(value: progress, height: 3) }
                }
            Text(name)
                .scaledFont(columns >= 3 ? 11.5 : 12.5, weight: .semibold)
                .lineLimit(columns >= 4 ? 1 : 2, reservesSpace: true)
                .multilineTextAlignment(.leading)
            if columns < 4 {
                Text(meta)
                    .scaledFont(11)
                    .foregroundStyle(Color.quietText)
                    .lineLimit(2)
                    .multilineTextAlignment(.leading)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .contentShape(Rectangle())
    }
}
