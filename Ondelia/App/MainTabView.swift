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
    @AppStorage(LibrarianConversation.isOnKey) private var isLibrarianOn = true
    @State private var searchText: String = ""
    /// Bumped when the Search tab is tapped while already shown; the search field takes focus.
    @State private var searchFocusRequest = 0
    @State private var showingImporter = false
    /// iPhone Duo laid out around its fold: the mini player is a row of the left half then.
    @State private var isFoldSplit = false
    @State private var isShortScreen = false
    /// iPad's tabs are a sidebar, as opposed to a bar at the top.
    @State private var showsSidebar = false
    @State private var sidebarCovers = SidebarCovers()
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    @Environment(\.openWindow) private var openWindow
    @AppStorage(OnboardingView.completedKey) private var onboardingCompleted = false

    var body: some View {
        // Applied once here: sheets and covers presented from the tabs inherit both, so no
        // other view sets them.
        themedTabs
            .presentsWhatsNew()
            .presentsRecap(over: playerRouter)
            .onGeometryChange(for: Bool.self) { FoldDivision.band(in: $0) != nil } action: { isFoldSplit = $0 }
            .environment(\.isFoldSplit, isFoldSplit)
            .onGeometryChange(for: Bool.self) { $0.isShortScreen } action: { isShortScreen = $0 }
            .environment(\.isShortScreen, isShortScreen)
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
        // The player comes up over the sea, which goes once out of sight.
        Task {
            try? await Task.sleep(for: .seconds(1))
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

    /// iPad and Mac, whose tabs are or can be a sidebar: Search comes first there, Settings last, and
    /// Up Next has a tab of its own.
    private var isLargeScreen: Bool { horizontalSizeClass == .regular && !isFoldSplit }

    /// Note for UI tests: a tab bar button surfaces only its localized label, whether the
    /// identifier is set here on the `Tab` or inside its `Label` — so the tests match on the
    /// label and launch the app in English.
    private var tabView: some View {
        TabView(selection: tabSelection) {
            // No TabSection around these: on iPad's floating tab bar a section collapses to one
            // entry that only opens the sidebar, which hid Statistics.
            if isLargeScreen { searchTab }

            Tab(value: "library") {
                LibraryView().reportsSidebar($showsSidebar)
            } label: {
                Label(NSLocalizedString("Library", comment: "Library tab title"), systemImage: "books.vertical.fill")
            }
            .accessibilityIdentifier(AccessibilityIdentifiers.TabBar.libraryTab)

            if isLargeScreen {
                Tab(value: "wantToRead") {
                    WantToReadTabView().reportsSidebar($showsSidebar)
                } label: {
                    Label(
                        NSLocalizedString("Want to Read", comment: "The books the listener wants and does not have yet"),
                        systemImage: "bookmark.fill"
                    )
                }
                .badge(showsSidebar ? WantedBooks.shared.books.count : 0)
                .accessibilityIdentifier(AccessibilityIdentifiers.TabBar.wantToReadTab)

                if isLibrarianOn {
                    Tab(value: "librarian") {
                        LibrarianTabView().reportsSidebar($showsSidebar)
                    } label: {
                        Label(NSLocalizedString("The Librarian", comment: "Who recommends books, in a conversation"), systemImage: "sparkles")
                    }
                    .accessibilityIdentifier(AccessibilityIdentifiers.TabBar.librarianTab)
                }

                Tab(value: "upNext") {
                    UpNextTabView().reportsSidebar($showsSidebar)
                } label: {
                    Label(
                        NSLocalizedString("Up Next", comment: "Section title for the play queue"),
                        systemImage: "text.line.first.and.arrowtriangle.forward"
                    )
                }
                // On the bar at the top it would be a red dot.
                .badge(showsSidebar ? PlayQueue.shared.books(in: audiobookManager.audiobooks).count : 0)
                .accessibilityIdentifier(AccessibilityIdentifiers.TabBar.upNextTab)
            }

            Tab(value: "statistics") {
                StatisticsView(statistics: statistics).reportsSidebar($showsSidebar)
            } label: {
                Label(NSLocalizedString("Statistics", comment: "Statistics view title"), systemImage: "chart.bar.fill")
            }
            .accessibilityIdentifier(AccessibilityIdentifiers.TabBar.statisticsTab)

            if !isLargeScreen {
                settingsTab
                searchTab
            }

            // One sidebar entry per collection, opening straight onto it.
            if horizontalSizeClass == .regular { collectionTabs }

            // A Mac has a window for them: see `SidebarFooterView`.
            if isLargeScreen, !Platform.isMac { settingsTab }
        }
        .tabViewStyle(.sidebarAdaptable)
    }

    /// A binding of its own: its setter also runs for a tap on the tab already selected.
    private var tabSelection: Binding<String> {
        Binding(get: { selectedTab }, set: { tab in
            // In the sidebar, Search stands for the field at the top of other apps' sidebars.
            if tab == "search", tab == selectedTab || showsSidebar { searchFocusRequest += 1 }
            selectedTab = tab
        })
    }

    private var tabs: some View {
        tabView
        // Minimized, the bar leaves the middle to the mini player: with none there it was a hole.
        .tabBarMinimizeBehavior(globalAudioManager.showMiniPlayer ? .onScrollDown : .never)
        // The design's sidebar (iPad landscape, Mac): the app's name up top, import at the
        // bottom, and the Hardcover sync state in the footer.
        .tabViewSidebarHeader {
            Text(verbatim: "Ondelia")
                .scaledFont(25, weight: .bold)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .tabViewSidebarBottomBar {
            SidebarFooterView(
                onImport: { showingImporter = true },
                onSettings: Platform.isMac ? { openWindow.settings() } : nil
            )
        }
        .sheet(isPresented: $showingImporter) {
            DocumentPickerView { urls in
                showingImporter = false
                AudiobookManager.shared.handleImportRequest(urls: urls)
            }
            .ignoresSafeArea()
        }
        .environment(\.playerRouter, playerRouter)
        .onChange(of: playerRouter.requestedPage) { _, page in
            guard let page else { return }
            let tab: String? = switch page {
            case .upNext where isLargeScreen: "upNext"
            case .librarian where isLargeScreen: "librarian"
            default: nil
            }
            // Without a tab of its own, the Library pushes it.
            selectedTab = tab ?? "library"
            if tab != nil { playerRouter.requestedPage = nil }
        }
        .onChange(of: isLargeScreen || isFoldSplit || isShortScreen, initial: true) { _, hasPage in
            playerRouter.hasUpNextPage = hasPage
        }
        // iPhone Duo folded, or a window made narrow: the tab may be gone.
        .onChange(of: isLargeScreen, initial: true) { _, isLarge in
            let isGone = isLarge
                ? Platform.isMac && selectedTab == "settings"
                : ["upNext", "wantToRead", "librarian"].contains(selectedTab) || (horizontalSizeClass != .regular && selectedTab.hasPrefix("collection:"))
            if isGone { selectedTab = "library" }
        }
        // Switched off in the Mac's Settings window, or on another device.
        .onChange(of: isLibrarianOn) { _, isOn in
            if !isOn, selectedTab == "librarian" { selectedTab = "library" }
        }
        // The covers of the collections in the sidebar.
        .task(id: sidebarCoversKey) {
            if horizontalSizeClass == .regular { await sidebarCovers.draw(audiobookManager.collections) }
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

    private var searchTab: some TabContent<String> {
        Tab(
            NSLocalizedString("Search", comment: "Search book"),
            systemImage: "magnifyingglass",
            value: "search",
            role: .search
        ) {
            // Searchable inside: around the iPhone Duo's fold the view draws its own field.
            SearchView(query: $searchText, focusRequest: searchFocusRequest).reportsSidebar($showsSidebar)
        }
    }

    private var settingsTab: some TabContent<String> {
        Tab(value: "settings") {
            SettingsView().reportsSidebar($showsSidebar)
        } label: {
            Label(NSLocalizedString("Settings", comment: "Settings tab title"), systemImage: "gear")
        }
        .accessibilityIdentifier(AccessibilityIdentifiers.TabBar.settingsTab)
    }

    /// What the covers in the sidebar depend on.
    private var sidebarCoversKey: [Int] {
        [audiobookManager.libraryVersion, CoverRevision.shared.value, horizontalSizeClass == .regular ? 1 : 0]
    }

    @TabContentBuilder<String>
    private var collectionTabs: some TabContent<String> {
        TabSection(NSLocalizedString("Collections", comment: "Section title for collections")) {
            ForEach(audiobookManager.collections, id: \.id) { collection in
                // A server series or collection counts the server's books, not only the
                // Library's: one joined book of sixteen reads as 16.
                let server = AudiobookShelfCatalog.shared.seriesByCollection[collection.id]
                Tab(value: "collection:\(collection.id.uuidString)") {
                    LibraryView(collection: collection).reportsSidebar($showsSidebar)
                } label: {
                    if let cover = sidebarCovers[collection] {
                        Label { Text(collection.name) } icon: { Image(uiImage: cover) }
                    } else {
                        Label(collection.name, systemImage: Self.sidebarIcon(collection, server: server))
                    }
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

private extension View {
    /// Whether the tabs are a sidebar at the moment, which only what a tab shows can tell.
    func reportsSidebar(_ isSidebar: Binding<Bool>) -> some View { modifier(SidebarReader(isSidebar: isSidebar)) }
}

private struct SidebarReader: ViewModifier {
    @Binding var isSidebar: Bool
    @Environment(\.tabBarPlacement) private var placement

    func body(content: Content) -> some View {
        content.onChange(of: placement, initial: true) { _, placement in
            isSidebar = placement == .sidebar
        }
    }
}

/// Under the sidebar's tabs: the Hardcover sync state, the import button and, on a Mac, Settings.
private struct SidebarFooterView: View {
    let onImport: () -> Void
    let onSettings: (() -> Void)?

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
            .foregroundStyle(.secondary)
            if let onSettings {
                Button(action: onSettings) {
                    Label(NSLocalizedString("Settings", comment: "Settings tab title"), systemImage: "gear")
                        .scaledFont(13.5, weight: .medium)
                }
                .accessibilityIdentifier(AccessibilityIdentifiers.TabBar.settingsTab)
            }
        }
        .buttonStyle(.plain)
        .frame(maxWidth: .infinity, alignment: .leading)
        // Under the rows above, which the system insets and this bar it does not.
        .padding(.horizontal, Platform.isMac ? 8 : 34)
        // The bar sits flush on the window edge on the Mac; without this the import row is cut.
        .padding(.top, 6)
        .padding(.bottom, 14)
    }
}
