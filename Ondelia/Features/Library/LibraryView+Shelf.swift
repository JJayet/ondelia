import SwiftUI

// MARK: - Over the shelf, and its two segments (design 19)
extension LibraryView {
    func shelfTop(_ shelf: LibraryShelf.Content) -> some View {
        LibraryTopView(
            layout: isFoldSplit ? .fold : isWide ? .wide : .phone,
            entries: shelf.continueReading,
            queued: queuedBooks,
            books: shelf.visible,
            onOpen: { audiobookForDetail = $0 },
            onPlay: playAndPresent,
            onShowUpNext: { playerRouter?.openUpNext() },
            onShowLibrarian: { playerRouter?.openLibrarian() }
        )
    }

    /// The segments under what to pick up.
    enum ShelfSection { case books, collections, wanted }

    /// The one that can be shown: selecting acts on audiobooks, so it goes back to them, and iPad and Mac
    /// have a tab for Want to Read.
    func shownSection(_ shelf: LibraryShelf.Content) -> ShelfSection {
        switch section {
        case _ where selecting: .books
        case .collections where !hasCollections(shelf.groups): .books
        case .wanted where hasUpNextTab: .books
        case let section: section
        }
    }

    /// Books, Collections, "Want to Read · 3" and the sort.
    func shelfBar(_ shelf: LibraryShelf.Content) -> some View {
        let shown = shownSection(shelf)
        return VStack(alignment: .leading, spacing: 9) {
            HStack(spacing: 0) {
                segment(NSLocalizedString("Books", comment: "Library segment: the audiobooks"), .books, shown: shown)
                if hasCollections(shelf.groups) {
                    segment(NSLocalizedString("Collections", comment: "Section title for collections"), .collections, shown: shown)
                        .accessibilityIdentifier(AccessibilityIdentifiers.Library.collectionsSegment)
                }
                if !hasUpNextTab {
                    segment(wantedTitle, .wanted, shown: shown)
                        .accessibilityIdentifier(AccessibilityIdentifiers.WantToRead.segment)
                }
                Spacer(minLength: 0)
                if shown != .wanted {
                    if Platform.isMac, hasUpNextTab { viewModeToggle }
                    LibrarySortMenu(
                        viewModes: hasUpNextTab ? LibraryView.ViewMode.allCases : [.grid, .list],
                        viewMode: $viewMode, sortOption: $sortOption, filterOption: $filterOption,
                        gridColumns: $gridColumns, onBrowsePeople: { showingPeople = true }
                    )
                }
            }
            if shown != .wanted { activeFilters }
        }
    }

    private var wantedTitle: String {
        let name = NSLocalizedString("Want to Read", comment: "The books the listener wants and does not have yet")
        let count = WantedBooks.shared.books.count
        return count == 0 ? name : "\(name) · \(count)"
    }

    /// A Mac's shelf as covers or as columns, a click apart.
    private var viewModeToggle: some View {
        let other: ViewMode = viewMode == .grid ? .table : .grid
        return Button {
            withHapticFeedback { withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.3)) { viewMode = other } }
        } label: {
            Image(systemName: other.icon)
                .font(.system(size: 16, weight: .semibold))
                .accentText()
                .frame(width: 44, height: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(String(
            format: NSLocalizedString("Show %@", comment: "Switch library view; argument is the mode name"), other.displayName
        ))
        .accessibilityIdentifier(AccessibilityIdentifiers.Library.viewModeToggle)
    }

    private func segment(_ name: String, _ section: ShelfSection, shown: ShelfSection) -> some View {
        let isSelected = section == shown
        return Button {
            withHapticFeedback {
                withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.2)) { self.section = section }
            }
        } label: {
            Text(name)
                .scaledFont(14.5, weight: .semibold)
                .foregroundStyle(isSelected ? .primary : .secondary)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
                .padding(.horizontal, 13)
                .frame(minHeight: 44)
                .background(isSelected ? Color.calmFill : .clear, in: Capsule())
                .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    /// What the shelf is narrowed to, each a tap away from everything again.
    @ViewBuilder
    private var activeFilters: some View {
        if filterOption != .all || person != nil {
            HStack(spacing: 9) {
                if filterOption != .all {
                    LibraryFilterChip(name: filterOption.displayName, hint: NSLocalizedString("Shows all audiobooks again", comment: "Library: removes the filter")) {
                        filterOption = .all
                    }
                }
                if let person {
                    LibraryFilterChip(name: person.name, hint: NSLocalizedString("Shows everyone’s audiobooks again", comment: "Library: removes the author or narrator filter")) {
                        self.person = nil
                    }
                }
            }
        }
    }

    /// Two tiles a row, or as many as fit on iPad and Mac, and at the end the way to the screen that
    /// manages them all.
    func shelfCollections(_ shelf: LibraryShelf.Content) -> some View {
        let columns = hasUpNextTab
            ? [GridItem(.adaptive(minimum: 180), spacing: 14)]
            : [GridItem(.flexible(), spacing: 12), GridItem(.flexible())]
        return VStack(spacing: 14) {
            LazyVGrid(columns: columns, spacing: 12) {
                ForEach(shelf.recentGroups) { group in
                    CollectionTileView(group: group, onOpen: { collectionForDetail = group.collection }, width: nil)
                        .contextMenu { collectionMenu(group) }
                }
                ForEach(displayOnlyServerCollections) { AudiobookShelfSeriesTile(series: $0, width: nil) }
            }
            Button(NSLocalizedString("See All", comment: "Library: open the Collections screen")) {
                withHapticFeedback { showsAllCollections = true }
            }
            .scaledFont(14.5, weight: .semibold)
            .accentText()
            .buttonStyle(.plain)
            .frame(minHeight: 44)
            .accessibilityIdentifier(AccessibilityIdentifiers.Library.seeAllCollections)
        }
    }

    /// The player asked for its audiobook's page, for Up Next or for the Librarian: over the shelf, whatever was pushed
    /// on it.
    func openRequestedPage() {
        // The sidebar's collections are Libraries too, and on a large screen the other two have a tab of their own.
        guard !opensOnCollection, let page = playerRouter?.requestedPage,
              ![.upNext, .librarian].contains(page) || !hasUpNextTab else { return }
        playerRouter?.requestedPage = nil
        collectionForDetail = nil
        showsAllCollections = false
        switch page {
        case .book(let book):
            showsUpNext = false
            showsLibrarian = false
            audiobookForDetail = book
        case .upNext:
            audiobookForDetail = nil
            showsLibrarian = false
            showsUpNext = true
        case .librarian:
            audiobookForDetail = nil
            showsUpNext = false
            showsLibrarian = true
        }
    }
}

/// How the shelf is ordered, narrowed and drawn.
struct LibrarySortMenu: View {
    let viewModes: [LibraryView.ViewMode]
    @Binding var viewMode: LibraryView.ViewMode
    @Binding var sortOption: LibraryView.SortOption
    @Binding var filterOption: LibraryView.FilterOption
    @Binding var gridColumns: Int
    let onBrowsePeople: () -> Void

    var body: some View {
        Menu {
            Picker(NSLocalizedString("Sort by", comment: "Search sort picker label"), selection: $sortOption) {
                ForEach(LibraryView.SortOption.allCases, id: \.self) { Text($0.displayName) }
            }
            .pickerStyle(.inline)
            Picker(NSLocalizedString("Filter", comment: "Search filter picker label"), selection: $filterOption) {
                ForEach(LibraryView.FilterOption.allCases, id: \.self) { Text($0.displayName) }
            }
            .pickerStyle(.menu)
            Button(
                NSLocalizedString("Author or Narrator…", comment: "Library filter: pick a person"),
                systemImage: "person",
                action: onBrowsePeople
            )
            Divider()
            Picker(NSLocalizedString("View", comment: "Collections screen: list or grid"), selection: $viewMode) {
                ForEach(viewModes, id: \.self) { Label($0.displayName, systemImage: $0.icon) }
            }
            .pickerStyle(.menu)
            if viewMode == .grid {
                Picker(NSLocalizedString("Grid density", comment: "Grid density menu title"), selection: $gridColumns) {
                    ForEach(LibraryView.gridDensityChoices, id: \.self) { Text(LibraryView.gridDensityName($0)) }
                }
                .pickerStyle(.menu)
            }
        } label: {
            Image(systemName: "arrow.up.arrow.down")
                .font(.system(size: 16, weight: .semibold))
                .accentText()
                .frame(width: 44, height: 44)
                .contentShape(Rectangle())
        }
        .accessibilityLabel(NSLocalizedString("Sort by", comment: "Search sort picker label"))
        .accessibilityValue(sortOption.displayName)
        .accessibilityIdentifier(AccessibilityIdentifiers.Library.sortButton)
    }
}

/// A filter in force; a tap removes it.
struct LibraryFilterChip: View {
    let name: String
    let hint: String
    let onRemove: () -> Void
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        Button {
            withHapticFeedback {
                withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.2)) { onRemove() }
            }
        } label: {
            HStack(spacing: 6) {
                Text(name).lineLimit(1)
                Image(systemName: "xmark").font(.system(size: 9, weight: .bold)).opacity(0.6)
            }
            .accentText()
            .glassPill(height: 34, tinted: true)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(name)
        .accessibilityHint(hint)
    }
}
