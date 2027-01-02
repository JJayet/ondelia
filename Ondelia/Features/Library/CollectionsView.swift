import AudiobookShelfClient
import SwiftUI

/// Every Collection, pushed from the Library strip's See All (design 8b): a scope filter,
/// search, a sort, and the list or grid. Server collections and series with no Collection yet
/// go last, under their own label: nothing of theirs is in the Library.
///
/// iPhone Duo around its fold (design 10b): list on the left, the picked Collection on the
/// right; a tap swaps the right half instead of pushing.
struct CollectionsView<MenuContent: View, Detail: View>: View {
    let groups: [CollectionGroup]
    let serverOnly: [AudiobookShelfAPI.Series]
    let onOpen: (CollectionGroup) -> Void
    @ViewBuilder let menu: (CollectionGroup) -> MenuContent
    /// The Collection's own screen, shown as the right half.
    @ViewBuilder let detail: (CollectionGroup) -> Detail

    @State private var scope: Scope = .all
    @State private var query = ""
    @State private var openedServerSeries: AudiobookShelfAPI.Series?
    @AppStorage("collections.sort") private var sort: Sort = .recent
    @AppStorage("collections.viewMode") private var viewMode: LibraryView.ViewMode = .list
    /// The Library's grid density, so a collection is the size of a book beside it.
    @AppStorage("library.gridColumns") private var gridColumns = 3
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.isFoldSplit) private var isFoldSplit
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    /// The right half's Collection; the first one listed until a row is tapped.
    @State private var pickedID: UUID?

    enum Scope: CaseIterable {
        case all, mine, series, server

        var title: String {
            switch self {
            case .all: String(localized: "collections.scope.all", defaultValue: "All", comment: "Collections filter: every collection")
            case .mine: String(localized: "collections.scope.mine", defaultValue: "Mine", comment: "Collections filter: hand-made collections")
            case .series: String(localized: "collections.scope.series", defaultValue: "Series", comment: "Collections filter: Hardcover series")
            case .server: String(localized: "collections.scope.server", defaultValue: "Server", comment: "Collections filter: AudiobookShelf series and collections")
            }
        }
    }

    enum Sort: String, CaseIterable {
        case name, recent, progress

        var title: String {
            switch self {
            case .name: NSLocalizedString("Name", comment: "Collections sort: by name")
            case .recent: NSLocalizedString("Recent", comment: "Collections sort: in progress, then recently played")
            case .progress: NSLocalizedString("Progress", comment: "Collections sort: most listened first")
            }
        }
    }

    @MainActor
    static func scope(of group: CollectionGroup) -> Scope {
        if group.serverSeries != nil { return .server }
        return group.isSeries ? .series : .mine
    }

    /// All and Mine, then those that hold something: no Server without one.
    private var scopes: [Scope] { Scope.allCases.filter { $0 == .all || $0 == .mine || count($0) > 0 } }

    /// The one picked, for as long as it is offered.
    private var shownScope: Scope { scopes.contains(scope) ? scope : .all }

    private var columns: Int { LibraryView.gridColumns(for: gridColumns, at: dynamicTypeSize) }

    private func matches(_ name: String) -> Bool {
        query.isEmpty || name.localizedStandardContains(query)
    }

    private var shownGroups: [CollectionGroup] {
        // Read once: it goes through all of them.
        let scope = shownScope
        let shown = groups.filter { (scope == .all || Self.scope(of: $0) == scope) && matches($0.name) }
        switch sort {
        case .name: return shown.sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
        case .recent: return shown.sorted(by: CollectionGroup.byRecent)
        case .progress: return shown.sorted { $0.progressFraction > $1.progressFraction }
        }
    }

    private var shownServerOnly: [AudiobookShelfAPI.Series] {
        shownScope == .all || shownScope == .server ? serverOnly.filter { matches($0.name) } : []
    }

    private func count(_ scope: Scope) -> Int {
        switch scope {
        case .all: groups.count + serverOnly.count
        case .server: groups.filter { Self.scope(of: $0) == .server }.count + serverOnly.count
        default: groups.filter { Self.scope(of: $0) == scope }.count
        }
    }

    private var picked: CollectionGroup? {
        shownGroups.first { $0.id == pickedID } ?? shownGroups.first
    }

    private func open(_ group: CollectionGroup) {
        if isFoldSplit { pickedID = group.id } else { onOpen(group) }
    }

    var body: some View {
        FoldSplit {
            ScrollView {
                // The navigation bar's search drawer would run across the fold.
                CollectionSearchField(query: $query)
                    .padding(.horizontal, 16)
                    .padding(.vertical, 12)
                collections
            }
        } secondary: {
            if let picked {
                detail(picked).id(picked.id)
            } else if !shownServerOnly.isEmpty {
                ServerOnlyLabel(count: shownServerOnly.count).frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                NoCollectionsView(query: query)
            }
        } fallback: {
            ScrollView { collections }
                .searchable(
                    text: $query,
                    placement: .navigationBarDrawer(displayMode: .always),
                    prompt: NSLocalizedString("Search Collections", comment: "Collections screen: search field prompt")
                )
        }
        .background(PageBackground())
        .navigationTitle(NSLocalizedString("Collections", comment: "Section title for collections"))
        .navigationBarTitleDisplayMode(.large)
        // State, not a value link: this screen is a state-driven destination, and a value pushed
        // from it lands under it on the stack, with the state-driven screens pushed again on top.
        .navigationDestination(item: $openedServerSeries) { series in
            let library = AudiobookShelfService.shared.primary?.library ?? ""
            AudiobookShelfSeriesView(series: series, library: library)
                .environment(\.audiobookShelfLibrary, library)
        }
    }

    private var collections: some View {
        VStack(alignment: .leading, spacing: 0) {
            Picker(NSLocalizedString("Filter", comment: "Search filter picker label"), selection: Binding(get: { shownScope }, set: { scope = $0 })) {
                ForEach(scopes, id: \.self) { scope in
                    Text(verbatim: "\(scope.title) \(count(scope))").tag(scope)
                }
            }
            .pickerStyle(.segmented)
            .padding(.horizontal, 16)
            .padding(.bottom, 14)

            sortBar.padding(.horizontal, 20).padding(.bottom, 6)

            if shownGroups.isEmpty && shownServerOnly.isEmpty {
                NoCollectionsView(query: query).padding(.top, 40)
            } else if viewMode == .grid {
                grid
            } else {
                list
            }
        }
        .padding(.bottom, 24)
    }

    private var sortBar: some View {
        HStack(spacing: 8) {
            Menu {
                Picker(NSLocalizedString("Sort by", comment: "Search sort picker label"), selection: $sort) {
                    ForEach(Sort.allCases, id: \.self) { Text($0.title).tag($0) }
                }
            } label: {
                HStack(spacing: 6) {
                    Text(NSLocalizedString("Sort:", comment: "Collections screen: label before the sort choice"))
                        .foregroundStyle(Color.quietText)
                    Text(sort.title)
                    Image(systemName: "chevron.down")
                        .scaledSymbol(9, weight: .bold)
                        .foregroundStyle(Color.quietText)
                        .accessibilityHidden(true)
                }
                .scaledFont(13, weight: .medium)
                .foregroundStyle(.primary)
                .frame(minHeight: 44)
                .contentShape(Rectangle())
            }

            Spacer(minLength: 0)

            Picker(NSLocalizedString("View", comment: "Collections screen: list or grid"), selection: $viewMode) {
                ForEach([LibraryView.ViewMode.list, .grid], id: \.self) { mode in
                    Image(systemName: mode.icon).accessibilityLabel(mode.displayName).tag(mode)
                }
            }
            .pickerStyle(.segmented)
            .frame(width: 76)
        }
        .animation(reduceMotion ? nil : .easeInOut(duration: 0.2), value: viewMode)
    }

    private var list: some View {
        LazyVStack(alignment: .leading, spacing: 0) {
            ForEach(shownGroups) { group in
                let isShown = isFoldSplit && picked?.id == group.id
                Button {
                    withHapticFeedback { open(group) }
                } label: {
                    CollectionRowView(group: group)
                }
                .buttonStyle(.plain)
                // The row the right half shows.
                .background {
                    if isShown {
                        RoundedRectangle(cornerRadius: 16, style: .continuous)
                            .fill(.tint.opacity(0.12))
                            .padding(.horizontal, -8)
                    }
                }
                .accessibilityAddTraits(isShown ? .isSelected : [])
                .contextMenu { menu(group) }
                Divider()
            }
            if !shownServerOnly.isEmpty { ServerOnlyLabel(count: shownServerOnly.count) }
            ForEach(shownServerOnly) { series in
                Button {
                    withHapticFeedback { openedServerSeries = series }
                } label: {
                    ServerOnlyCollectionRowView(series: series)
                }
                .buttonStyle(.plain)
                .audiobookShelfDownloadAllMenu(.series(series), name: series.name)
                Divider()
            }
        }
        .padding(.horizontal, 20)
    }

    private var grid: some View {
        let spacing: CGFloat = columns >= 4 ? 10 : 16
        return LazyVGrid(
            columns: [GridItem(.adaptive(minimum: 300 / CGFloat(columns)), spacing: spacing)],
            alignment: .leading,
            spacing: spacing
        ) {
            ForEach(shownGroups) { group in
                CollectionGridItemView(group: group, columns: columns) { open(group) }
                    .contextMenu { menu(group) }
            }
            if !shownServerOnly.isEmpty {
                Section {
                    ForEach(shownServerOnly) { series in
                        ServerOnlyCollectionGridItemView(series: series, columns: columns) { openedServerSeries = series }
                    }
                } header: {
                    ServerOnlyLabel(count: shownServerOnly.count)
                }
            }
        }
        .padding(.horizontal, 16)
    }
}
