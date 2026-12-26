import LibraryModels
import SwiftUI
import UniformTypeIdentifiers
import SwiftData

struct LibraryView: View {
    // State is internal (not private) so the content extensions in
    // LibraryView+Content.swift can drive it.
    let audiobookManager: AudiobookManager
    @State private var libraryShelf: LibraryShelf
    @Environment(\.playerRouter) var playerRouter
    private let themeManager = ThemeManager.shared
    /// The book and the collection whose screens are pushed, if any, and a book opened from a collection.
    @State var audiobookForDetail: AudiobookModel?
    @State var collectionForDetail: CollectionModel?
    @State var bookFromCollection: AudiobookModel?
    /// Up Next as a phone's sheet, or pushed on the shelf or on a collection, and a book opened from it.
    @State var showingUpNextSheet = false
    @State var showsUpNext = false
    @State var showsLibrarian = false
    @AppStorage(LibrarianConversation.isOnKey) private var isLibrarianOn = true
    @State var upNextFromCollection = false
    @State var bookFromUpNext: AudiobookModel?
    /// One of the sidebar's collections, with the shelf behind it.
    let opensOnCollection: Bool
    @State var audiobookForHardcover: AudiobookModel?
    @State var audiobookForServerLink: AudiobookModel?
    @State var audiobookToEdit: AudiobookModel?
    @State var collectionToRename: CollectionModel?
    @State var newCollectionName = ""
    /// Books waiting for the collection picker sheet; empty when it is closed.
    @State var booksForCollectionPicker: [AudiobookModel] = []
    @State var showingCollectionPicker = false
    /// One presentation slot for every alert this screen raises: SwiftUI only reliably drives one.
    @State var activeAlert: ActiveAlert?
    // Kept across launches: re-picking the same sort and view on every cold start was noise.
    @AppStorage("library.viewMode") var viewMode: ViewMode = .grid
    @AppStorage("library.sortOption") var sortOption: SortOption = .lastPlayed
    @AppStorage("library.filterOption") var filterOption: FilterOption = .all
    /// The author or narrator the shelf is narrowed to. Not kept: it answers one question.
    @State var person: LibraryPerson?
    @State var showingPeople = false
    @AppStorage(CollectionGroup.showMissingKey) var showMissingSeriesBooks = true
    /// Grid density, kept as the cover size it stood for at phone width: 2, 3 or 4 covers per
    /// 300 pt. Wider windows fit more, so the user picks a density, not a count.
    @AppStorage("library.gridColumns") var gridColumns = 3

    @State var showingImporter = false
    /// This device's books, or the AudiobookShelf server's. Only offered once signed in.
    @AppStorage("library.source") var source: LibrarySource = .device
    var showsServer: Bool { source == .audiobookShelf && AudiobookShelfService.shared.isSignedIn && !blendsServer }
    /// Server audiobooks shown beside the Library's own (ADR 0002). Held here so flipping it
    /// redraws the shelf.
    @AppStorage(AudiobookShelfCatalog.enabledKey) var blendsServer = false
    @AppStorage(OnboardingView.completedKey) var onboardingCompleted = false
    @AppStorage(HardcoverService.Defaults.needsSignIn) var hardcoverNeedsSignIn = false
    /// Whether the Collections screen is pushed, from the strip's See All, and what it opened.
    @State var showsAllCollections = false
    @State var collectionFromAll: CollectionModel?
    /// What the phone's shelf was last put on. Read it through `shownSection`.
    @State var section: ShelfSection = .books
    @State var openedWanted: WantedBook?
    let catalog = AudiobookShelfCatalog.shared
    /// Selection mode: taps toggle books instead of opening them, and the toolbar offers
    /// mark-read / mark-unread / delete for the whole selection.
    @State var selecting = false
    @State var selectedIDs: Set<UUID> = []
    @Environment(\.accessibilityReduceMotion) var reduceMotion
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.horizontalSizeClass) var horizontalSizeClass
    @Environment(\.isFoldSplit) var isFoldSplit
    // Dependency injection initializer to enable previews/tests to control state
    init(audiobookManager: AudiobookManager, collection: CollectionModel? = nil) {
        self.audiobookManager = audiobookManager
        _libraryShelf = State(initialValue: LibraryShelf(of: audiobookManager))
        opensOnCollection = collection != nil
        _collectionForDetail = State(initialValue: collection)
    }

    @MainActor
    init(collection: CollectionModel? = nil) {
        self.init(audiobookManager: AudiobookManager.shared, collection: collection)
    }

    /// The filtered shelf and its collections. Cheap to read: see `LibraryShelf`.
    var shelf: LibraryShelf.Content {
        libraryShelf.content(for: LibraryShelf.Key(
            filter: filterOption, person: person, sort: sortOption,
            library: audiobookManager.libraryVersion, showsServerBooks: blendsServer
        ))
    }

    var screenTitle: String { NSLocalizedString("Library", comment: "Library navigation title") }

    // MARK: - Actions
    func playAndPresent(_ audiobook: AudiobookModel) {
        withHapticFeedback(.medium) {}
        let audio = GlobalAudioManager.shared
        audio.loadAudiobook(audiobook)
        audio.startPlaybackAfterOpeningBook()
        playerRouter?.present(audiobook)
    }

    /// The book-actions menu closures, wired to this screen's own alert/sheet state so the
    /// menu can be shown from the grid, the list rows and the detail screen alike.
    var bookActions: BookActions {
        BookActions(
            edit: { audiobookToEdit = $0 },
            linkHardcover: { audiobookForHardcover = $0 },
            addToCollection: { openCollectionPicker(for: [$0]) },
            linkServer: { audiobookForServerLink = $0 },
            delete: { activeAlert = .confirmDelete($0) }
        )
    }

    // MARK: - Import Handler (delegates to manager's queue w/ progress)
    private func handleImport(urls: [URL]) {
        audiobookManager.handleImportRequest(urls: urls)
    }

    @ToolbarContentBuilder
    var importToolbarItem: some ToolbarContent {
        ToolbarItem(placement: .topBarTrailing) {
            ImportMenu {
                showingImporter = true
            } onAudiobookShelf: {
                source = .audiobookShelf
            } label: {
                Image(systemName: "plus")
                    .font(.system(size: 15, weight: .bold))
                    .foregroundStyle(.tint)
            }
            .accessibilityLabel(NSLocalizedString("Import Audiobook", comment: "Import button accessibility label"))
            .accessibilityIdentifier(AccessibilityIdentifiers.Library.importButton)
        }
    }

    /// Lifted out of `body`: the search field, the list/grid switch and the navigation
    /// modifiers together were more than the type checker would solve inline.
    private var libraryContent: some View {
        let shelf = shelf
        return shelfView(shelf)
        .background(PageBackground())
        .navigationTitle(screenTitle)
        .navigationBarTitleDisplayMode(.large)
        .toolbar(isWide ? .hidden : .visible, for: .navigationBar)
        .toolbar { libraryToolbar(shelf.books) }
        // A swipe can delete the last book while selecting; nothing is left to select.
        .onChange(of: shelf.books.isEmpty) { _, empty in
            if empty { endSelecting() }
        }
        // A filter change or a played book can take selected books off the shelf; bulk actions
        // must not reach books the listener can no longer see.
        .onChange(of: shelf.books.map(\.id)) { _, ids in
            selectedIDs.formIntersection(ids)
        }
        .navigationDestination(item: $audiobookForDetail) { BookDetailView(audiobook: $0, actions: bookActions) }
        .onChange(of: playerRouter?.requestedPage) { openRequestedPage() }
        .navigationDestination(isPresented: $showsUpNext) { upNext }
        .navigationDestination(isPresented: $showsLibrarian) { LibrarianView() }
        // Switched off in Settings while its page was open here.
        .onChange(of: isLibrarianOn) { _, isOn in if !isOn { showsLibrarian = false } }
        .navigationDestination(item: $collectionForDetail) { collectionDetail($0) }
        .navigationDestination(isPresented: $showsAllCollections) { allCollections }
        .onChange(of: audiobookManager.audiobooks.count, initial: true) { _, count in
            LongPressBookTip.bookCount = count
        }
        .onAppear {
            // Fetch audiobooks when the view first appears
            if audiobookManager.audiobooks.isEmpty && !audiobookManager.isLoadingLibrary {
                audiobookManager.fetchAudiobooks()
            }
        }
        // Rerun whenever what the catalogue depends on changes: the switch, the account, the
        // server library picked on the AudiobookShelf shelf.
        // Cheap when the stored copy is fresh: only a stale one goes back to the server.
        .task(id: catalogKey) { await catalog.refresh() }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active { Task { await catalog.refresh() } }
        }
        // Backfill: links made before the series lookup existed have no series on them. Each
        // book is asked about once — `seriesChecked` keeps this from running again.
        .task { await HardcoverService.shared.refreshSeries(for: audiobookManager.audiobooks) }
    }

    private func shelfView(_ shelf: LibraryShelf.Content) -> some View {
        // iPhone Duo around its fold (design 9a): see LibraryView+Fold.swift.
        FoldSplit {
            foldPicks(shelf)
        } secondary: {
            foldShelf(shelf)
        } fallback: {
            fullShelf(shelf)
        }
        .modifier(LibraryRefresh())
        .wantedBookSheet($openedWanted)
    }

    /// The Library's audiobooks and the server's beside them, whatever the filter.
    private var everyEntry: [LibraryEntry] {
        let server = catalog.unjoined(linked: AudiobookShelfService.shared.libraryBooks)
        return visibleAudiobooks.map(LibraryEntry.book) + server.map(LibraryEntry.server)
    }

    /// Apart from `body`, whose modifiers are already as many as the type checker takes.
    private var stack: some View {
        NavigationStack {
            libraryContent
        }
        .modifier(AudiobookDropTarget(manager: audiobookManager))
        .sheet(item: $audiobookToEdit) { AudiobookEditView(audiobook: $0) }
        .sheet(isPresented: $showingPeople) {
            LibraryPeopleView(entries: everyEntry) { person = $0 }
        }
        .sheet(isPresented: $showingUpNextSheet) { UpNextView(onOpen: nil) }
    }

    var body: some View {
        stack
        // On the stack, not the shelf: screens it pushes (a series, an author) read the
        // environment of the stack, and tapping a downloaded book there must still play it.
        .environment(\.audiobookShelfPlay, AudiobookShelfAction { playAndPresent($0) })
        .environment(\.audiobookShelfAddToCollection, AudiobookShelfAction { openCollectionPicker(for: [$0]) })
        // Here rather than on the server shelf: a stream started from a book's detail screen
        // can fail too. On the stack, apart from the screen's own alert slot.
        .alert(
            AudiobookShelfService.shared.problem?.title ?? "",
            isPresented: Binding(
                get: { AudiobookShelfService.shared.problem != nil },
                set: { if !$0 { AudiobookShelfService.shared.problem = nil } }
            ),
            presenting: AudiobookShelfService.shared.problem
        ) { _ in
            Button(NSLocalizedString("OK", comment: "OK button"), role: .cancel) {}
        } message: { problem in
            Text(problem.message)
        }
        .sheet(isPresented: $showingImporter) {
            DocumentPickerView { urls in
                showingImporter = false
                handleImport(urls: urls)
            }
            .ignoresSafeArea()
        }
        .sheet(item: $audiobookForHardcover) { audiobook in
            HardcoverBookPickerView(audiobook: audiobook)
        }
        .sheet(item: $audiobookForServerLink) { AudiobookShelfLinkPickerView(audiobook: $0) }
        .sheet(isPresented: $showingCollectionPicker, onDismiss: { booksForCollectionPicker = [] }) {
            CollectionPickerView(books: booksForCollectionPicker)
        }
        .onChange(of: collectionPrompt?.id, initial: true) { _, _ in
            offerCollectionPromptIfIdle()
        }
        .onChange(of: mergePrompt?.id, initial: true) { _, _ in
            guard let prompt = mergePrompt else {
                if case .merge = activeAlert { activeAlert = nil }
                return
            }
            // One runloop hop: the offer is raised in the same main-actor update that clears the
            // import overlay and rebuilds the list, and SwiftUI can drop a modal requested inside
            // that. Asking on the next tick lets the view settle first.
            Task { @MainActor in
                guard mergePrompt?.id == prompt.id else { return }
                activeAlert = .merge(prompt)
            }
        }
        .onChange(of: importErrorMessage, initial: true) { _, message in
            if let message {
                activeAlert = .importFailed(message)
            } else if case .importFailed = activeAlert {
                activeAlert = nil
            }
        }
        .alert(
            activeAlert?.title ?? "",
            isPresented: Binding(
                get: { activeAlert != nil },
                set: { if !$0 { dismissActiveAlert() } }
            ),
            presenting: activeAlert,
            actions: alertActions,
            message: alertMessage
        )
    }
}

/// Pulling down reads the Library and the servers' audiobooks again. Each list has it for itself:
/// on the stack, every screen opened from there had it too, and pulling an audiobook's page down
/// looked like reloading that audiobook.
struct LibraryRefresh: ViewModifier {
    func body(content: Content) -> some View {
        content.refreshable {
            withAnimation(.easeInOut(duration: 0.5)) {
                AudiobookManager.shared.fetchAudiobooks()
            }
            await AudiobookShelfCatalog.shared.refresh(force: true)
            await WantedBooks.shared.syncHardcover(force: true)
        }
    }
}
