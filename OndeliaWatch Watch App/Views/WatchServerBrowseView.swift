import AudiobookShelfClient
import LibraryModels
import SwiftUI

/// The server audiobooks of the server library the phone has selected, by title, with search.
/// Tapping one opens the player; the book joins the Library when it is first opened.
struct WatchServerBrowseView: View {
    @State private var items: [AudiobookShelfAPI.Item] = []
    @State private var total: Int?
    @State private var query = ""
    /// Nil while not searching, so the paged list shows instead.
    @State private var results: [AudiobookShelfAPI.Item]?
    @State private var failure: String?
    /// Why the audiobook tapped did not open.
    @State private var openFailure: String?
    @State private var isLoading = false
    @State private var isSearching = false
    @State private var opening: String?
    @State private var opened: AudiobookModel?

    private var account: WatchServerAccount { .shared }

    var body: some View {
        List {
            if account.accounts.count > 1 {
                Picker(String(localized: "Server"), selection: Binding(
                    get: { account.browsing.map(WatchServerAccount.key) ?? "" },
                    set: { account.browsingKey = $0 }
                )) {
                    ForEach(account.accounts, id: \.server) { server in
                        Text(server.server.host() ?? server.server.absoluteString).tag(WatchServerAccount.key(server))
                    }
                }
            }
            ForEach(results ?? items) { item in
                Button {
                    Task { await open(item) }
                } label: {
                    row(item)
                }
                .disabled(opening != nil)
                .onAppear {
                    guard results == nil, item.id == items.last?.id else { return }
                    Task { await loadPage() }
                }
            }
            state
        }
        .navigationTitle(Text(String(localized: "Server")))
        .searchable(text: $query)
        .task(id: account.browsingKey) {
            // Another server: start its list over.
            items = []
            total = nil
            results = nil
            failure = nil
            await loadPage()
        }
        .task(id: query) { await search() }
        .navigationDestination(item: $opened) { WatchPlayerView(book: $0) }
        .alert(
            Text(openFailure ?? ""),
            isPresented: Binding(get: { openFailure != nil }, set: { if !$0 { openFailure = nil } })
        ) {
            Button(String(localized: "OK"), role: .cancel) {}
        }
    }

    /// Under the list: what is coming, what went wrong, or that there is nothing.
    @ViewBuilder
    private var state: some View {
        if isLoading || isSearching {
            ProgressView().frame(maxWidth: .infinity)
        } else if let failure {
            Text(failure).font(.footnote).foregroundStyle(.secondary)
            Button(String(localized: "Try Again")) {
                Task { if isQueryEmpty { await loadPage() } else { await search() } }
            }
        } else if let results {
            if results.isEmpty { note(String(localized: "No results")) }
        } else if total == 0 {
            note(String(localized: "No Audiobooks"))
        }
    }

    private func note(_ text: String) -> some View {
        Text(text).font(.footnote).foregroundStyle(.secondary)
    }

    private var isQueryEmpty: Bool { query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }

    private func row(_ item: AudiobookShelfAPI.Item) -> some View {
        HStack(spacing: 6) {
            VStack(alignment: .leading, spacing: 2) {
                Text(item.title)
                    .font(.footnote.weight(.semibold))
                    .lineLimit(2)
                if let author = item.author {
                    Text(author)
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
            }
            Spacer(minLength: 0)
            if opening == item.id { ProgressView().frame(width: 20) }
        }
        .accessibilityElement(children: .combine)
    }

    // MARK: - Loading

    private func loadPage() async {
        guard let server = account.server, let token = account.token, let library = account.library,
              total.map({ items.count < $0 }) ?? true else { return }
        isLoading = true
        // Cancelled, another one has taken over.
        defer { if !Task.isCancelled { isLoading = false } }
        do {
            let page = items.count / AudiobookShelfAPI.pageSize
            let (more, count) = try await AudiobookShelfAPI.items(
                server: server, token: token, library: library, page: page
            )
            // Two rows appearing at once can ask for the same page.
            guard items.count / AudiobookShelfAPI.pageSize == page else { return }
            items += more
            total = more.isEmpty ? items.count : count
            failure = nil
        } catch {
            // Another server was chosen meanwhile: its own list is on its way.
            guard !Task.isCancelled else { return }
            failure = error.localizedDescription
        }
    }

    private func search() async {
        let text = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else {
            results = nil
            isSearching = false
            return
        }
        try? await Task.sleep(for: .milliseconds(400))
        guard !Task.isCancelled, let server = account.server, let token = account.token,
              let library = account.library else { return }
        isSearching = true
        do {
            let found = try await AudiobookShelfAPI.search(
                server: server, token: token, library: library, query: text
            ).books
            guard !Task.isCancelled else { return }
            results = found
            failure = nil
        } catch {
            // The listener is still typing: the next search is under way.
            guard !Task.isCancelled else { return }
            failure = error.localizedDescription
        }
        isSearching = false
    }

    private func open(_ item: AudiobookShelfAPI.Item) async {
        opening = item.id
        defer { opening = nil }
        do {
            opened = try await account.join(item)
        } catch {
            openFailure = error.localizedDescription
        }
    }
}
