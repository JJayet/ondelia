import AudiobookShelfClient
import SwiftUI

/// Where a server shelf leads. Pushed on the library's navigation stack.
enum AudiobookShelfRoute: Hashable {
    case series(AudiobookShelfAPI.Series)
    case author(AudiobookShelfAPI.Author)
}

/// A server series on the shelf, drawn like `CollectionCardView`: name, count, the first
/// covers overlapping, and the total length.
struct AudiobookShelfSeriesCard: View {
    let series: AudiobookShelfAPI.Series
    /// The count when the books did not come with the series (a collapsed entry).
    var bookCount: Int?

    /// In the server's order, which is series order: the books the series list sends carry
    /// no sequence of their own to sort by.
    private var books: [AudiobookShelfAPI.Item] { series.books ?? [] }

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    /// The series list leaves `totalDuration` empty; the books still have theirs.
    private var duration: Double {
        series.totalDuration ?? books.compactMap(\.media.duration).reduce(0, +)
    }

    var body: some View {
        NavigationLink(value: AudiobookShelfRoute.series(series)) {
            VStack(spacing: 12) {
                HStack(spacing: 8) {
                    Image(systemName: series.isServerCollection ? "rectangle.stack.fill" : "books.vertical.fill")
                        .scaledSymbol(12, weight: .semibold)
                        .foregroundStyle(.tint)
                        .accessibilityHidden(true)
                    RowOrColumn(spacing: 8, columnSpacing: 4) {
                        Text(series.name)
                            .scaledFont(17, weight: .bold)
                            .lineLimit(dynamicTypeSize.isAccessibilitySize ? 3 : 1)
                            .minimumScaleFactor(0.8)
                            .multilineTextAlignment(.leading)
                        Text(countLabel)
                            .scaledFont(11, weight: .semibold)
                            .foregroundStyle(Color.quietText)
                            .lineLimit(1)
                            .padding(.horizontal, 8)
                            .frame(minHeight: 20)
                            .background(.quaternary, in: Capsule())
                    }
                    Spacer(minLength: 0)
                    Image(systemName: "chevron.right")
                        .scaledSymbol(12, weight: .semibold)
                        .foregroundStyle(.tertiary)
                        .accessibilityHidden(true)
                }

                if !books.isEmpty {
                    HStack(spacing: 13) {
                        HStack(spacing: -14) {
                            ForEach(books.prefix(3)) { book in
                                AudiobookShelfCover(item: book.id, size: 44, cornerRadius: 8)
                            }
                        }
                        if duration > 0 {
                            Text(duration.hoursMinutesFormatted)
                                .scaledFont(14, weight: .semibold)
                        }
                        Spacer(minLength: 0)
                    }
                }
            }
            .padding(16)
            .contentShape(Rectangle())
            .card(cornerRadius: 28)
        }
        .buttonStyle(.plain)
        .simultaneousGesture(TapGesture().onEnded { withHapticFeedback {} })
        .audiobookShelfDownloadAllMenu(.series(series), name: series.name)
    }

    private var countLabel: String {
        String(
            format: NSLocalizedString("%d books", comment: "AudiobookShelf: number of books in a series or by an author"),
            bookCount ?? books.count
        )
    }
}

/// A series' books in series order, fetched through the series filter: it is the one request
/// whose books carry their sequence, which the "Book 3" labels and the order need. A server
/// collection's books came with it, in the collection's order.
struct AudiobookShelfSeriesView: View {
    let series: AudiobookShelfAPI.Series
    let library: String

    @State private var books: [AudiobookShelfAPI.Item]?
    @State private var error: String?
    @State private var order: AudiobookShelfSeriesOrder?
    @Environment(\.isFoldSplit) private var isFoldSplit

    var body: some View {
        // iPhone Duo around its fold (design 11b): the sheet on the left, the grid in three
        // columns on the right, scrolling on its own.
        FoldSplit {
            AudiobookShelfSeriesSheet(series: series, books: books ?? [], library: library, order: $order)
        } secondary: {
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    SectionLabel(String(
                        format: NSLocalizedString("%d books", comment: "AudiobookShelf: number of books in a series or by an author"),
                        books?.count ?? 0
                    ))
                    AudiobookShelfBookGridContent(
                        items: order?.sorted(books ?? []) ?? books ?? [],
                        showsSequence: !series.isServerCollection && order == nil,
                        columns: 3
                    )
                }
                .padding(16)
            }
            .environment(\.audiobookShelfLibraryBooks, AudiobookShelfService.shared.libraryBooks)
        } fallback: {
            ScrollView {
                VStack(spacing: 18) {
                    VStack(spacing: 10) {
                        if !loaded.toHear.isEmpty {
                            AudiobookShelfStreamAllButton(series: loaded).buttonStyle(.capsule(height: 50))
                        }
                        AudiobookShelfAddCollectionButton(series: series).buttonStyle(.capsule(.quiet, height: 46))
                    }
                    .frame(maxWidth: 420)
                    AudiobookShelfBookGridContent(items: books ?? [], showsSequence: !series.isServerCollection)
                }
                .padding(16)
            }
            .onPageBackground()
            .environment(\.audiobookShelfLibraryBooks, AudiobookShelfService.shared.libraryBooks)
        }
        .background(PageBackground())
            .overlay {
                if let error, books == nil {
                    AudiobookShelfLoadFailure(message: error, retry: load)
                } else if books == nil {
                    ProgressView()
                }
            }
            // The bar's centre is the fold: the name heads the left half there.
            .navigationTitle(isFoldSplit ? "" : series.name)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                // The left half has its own button for it.
                if !isFoldSplit {
                    ToolbarItem(placement: .topBarTrailing) {
                        AudiobookShelfGroupMenu(group: .series(loaded), library: library)
                    }
                }
            }
            .task { await load() }
    }

    /// With the books of the page, which a series opened from its name alone lacks.
    private var loaded: AudiobookShelfAPI.Series {
        var loaded = series
        loaded.books = books ?? series.books
        return loaded
    }

    private func load() async {
        guard books == nil else { return }
        error = nil
        if series.isServerCollection {
            books = series.books ?? []
            return
        }
        let service = AudiobookShelfService.shared
        let account = service.account(forGroup: series.id)
        // The series' own server library: the one passed in is the browser's.
        let library = account.flatMap { AudiobookShelfCatalog.shared.library(of: $0.id) } ?? library
        do {
            let (server, token) = try service.requiredSession(for: account)
            books = try await AudiobookShelfAPI.seriesItems(server: server, token: token, library: library, series: series.id)
        } catch {
            self.error = error.localizedDescription
        }
    }
}

/// An author's books by title.
struct AudiobookShelfAuthorView: View {
    let author: AudiobookShelfAPI.Author
    let library: String

    @State private var books: [AudiobookShelfAPI.Item]?
    @State private var error: String?

    var body: some View {
        AudiobookShelfBookGrid(items: books ?? [])
            .overlay {
                if let error, books == nil {
                    AudiobookShelfLoadFailure(message: error, retry: load)
                } else if books == nil {
                    ProgressView()
                }
            }
            .navigationTitle(author.name)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    AudiobookShelfGroupMenu(group: .author(author.id), library: library)
                }
            }
            .task { await load() }
    }

    private func load() async {
        guard books == nil else { return }
        error = nil
        let service = AudiobookShelfService.shared
        do {
            let (server, token) = try service.requiredSession(for: service.browsingAccount)
            books = try await AudiobookShelfAPI.authorItems(
                server: server, token: token, library: library, author: author.id
            )
        } catch {
            self.error = error.localizedDescription
        }
    }
}
