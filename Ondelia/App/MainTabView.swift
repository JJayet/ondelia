import AudiobookShelfClient
import CoreSpotlight
import LibraryModels
import SwiftData
import SwiftUI
import UIKit

struct MainTabView: View {
    private let themeManager = ThemeManager.shared
    private let globalAudioManager = GlobalAudioManager.shared
    private let statistics = ReadingStatistics.shared
    private let audiobookManager = AudiobookManager.shared
    @State private var playerRouter = PlayerRouter()
    @State private var selectedTab = "library"
    @State private var searchText: String = ""
    /// Bumped when the Search tab is tapped while already shown; the search field takes focus.
    @State private var searchFocusRequest = 0
    @State private var showingImporter = false
    /// iPhone Duo laid out around its fold: the mini player is a row of the left half then.
    @State private var isFoldSplit = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    @AppStorage(OnboardingView.completedKey) private var onboardingCompleted = false

    var body: some View {
        // Applied once here: sheets and covers presented from the tabs inherit both, so no
        // other view sets them.
        themedTabs
            .presentsWhatsNew()
            .onGeometryChange(for: Bool.self) { FoldDivision.band(in: $0) != nil } action: { isFoldSplit = $0 }
            .environment(\.isFoldSplit, isFoldSplit)
            .preferredColorScheme(themeManager.currentTheme.colorScheme)
            .tint(themeManager.accentColor.color)
            .overlay(alignment: .top) {
                if let milestone = statistics.newlyUnlocked {
                    MilestoneToast(milestone: milestone) {
                        withAnimation { statistics.newlyUnlocked = nil }
                    }
                }
            }
            .animation(.spring(duration: 0.4), value: statistics.newlyUnlocked)
            // Over the tabs rather than presented by them: the player opens on top of it.
            .accessibilityHidden(isWelcoming)
            .overlay {
                ZStack {
                    if isWelcoming {
                        OnboardingView { finishWelcome(listeningTo: $0) }
                            .tint(themeManager.accentColor.color)
                            .transition(.opacity)
                    }
                }
                .animation(.easeOut(duration: 0.35), value: isWelcoming)
            }
    }

    private var isWelcoming: Bool { !onboardingCompleted && !OnboardingView.suppressed }

    /// Leaves the first launch for the Library, or for the player when there is an audiobook to
    /// start with.
    private func finishWelcome(listeningTo book: AudiobookModel?) {
        SkipLengthTip.isDue = true
        guard let book else {
            onboardingCompleted = true
            return
        }
        globalAudioManager.loadAudiobook(book)
        globalAudioManager.startPlaybackAfterOpeningBook()
        playerRouter.present(book)
        // The player comes up over the sea, which goes once out of sight. Where the player is a
        // pane of the tabs, the sea clears to show it.
        let delay: Duration = playerRouter.showPane == nil ? .seconds(1) : .zero
        Task {
            try? await Task.sleep(for: delay)
            onboardingCompleted = true
        }
    }

    @ViewBuilder
    private var themedTabs: some View {
        // Accessory modifier reserves an empty bar even with no content, so apply it only when
        // there is a mini player to put in it — a stopped book leaves one behind. Around the
        // fold the system would centre it on the crease; `FoldSplit` docks it instead.
        let showsMiniPlayer = globalAudioManager.showMiniPlayer && !isFoldSplit
        if #available(iOS 26.1, *) {
            tabs.tabViewBottomAccessory(isEnabled: showsMiniPlayer) { miniPlayer }
        } else if showsMiniPlayer {
            // 26.0 cannot switch the bar off, so the tabs are built again as it comes and goes.
            tabs.tabViewBottomAccessory { miniPlayer }
        } else {
            tabs
        }
    }

    @ViewBuilder
    private var miniPlayer: some View {
        if let book = globalAudioManager.currentAudiobook {
            MiniPlayerBar(morph: playerRouter.morph)
                .onTapGesture { withHapticFeedback { playerRouter.present(book) } }
                // The tap gesture is invisible to VoiceOver, which reaches the bar as a
                // container of buttons and would otherwise have no way to expand it.
                .accessibilityAction(
                    named: Text(NSLocalizedString("Open Player", comment: "Accessibility action: expand the mini player"))
                ) {
                    playerRouter.present(book)
                }
        }
    }

    /// Note for UI tests: a tab bar button surfaces only its localized label, whether the
    /// identifier is set here on the `Tab` or inside its `Label` — so the tests match on the
    /// label and launch the app in English.
    @ViewBuilder
    private var tabs: some View {
        // A custom binding: its setter also runs for a tap on the tab already selected.
        TabView(selection: Binding(get: { selectedTab }, set: { tab in
            if tab == selectedTab, tab == "search" { searchFocusRequest += 1 }
            selectedTab = tab
        })) {
            // No TabSection: on iPad's floating tab bar a section collapses to one entry that
            // only opens the sidebar, which hid Statistics.
            // Sidebar only (iPad landscape, Mac): the player as a pane, design 6a. Built in
            // regular width only: `.sidebarOnly` still surfaced the tab on the iPhone. No
            // badge: on the floating tab bar it would be a red dot.
            if horizontalSizeClass == .regular {
                Tab(value: "inProgress") {
                    NowPlayingView()
                } label: {
                    Label(NSLocalizedString("In Progress", comment: "Filter: books in progress"), systemImage: "play.fill")
                }
                .tabPlacement(.sidebarOnly)
            }

            Tab(value: "library") {
                LibraryView()
            } label: {
                Label(NSLocalizedString("Library", comment: "Library tab title"), systemImage: "books.vertical.fill")
            }
            .accessibilityIdentifier(AccessibilityIdentifiers.TabBar.libraryTab)

            Tab(value: "statistics") {
                StatisticsView(statistics: statistics)
            } label: {
                Label(NSLocalizedString("Statistics", comment: "Statistics view title"), systemImage: "chart.bar.fill")
            }
            .accessibilityIdentifier(AccessibilityIdentifiers.TabBar.statisticsTab)

            Tab(value: "settings") {
                SettingsView()
            } label: {
                Label(NSLocalizedString("Settings", comment: "Settings tab title"), systemImage: "gear")
            }
            .accessibilityIdentifier(AccessibilityIdentifiers.TabBar.settingsTab)

            Tab(
                NSLocalizedString("Search", comment: "Search book"),
                systemImage: "magnifyingglass",
                value: "search",
                role: .search
            ) {
                // Searchable inside: around the iPhone Duo's fold the view draws its own field.
                SearchView(query: $searchText, focusRequest: searchFocusRequest)
            }

            // One sidebar entry per collection, opening straight onto it.
            if horizontalSizeClass == .regular { collectionTabs }
        }
        .tabViewStyle(.sidebarAdaptable)
        // Minimized, the bar leaves the middle to the mini player: with none there it was a hole.
        .tabBarMinimizeBehavior(globalAudioManager.showMiniPlayer ? .onScrollDown : .never)
        // The design's sidebar (iPad landscape, Mac): the app's name up top, import at the
        // bottom, and the Hardcover sync state in the footer.
        .tabViewSidebarHeader {
            Text(verbatim: "Ondelia")
                .scaledFont(25, weight: .bold)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .tabViewSidebarBottomBar { SidebarFooterView { showingImporter = true } }
        .sheet(isPresented: $showingImporter) {
            DocumentPickerView { urls in
                showingImporter = false
                AudiobookManager.shared.handleImportRequest(urls: urls)
            }
            .ignoresSafeArea()
        }
        .environment(\.playerRouter, playerRouter)
        .onChange(of: playerRouter.requestedPage?.id) { _, id in
            if id != nil { selectedTab = "library" }
        }
        // Regular width shows the player as the Now Playing pane instead of a cover.
        .onChange(of: horizontalSizeClass, initial: true) { _, sizeClass in
            playerRouter.showPane = sizeClass == .regular ? { selectedTab = "inProgress" } : nil
            if sizeClass == .regular, playerRouter.presented != nil {
                playerRouter.presented = nil
                selectedTab = "inProgress"
            }
        }
        .background {
            PlayerPresenter(router: playerRouter, morphs: !reduceMotion) { bookID in
                PlayerSheetView(bookID: bookID)
                    .environment(\.playerRouter, playerRouter)
                    .tint(themeManager.accentColor.color)
                    .preferredColorScheme(themeManager.currentTheme.colorScheme)
                    #if DEBUG
                    .uiTestDynamicTypeSize()
                    #endif
            }
            .accessibilityHidden(true)
        }
        // A tapped Spotlight result names the book by its UUID.
        .onContinueUserActivity(CSSearchableItemActionType) { activity in
            guard let identifier = activity.userInfo?[CSSearchableItemActivityIdentifier] as? String,
                  let id = UUID(uuidString: identifier) else { return }
            openBook(id)
        }
        .onOpenURL { follow($0) }
        // Handoff from the watch player. Bonus on top of progress sync, so a missing book or a
        // malformed activity is simply ignored.
        .onContinueUserActivity(WatchHandoff.activityType) { activity in
            guard let id = WatchHandoff.bookID(from: activity.userInfo) else { return }
            openBook(id, at: activity.userInfo?[WatchHandoff.positionKey] as? Double)
        }
    }

    @TabContentBuilder<String>
    private var collectionTabs: some TabContent<String> {
        TabSection(NSLocalizedString("Collections", comment: "Section title for collections")) {
            ForEach(audiobookManager.collections, id: \.id) { collection in
                // A server series or collection counts the server's books, not only the
                // Library's: one joined book of sixteen reads as 16.
                let server = AudiobookShelfCatalog.shared.seriesByCollection[collection.id]
                Tab(value: "collection:\(collection.id.uuidString)") {
                    LibraryView(collection: collection)
                } label: {
                    Label(collection.name, systemImage: Self.sidebarIcon(collection, server: server))
                }
                .badge(max(collection.bookIDs.count, server?.books?.count ?? 0))
            }
        }
        .tabPlacement(.sidebarOnly)
    }

    // MARK: - Links

    /// Shows an audiobook in the player, moved to `position` when one is given.
    private func openBook(_ id: UUID, at position: TimeInterval? = nil) {
        selectedTab = "library"
        var descriptor = FetchDescriptor<AudiobookModel>(predicate: #Predicate { $0.id == id })
        descriptor.fetchLimit = 1
        guard let book = try? SwiftDataController.shared.context.fetch(descriptor).first else { return }
        globalAudioManager.loadAudiobook(book)
        if let position { globalAudioManager.seek(to: position) }
        playerRouter.present(book)
    }

    private func follow(_ url: URL) {
        // "Open in Ondelia" from Files, Mail or AirDrop hands over a file URL.
        guard !url.isFileURL else {
            selectedTab = "library"
            AudiobookManager.shared.handleImportRequest(urls: [url])
            return
        }
        // "isora" is the app's former name: links made then still open.
        guard let scheme = url.scheme?.lowercased(), ["ondelia", "isora"].contains(scheme) else { return }
        switch url.host {
        case "player":
            selectedTab = "library"
            if let book = globalAudioManager.currentAudiobook { playerRouter.present(book) }
        case "resume":
            // The watch complication's "Resume": the loaded book, else the last one played.
            selectedTab = "library"
            Task {
                guard let book = await PlaybackCommands.loadedBook() else { return }
                globalAudioManager.resumePlayback()
                playerRouter.present(book)
            }
        default:
            return
        }
    }
}

extension MainTabView {
    /// A series, Hardcover's or a server's, gets the shelf of books; a server collection the
    /// stack its Library card shows; a hand-made collection the folder.
    static func sidebarIcon(_ collection: CollectionModel, server: AudiobookShelfAPI.Series?) -> String {
        if let server { return server.isServerCollection ? "rectangle.stack" : "books.vertical" }
        return collection.isSeries ? "books.vertical" : "folder"
    }
}

/// The one activity type the watch publishes and the phone continues.
enum WatchHandoff {
    static let activityType = "io.jayet.Isora.listening"
    static let bookIDKey = "bookID"
    static let positionKey = "position"

    static func bookID(from userInfo: [AnyHashable: Any]?) -> UUID? {
        guard let raw = userInfo?[bookIDKey] as? String else { return nil }
        return UUID(uuidString: raw)
    }
}

/// Under the sidebar's tabs: the Hardcover sync state and the import button.
private struct SidebarFooterView: View {
    let onImport: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 5) {
                Text(verbatim: "Hardcover ·")
                    .scaledFont(11.5)
                    .foregroundStyle(.secondary)
                HardcoverStatusLine()
            }
            Button(action: onImport) {
                Label(NSLocalizedString("Import Files", comment: "Sidebar: import audiobook files"), systemImage: "square.and.arrow.down")
                    .scaledFont(13.5, weight: .medium)
            }
            .buttonStyle(.plain)
            .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 8)
        // The bar sits flush on the window edge on the Mac; without this the import row is cut.
        .padding(.top, 6)
        .padding(.bottom, 14)
    }
}
