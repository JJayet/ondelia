import LibraryModels
import SwiftData
import SwiftUI
import WatchSync

/// The "In progress" list: at most three books, whichever the phone put first.
struct RootView: View {
    @Query(sort: \AudiobookModel.lastPlayed, order: .reverse)
    private var audiobooks: [AudiobookModel]

    /// What was opened from here, the last on top.
    private enum Page: Hashable {
        case player(AudiobookModel), chapters(AudiobookModel), server, storage
    }
    @State private var path: [Page] = []

    private var sync: PhoneSyncService { .shared }

    private var books: [AudiobookModel] {
        Array(sync.orderedBooks(from: audiobooks).prefix(3))
    }

    var body: some View {
        NavigationStack(path: $path) {
            content
                .navigationTitle(Text(String(localized: "In Progress")))
                .toolbar {
                    if WatchServerAccount.shared.canBrowse {
                        ToolbarItem(placement: .topBarLeading) {
                            NavigationLink(value: Page.server) {
                                Label(String(localized: "Server"), systemImage: "server.rack")
                            }
                        }
                    }
                    ToolbarItem(placement: .topBarTrailing) {
                        NavigationLink(value: Page.storage) {
                            Label(String(localized: "On the watch"), systemImage: "internaldrive")
                        }
                    }
                }
                .navigationDestination(for: Page.self) { destination($0) }
        }
        .onOpenURL(perform: resume)
    }

    @ViewBuilder
    private var content: some View {
        if books.isEmpty {
            NothingOnWatchView(requestTitle: requestTitle, onRequest: requestCurrentChapter)
        } else {
            List {
                ForEach(books) { book in
                    NavigationLink(value: Page.player(book)) {
                        WatchBookRowView(book: book)
                    }
                }
                if let recent = books.first {
                    Section {
                        NavigationLink(value: Page.chapters(recent)) {
                            Label(String(localized: "Chapters"), systemImage: "list.bullet")
                        }
                    }
                }
            }
        }
    }

    @ViewBuilder
    private func destination(_ page: Page) -> some View {
        switch page {
        // Its own state for each audiobook: the complication can put one in the place of another.
        case .player(let book): WatchPlayerView(book: book).id(book.id)
        case .chapters(let book): WatchChaptersView(book: book)
        case .server: WatchServerBrowseView()
        case .storage: OnWatchStorageView()
        }
    }

    // MARK: - The complication

    /// `isora://resume` comes from it: the player opens, on whatever the watch can play, or on the last audiobook.
    private func resume(_ url: URL) {
        guard url.scheme == "isora", url.host == "resume" else { return }
        var descriptor = FetchDescriptor<AudiobookModel>(sortBy: [SortDescriptor(\.lastPlayed, order: .reverse)])
        descriptor.fetchLimit = 20
        let recent = (try? WatchLibraryStore.shared.context.fetch(descriptor)) ?? []
        let playable = recent.first {
            !WatchLibraryDisk.chaptersOnDisk(bookID: $0.id).isEmpty || WatchServerAccount.shared.canStream($0)
        }
        guard let book = playable ?? recent.first else { return }
        path = [.player(book)]
        guard playable != nil else { return }
        Task { await WatchAudioManager.shared.loadAndPlay(book) }
    }

    // MARK: - Empty state

    /// Only offered when the phone told us what it is playing — there is nothing else to ask for.
    private var requestTitle: String? {
        guard let pending = pendingRequest else { return nil }
        return String(localized: "Request ch. \(pending.1)")
    }

    private var pendingRequest: (UUID, Int)? {
        guard let nowPlaying = sync.phoneNowPlaying,
              let book = audiobooks.first(where: { $0.id == nowPlaying.bookID }),
              let position = sync.phonePosition(at: .now),
              let chapter = book.chapter(at: position) else { return nil }
        return (book.id, Int(chapter.chapterNumber))
    }

    private func requestCurrentChapter() {
        guard let pending = pendingRequest else { return }
        sync.requestChapter(bookID: pending.0, number: pending.1)
    }
}

#Preview {
    RootView()
        .modelContainer(for: AudiobookModel.self, inMemory: true)
}
