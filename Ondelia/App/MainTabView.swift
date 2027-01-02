import AudiobookShelfClient
import CoreSpotlight
import LibraryModels
import SwiftData
import SwiftUI
import UIKit

struct MainTabView: View {
    private let themeManager = ThemeManager.shared
    let globalAudioManager = GlobalAudioManager.shared
    private let statistics = ReadingStatistics.shared
    let audiobookManager = AudiobookManager.shared
    @State var playerRouter = PlayerRouter()
    @State var selectedTab = "library"
    @AppStorage(LibrarianConversation.isOnKey) private var isLibrarianOn = true
    @State private var searchText: String = ""
    /// Bumped when the Search tab is tapped while already shown; the search field takes focus.
    @State private var searchFocusRequest = 0
    @State private var showingImporter = false
    /// iPhone Duo laid out around its fold: the mini player is a row of the left half then.
    @State var isFoldSplit = false
    @State private var librarianIcon: UIImage?
    @State private var isShortScreen = false
    @State private var windowTop: CGFloat = 0
    /// iPad's tabs are a sidebar, as opposed to a bar at the top.
    @State var showsSidebar = false
    @State var sidebarCovers = SidebarCovers()
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.horizontalSizeClass) var horizontalSizeClass
    @Environment(\.openWindow) private var openWindow
    @AppStorage(OnboardingView.completedKey) private var onboardingCompleted = false

    private var upNextCount: Int {
        PlayQueue.shared.books(in: audiobookManager.audiobooks, after: globalAudioManager.currentAudiobook).count
    }

    var body: some View {
        // Applied once here: sheets and covers presented from the tabs inherit both, so no
        // other view sets them.
        themedTabs
            .presentsWhatsNew()
            .presentsRecap(over: playerRouter)
            .onGeometryChange(for: Fold.self) { Fold(in: $0) } action: { old, new in
                // Under the player, the tabs are out of the window: no fold is found there.
                if new.isThere || new.width != old.width || playerRouter.presented == nil { isFoldSplit = new.isThere }
            }
            .environment(\.isFoldSplit, isFoldSplit)
            .onGeometryChange(for: Bool.self) { $0.isShortScreen } action: { isShortScreen = $0 }
            .environment(\.isShortScreen, isShortScreen)
            .onGeometryChange(for: CGFloat.self) { $0.safeAreaInsets.top } action: { windowTop = $0 }
            .environment(\.windowTop, windowTop)
            .preferredColorScheme(themeManager.currentTheme.colorScheme)
            .tint(themeManager.accentColor.color)
            .overlay(alignment: .top) {
                if let milestone = statistics.newlyUnlocked {
                    MilestoneToast(milestone: milestone) {
                        withAnimation { statistics.newlyUnlocked = nil }
                    }
                    // One that comes right after another is announced and stays as long.
                    .id(milestone.id)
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

    private struct Fold: Equatable {
        let isThere: Bool
        let width: CGFloat

        init(in geometry: GeometryProxy) {
            isThere = FoldDivision.band(in: geometry) != nil
            width = geometry.size.width + geometry.safeAreaInsets.leading + geometry.safeAreaInsets.trailing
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
                LibraryView().offersReadUndo().reportsSidebar($showsSidebar)
            } label: {
                Label(NSLocalizedString("Library", comment: "Library tab title"), systemImage: "books.vertical.fill")
            }
            .accessibilityIdentifier(AccessibilityIdentifiers.TabBar.libraryTab)

            if isLargeScreen {
                Tab(value: "wantToRead") {
                    WantToReadTabView().offersReadUndo().reportsSidebar($showsSidebar)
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
                        LibrarianTabView().offersReadUndo().reportsSidebar($showsSidebar)
                    } label: {
                        Label {
                            Text(NSLocalizedString("The Librarian", comment: "Who recommends books, in a conversation"))
                        } icon: {
                            if let librarianIcon { Image(uiImage: librarianIcon) } else { Image(systemName: "sparkles") }
                        }
                    }
                    .accessibilityIdentifier(AccessibilityIdentifiers.TabBar.librarianTab)
                }

                Tab(value: "upNext") {
                    UpNextTabView().offersReadUndo().reportsSidebar($showsSidebar)
                } label: {
                    Label(
                        NSLocalizedString("Up Next", comment: "Section title for the play queue"),
                        systemImage: "text.line.first.and.arrowtriangle.forward"
                    )
                }
                // On the bar at the top it would be a red dot.
                .badge(showsSidebar ? upNextCount : 0)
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

    var tabs: some View {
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
        .onChange(of: isLargeScreen, initial: true) { _, hasPage in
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
        .onChange(of: themeManager.accentColor, initial: true) { librarianIcon = LibrarianOrb.icon() }
        // The covers of the collections in the sidebar.
        .task(id: sidebarCoversKey) {
            if horizontalSizeClass == .regular { await sidebarCovers.draw(audiobookManager.collections) }
        }
        .background {
            PlayerPresenter(router: playerRouter, morphs: !reduceMotion) { bookID in
                PlayerSheetView(bookID: bookID)
                    .environment(\.playerRouter, playerRouter)
                    .tint(themeManager.accentColor.color)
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
            SearchView(query: $searchText, focusRequest: searchFocusRequest).offersReadUndo().reportsSidebar($showsSidebar)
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
}
