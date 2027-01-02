import AudiobookShelfClient
import SwiftUI

/// Which shelf the Library screen shows.
enum LibrarySource: String {
    case device
    case audiobookShelf
}

/// The AudiobookShelf server as a library shelf: series, books (series folded) or authors,
/// loaded a page at a time as it scrolls, plus server-side search.
struct AudiobookShelfShelfView: View {
    enum Tab: String, CaseIterable, Identifiable {
        case series, books, authors
        var id: Self { self }

        var title: String {
            switch self {
            // Its own key: "Series" is already the singular label ("Série"); the tab is plural.
            case .series: String(localized: "shelf.tab.series", defaultValue: "Series", comment: "AudiobookShelf shelf tab: series")
            case .books: NSLocalizedString("Books", comment: "AudiobookShelf shelf tab: books")
            case .authors: NSLocalizedString("Authors", comment: "AudiobookShelf shelf tab: authors")
            }
        }
    }

    private let service = AudiobookShelfService.shared
    @AppStorage("audiobookshelf.shelfTab") private var tab: Tab = .series
    @State private var libraries: [AudiobookShelfAPI.Library] = []
    @State private var library: String?
    @State private var shelves: AudiobookShelfShelves?
    @State private var error: String?
    @State private var query = ""
    @State private var results: AudiobookShelfAPI.SearchResults?
    @State private var searchError: String?
    /// Another try goes through the task of what it is about: one for an earlier server or search ends with it.
    @State private var loadAttempt = 0
    @State private var searchAttempt = 0
    private var searchedText: String { query.trimmingCharacters(in: .whitespaces) }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                controls
                if let error, shelves == nil {
                    AudiobookShelfLoadFailure(message: error) { loadAttempt += 1 }
                } else if !searchedText.isEmpty {
                    found
                } else if let shelves, let library {
                    AudiobookShelfTabContent(tab: tab, shelves: shelves, library: library)
                } else if libraries.isEmpty, shelves == nil {
                    ProgressView().frame(maxWidth: .infinity).padding(.top, 40)
                }
            }
            .padding(.horizontal, 16)
            .padding(.bottom, 24)
        }
        .scrollContentBackground(.hidden)
        .serverSeriesDestinations(library: library ?? "")
        .task(id: [service.browsingAccount?.id ?? "", "\(loadAttempt)"]) {
            // Another server: its own libraries and shelves.
            libraries = []
            library = nil
            shelves = nil
            error = nil
            await loadLibraries()
        }
        // Again once the library is known: a search can be typed before.
        .task(id: [searchedText, library ?? "", "\(searchAttempt)"]) { await search() }
        .onChange(of: library) { _, id in
            if let account = service.browsingAccount { service.setLibrary(id, for: account.id) }
            shelves = id.map(AudiobookShelfShelves.init(library:))
        }
        .refreshable {
            guard library != nil else {
                // The first load failed: there is no library to refresh yet.
                await reload()
                return
            }
            error = nil
            shelves = library.map(AudiobookShelfShelves.init(library:))
        }
    }

    @ViewBuilder private var found: some View {
        if let searchError {
            AudiobookShelfLoadFailure(
                title: NSLocalizedString("Couldn't Search", comment: "AudiobookShelf: the server did not answer a search"),
                message: searchError
            ) { searchAttempt += 1 }
        } else if let results {
            AudiobookShelfSearchResultsView(results: results, query: query)
        } else {
            ProgressView().frame(maxWidth: .infinity).padding(.top, 40)
        }
    }

    private var controls: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 10) {
                Image(systemName: "magnifyingglass").foregroundStyle(Color.quietText).accessibilityHidden(true)
                TextField(
                    NSLocalizedString("Search the server", comment: "AudiobookShelf shelf search field"),
                    text: $query
                )
                .textInputAutocapitalization(.never)
                .submitLabel(.search)
                if !query.isEmpty {
                    Button {
                        query = ""
                    } label: {
                        Image(systemName: "xmark.circle.fill").foregroundStyle(Color.quietText).frame(width: 44)
                    }
                    .buttonStyle(.text)
                    .accessibilityLabel(NSLocalizedString("Clear", comment: "Clear the search field"))
                }
            }
            .padding(.leading, 14)
            .padding(.trailing, query.isEmpty ? 14 : 0)
            .frame(minHeight: 44)
            .background(Color.quietFill, in: .capsule)

            if query.isEmpty {
                HStack {
                    if service.accounts.count > 1 { serverPicker }
                    Picker(NSLocalizedString("Show", comment: "AudiobookShelf shelf tab picker"), selection: $tab) {
                        ForEach(Tab.allCases) { Text($0.title).tag($0) }
                    }
                    .pickerStyle(.segmented)

                    if libraries.count > 1 {
                        Menu {
                            Picker(NSLocalizedString("Library", comment: "AudiobookShelf library picker"), selection: $library) {
                                ForEach(libraries) { Text($0.name).tag(Optional($0.id)) }
                            }
                        } label: {
                            menuSymbol("rectangle.stack")
                        }
                        .accessibilityLabel(NSLocalizedString("Library", comment: "AudiobookShelf library picker"))
                    }
                }
            }
        }
        .padding(.top, 8)
    }

    /// Which signed-in server the shelf shows.
    private var serverPicker: some View {
        Menu {
            Picker(
                NSLocalizedString("Server", comment: "AudiobookShelf settings section: server"),
                selection: Binding(
                    get: { service.browsingAccount?.id },
                    set: { service.browsingAccountID = $0 }
                )
            ) {
                ForEach(service.accounts) { Text($0.displayName).tag(Optional($0.id)) }
            }
        } label: {
            menuSymbol("server.rack")
        }
        .accessibilityLabel(NSLocalizedString("Server", comment: "AudiobookShelf settings section: server"))
        .accessibilityValue(service.browsingAccount?.displayName ?? "")
    }

    private func menuSymbol(_ name: String) -> some View {
        Image(systemName: name)
            .frame(width: 34, height: 34)
            .background(Color.quietFill, in: Circle())
            .frame(width: 44, height: 44)
            .contentShape(Rectangle())
    }

    private func reload() async {
        error = nil
        libraries = []
        await loadLibraries()
    }

    private func loadLibraries() async {
        guard libraries.isEmpty else { return }
        do {
            let (server, token) = try service.requiredSession(for: service.browsingAccount)
            let found = try await AudiobookShelfAPI.libraries(server: server, token: token)
            // Another server was chosen meanwhile: its own are on their way.
            guard !Task.isCancelled else { return }
            libraries = found
            let saved = service.browsingAccount?.library
            library = libraries.contains { $0.id == saved } ? saved : libraries.first?.id
            if library == nil {
                error = NSLocalizedString("This server has no book library.", comment: "AudiobookShelf: server has no book library")
            }
        } catch {
            guard !Task.isCancelled else { return }
            self.error = error.localizedDescription
        }
    }

    private func search() async {
        let text = searchedText
        searchError = nil
        guard !text.isEmpty else {
            results = nil
            return
        }
        // Debounce: `.task(id:)` cancels this sleep when the next keystroke arrives.
        try? await Task.sleep(for: .milliseconds(350))
        guard !Task.isCancelled, let library else { return }
        do {
            let (server, token) = try service.requiredSession(for: service.browsingAccount)
            let answer = try await AudiobookShelfAPI.search(server: server, token: token, library: library, query: text)
            if !Task.isCancelled { results = answer }
        } catch {
            if !Task.isCancelled { searchError = error.localizedDescription }
        }
    }
}

/// The three pagers of one library, rebuilt when the library changes or on pull to refresh.
@MainActor
final class AudiobookShelfShelves {
    let books: AudiobookShelfPager<AudiobookShelfAPI.Item>
    let series: AudiobookShelfPager<AudiobookShelfAPI.Series>
    let authors: AudiobookShelfPager<AudiobookShelfAPI.Author>

    init(library: String) {
        func session() throws -> (URL, String) {
            let service = AudiobookShelfService.shared
            return try service.requiredSession(for: service.browsingAccount)
        }
        books = AudiobookShelfPager { page in
            let (server, token) = try await MainActor.run { try session() }
            return try await AudiobookShelfAPI.items(
                server: server, token: token, library: library, page: page, collapseSeries: true
            )
        }
        series = AudiobookShelfPager { page in
            let (server, token) = try await MainActor.run { try session() }
            return try await AudiobookShelfAPI.series(server: server, token: token, library: library, page: page)
        }
        authors = AudiobookShelfPager { _ in
            let (server, token) = try await MainActor.run { try session() }
            let all = try await AudiobookShelfAPI.authors(server: server, token: token, library: library)
            return (all, all.count)
        }
    }
}
