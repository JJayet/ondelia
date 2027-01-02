import AudiobookShelfClient
import SwiftUI

/// One tab of the server shelf, paging as it scrolls.
struct AudiobookShelfTabContent: View {
    let tab: AudiobookShelfShelfView.Tab
    let shelves: AudiobookShelfShelves
    let library: String

    private var hidden: AudiobookShelfHidden { .shared }
    private var serverID: String? { AudiobookShelfService.shared.browsingAccount?.id }

    /// Hidden entries are left out, so the last one shown asks for the next page rather than
    /// the pager's last, which may be hidden.
    var body: some View {
        switch tab {
        case .books:
            paged(shelves.books, empty: NSLocalizedString("No Books", comment: "AudiobookShelf empty library title")) { items in
                let shown = items.filter { !hidden.isHidden($0, on: serverID) }
                AudiobookShelfBookGridContent(items: shown) { item in
                    if item.id == shown.last?.id { Task { await shelves.books.loadMore() } }
                }
            }
        case .series:
            paged(shelves.series, empty: NSLocalizedString("No Series", comment: "AudiobookShelf: the server library has no series")) { items in
                let shown = items.filter { !hidden.isHidden(.series, $0.id, on: serverID) }
                LazyVStack(spacing: 12) {
                    ForEach(shown) { series in
                        AudiobookShelfSeriesCard(series: series)
                            .onAppear {
                                if series.id == shown.last?.id { Task { await shelves.series.loadMore() } }
                            }
                    }
                }
            }
        case .authors:
            paged(shelves.authors, empty: NSLocalizedString("No Authors", comment: "Browse by person: no audiobook names an author")) { items in
                LazyVStack(spacing: 8) {
                    ForEach(items.filter { !hidden.isHidden(.author, $0.id, on: serverID) }) {
                        AudiobookShelfAuthorRow(author: $0)
                    }
                }
            }
        }
    }

    /// The list, then a spinner or the error while more is coming, and the first page on appear.
    private func paged<Element: Identifiable, Content: View>(
        _ pager: AudiobookShelfPager<Element>,
        empty: String,
        @ViewBuilder content: @escaping ([Element]) -> Content
    ) -> some View {
        VStack(spacing: 16) {
            content(pager.items)
            if let error = pager.error {
                VStack(spacing: 8) {
                    Text(error).font(.footnote).foregroundStyle(Color.quietText).multilineTextAlignment(.center)
                    Button(NSLocalizedString("Try Again", comment: "Retry loading button")) {
                        Task { await pager.loadMore() }
                    }
                    .buttonStyle(.text)
                    .accentText()
                }
                .frame(maxWidth: .infinity)
            } else if pager.isLoading || pager.total == nil {
                ProgressView().frame(maxWidth: .infinity).padding(.vertical, 12)
            } else if pager.items.isEmpty {
                ContentUnavailableView(empty, systemImage: "books.vertical")
            }
        }
        .task(id: ObjectIdentifier(pager)) {
            if pager.items.isEmpty { await pager.loadMore() }
        }
    }
}

/// An author on the shelf: portrait, name, book count.
struct AudiobookShelfAuthorRow: View {
    let author: AudiobookShelfAPI.Author

    @State private var image: UIImage?

    var body: some View {
        NavigationLink(value: AudiobookShelfRoute.author(author)) {
            HStack(spacing: 12) {
                Circle()
                    .fill(.quaternary)
                    .overlay {
                        if let image = image ?? AudiobookShelfImages.cached(cacheKey) {
                            Image(uiImage: image).resizable().scaledToFill()
                        } else {
                            Text(initials)
                                .scaledSymbol(15, weight: .semibold)
                                .lineLimit(1)
                                .minimumScaleFactor(0.6)
                                .foregroundStyle(Color.quietText)
                        }
                    }
                    .frame(width: 44, height: 44)
                    .clipShape(Circle())
                    .accessibilityHidden(true)

                VStack(alignment: .leading, spacing: 2) {
                    Text(author.name)
                        .scaledFont(15, weight: .semibold)
                        .lineLimit(1)
                    if let count = author.numBooks {
                        Text(String(
                            format: NSLocalizedString("%d books", comment: "AudiobookShelf: number of books in a series or by an author"),
                            count
                        ))
                        .scaledFont(12)
                        .foregroundStyle(Color.quietText)
                    }
                }
                Spacer(minLength: 0)
                Image(systemName: "chevron.right")
                    .scaledSymbol(12, weight: .semibold)
                    .foregroundStyle(.tertiary)
                    .accessibilityHidden(true)
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 10)
            .contentShape(Rectangle())
            .card(cornerRadius: 18)
        }
        .buttonStyle(.plain)
        .simultaneousGesture(TapGesture().onEnded { withHapticFeedback {} })
        .audiobookShelfDownloadAllMenu(.author(author.id), name: author.name)
        .task(id: author.id) {
            // Most authors have no portrait; asking only for those that do saves a 404 each.
            guard author.imagePath != nil else { return }
            let service = AudiobookShelfService.shared
            image = await AudiobookShelfImages.load(key: cacheKey, session: service.session(for: service.browsingAccount)) { server, token in
                AudiobookShelfAPI.authorImageRequest(server: server, token: token, author: author.id)
            }
        }
    }

    private var cacheKey: String { "author-\(author.id)" }

    private var initials: String {
        author.name.split(separator: " ").prefix(2).compactMap(\.first).map(String.init).joined()
    }
}

/// What a search found: authors, then series, then books.
struct AudiobookShelfSearchResultsView: View {
    let found: AudiobookShelfAPI.SearchResults
    let query: String

    init(results: AudiobookShelfAPI.SearchResults, query: String) {
        found = results
        self.query = query
    }

    /// Without what the listener hid.
    private var results: AudiobookShelfAPI.SearchResults {
        AudiobookShelfHidden.shared.filter(found, on: AudiobookShelfService.shared.browsingAccount?.id)
    }

    var body: some View {
        if results.isEmpty {
            ContentUnavailableView.search(text: query)
        } else {
            VStack(alignment: .leading, spacing: 12) {
                if !results.authors.isEmpty {
                    SectionLabel(NSLocalizedString("Authors", comment: "AudiobookShelf shelf tab: authors"))
                    ForEach(results.authors) { AudiobookShelfAuthorRow(author: $0) }
                }
                if !results.series.isEmpty {
                    SectionLabel(String(localized: "shelf.tab.series", defaultValue: "Series", comment: "AudiobookShelf shelf tab: series"))
                    ForEach(results.series) { AudiobookShelfSeriesCard(series: $0) }
                }
                if !results.books.isEmpty {
                    SectionLabel(NSLocalizedString("Books", comment: "AudiobookShelf shelf tab: books"))
                    AudiobookShelfBookGridContent(items: results.books)
                }
            }
        }
    }
}
