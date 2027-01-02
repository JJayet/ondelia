import LibraryModels
import SwiftUI
import TipKit

// MARK: - List / Grid content
extension LibraryView {
    /// Books stacked to play next, in queue order.
    var queuedBooks: [AudiobookModel] {
        PlayQueue.shared.books(in: visibleAudiobooks, after: GlobalAudioManager.shared.currentAudiobook)
    }

    /// How far the shelf stands from the edges.
    var shelfMargin: CGFloat { hasUpNextTab ? WideLayout.margin : 16 }

    var shownColumns: Int { Self.gridColumns(for: gridColumns, at: dynamicTypeSize) }

    /// The covers of iPad and Mac are larger, for the same choice of density.
    private var gridColumnsLayout: [GridItem] {
        [GridItem(
            .adaptive(minimum: (hasUpNextTab ? 372 : 300) / CGFloat(shownColumns)), spacing: gridSpacing, alignment: .top
        )]
    }

    private var gridSpacing: CGFloat { shownColumns >= 4 ? 10 : hasUpNextTab ? 18 : 16 }

    /// What leaves and joins the shelf as it is narrowed or sorted does so in sight.
    private var narrowing: Animation? { reduceMotion ? nil : .snappy(duration: 0.25) }
    private var narrowedBy: [String] { [filterOption.rawValue, sortOption.rawValue, person?.name ?? ""] }

    /// An empty Library can still have books wanted.
    private var showsShelfBar: Bool { !isShelfEmpty || (!hasUpNextTab && !WantedBooks.shared.books.isEmpty) }

    /// The shelf everywhere but either side of the Duo's fold. It lists every book, whether or not a
    /// collection card also shows it.
    func fullShelf(_ shelf: LibraryShelf.Content) -> some View {
        VStack(spacing: 0) {
            // Wide: the title row carries the count and the buttons, and the navigation bar
            // goes, so nothing hovers as a band above the shelf on the Mac.
            if isWide { wideHeader(shelf.books) }
            if AudiobookShelfService.shared.isSignedIn, !blendsServer { sourcePicker }
            if showsServer {
                AudiobookShelfShelfView()
            } else {
                // No search field here: the Search tab is the one place that searches the
                // library. The table needs the width for its columns; on a phone it reads as
                // the list.
                Group {
                    switch viewMode {
                    case .list: listModeContent(shelf)
                    case .grid: gridModeContent(shelf)
                    // Large text needs the width of a line: its columns would hold a few letters each.
                    case .table: listModeContent(shelf, asTable: hasUpNextTab && !dynamicTypeSize.isAccessibilitySize)
                    }
                }
                .serverSeriesDestinations(library: AudiobookShelfService.shared.primary?.library ?? "")
            }
        }
    }

    // Extracted to help the type-checker
    /// `shelfOnly`: the right half on iPhone Duo, where the sections above the shelf sit on the
    /// left (LibraryView+Fold.swift).
    @ViewBuilder
    func listModeContent(_ shelf: LibraryShelf.Content, shelfOnly: Bool = false, asTable: Bool = false) -> some View {
        List {
            if !shelfOnly, !isShelfEmpty {
                shelfTop(shelf)
                    .listRowBackground(Color.clear)
                    .listRowSeparator(.hidden)
                    .listRowInsets(EdgeInsets(top: 8, leading: shelfMargin, bottom: 8, trailing: shelfMargin))
            }

            TipView(LongPressBookTip())
                .listRowBackground(Color.clear)
                .listRowSeparator(.hidden)
                .listRowInsets(EdgeInsets(top: 4, leading: shelfMargin, bottom: 4, trailing: shelfMargin))

            // Over the tabs: what is on its way may be a book as well as a collection.
            LibraryActivityView(manager: audiobookManager, margin: shelfMargin, isInList: true).opens(2)

            // A row, not a section's header: the list would hold that at the top.
            if showsShelfBar {
                shelfBar(shelf)
                    .listRowBackground(Color.clear)
                    .listRowSeparator(.hidden)
                    .listRowInsets(EdgeInsets(top: 4, leading: shelfMargin, bottom: 4, trailing: shelfMargin))
            }
            listSection(shelf, asTable: asTable)
        }
        .animation(narrowing, value: narrowedBy)
        .listStyle(PlainListStyle())
        .scrollContentBackground(.hidden)
        .scrollEdgeEffectStyle(.soft, for: .top)
    }

    /// The rows of the tab shown.
    @ViewBuilder
    private func listSection(_ shelf: LibraryShelf.Content, asTable: Bool) -> some View {
        if shownSection(shelf) == .wanted {
            Group {
                ForEach(WantedBooks.shared.books) { book in
                    WantedBookRow(book: book) { openedWanted = book }.slidesInRow(shelfSlide)
                }
                WantToReadFooter().slidesInRow(shelfSlide)
            }
            .listRowBackground(Color.clear)
            .listRowSeparator(.hidden)
            .listRowInsets(EdgeInsets(top: 0, leading: shelfMargin, bottom: 0, trailing: shelfMargin))
        } else if isShelfEmpty && !audiobookManager.isImporting
            && AudiobookShelfService.shared.downloads.isEmpty {
            EmptyLibraryView(onImport: { showingImporter = true }, onAudiobookShelf: openServerShelf)
                .listRowBackground(Color.clear)
                .listRowSeparator(.hidden)
                .listRowInsets(EdgeInsets(top: 40, leading: 0, bottom: 40, trailing: 0))
        } else if shownSection(shelf) == .collections {
            shelfCollections(shelf)
                .slidesInRow(shelfSlide)
                .listRowBackground(Color.clear)
                .listRowSeparator(.hidden)
                .listRowInsets(EdgeInsets(top: 8, leading: shelfMargin, bottom: 8, trailing: shelfMargin))
        } else if let filters = narrowedToNothing(shelf) {
            nothingMatches(filters)
                .slidesInRow(shelfSlide)
                .listRowBackground(Color.clear)
                .listRowSeparator(.hidden)
        } else {
            if asTable {
                LibraryTableHeading(sort: $sortOption)
                    .slidesInRow(shelfSlide)
                    .listRowBackground(Color.clear)
                    .listRowSeparator(.hidden)
                    .listRowInsets(EdgeInsets(top: 0, leading: shelfMargin - 10, bottom: 0, trailing: shelfMargin - 10))
                ForEach(Array(shelfEntries(shelf.books).enumerated()), id: \.element.id) { index, entry in
                    listRow(entry, line: index).slidesInRow(shelfSlide)
                }
            } else {
                ForEach(shelfEntries(shelf.books)) { listRow($0).opens(AppOpening.nextCell()).slidesInRow(shelfSlide) }
            }
        }
    }

    // Grid mode - use ScrollView
    @ViewBuilder
    func gridModeContent(_ shelf: LibraryShelf.Content, shelfOnly: Bool = false) -> some View {
        ScrollView {
            // The grid is the only lazy container. Inside a lazy stack, a row of another height
            // than expected had the whole stack laid out again mid-scroll, and the sections above
            // were built anew on the way back up.
            // The rows that end the top part on a phone have a margin of their own.
            VStack(spacing: isWide ? 24 : 12) {
                if !shelfOnly, !isShelfEmpty { shelfTop(shelf).padding(.horizontal, shelfMargin) }

                // Main Library Section
                VStack(alignment: .leading, spacing: 16) {
                    TipView(LongPressBookTip())
                        .padding(.horizontal, shelfMargin)

                    // Over the tabs: what is on its way may be a book as well as a collection.
                    LibraryActivityView(manager: audiobookManager, margin: shelfMargin, isInList: false).opens(2)

                    if showsShelfBar { shelfBar(shelf).padding(.horizontal, shelfMargin) }

                    gridSection(shelf)
                        // Tall enough for the tabs to stay where they are, whichever is picked.
                        .frame(minHeight: showsShelfBar ? max(gridHeight - 70, 0) : 0, alignment: .top)
                        .slidesIn(from: shelfSlide.side)
                        .id(shownSection(shelf))
                }
                .animation(narrowing, value: narrowedBy)
            }
            .padding(.vertical)
        }
        .scrollEdgeEffectStyle(.soft, for: .top)
        .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { gridHeight = $0 }
    }

    /// What the tab shown holds.
    @ViewBuilder
    private func gridSection(_ shelf: LibraryShelf.Content) -> some View {
        if shownSection(shelf) == .wanted {
            LazyVStack(spacing: 0) {
                ForEach(WantedBooks.shared.books) { book in WantedBookRow(book: book) { openedWanted = book } }
                WantToReadFooter()
            }
            .padding(.horizontal, shelfMargin)
        } else if isShelfEmpty && !audiobookManager.isImporting
            && AudiobookShelfService.shared.downloads.isEmpty {
            EmptyLibraryView(onImport: { showingImporter = true }, onAudiobookShelf: openServerShelf)
            .padding(.horizontal)
        } else if shownSection(shelf) == .collections {
            shelfCollections(shelf).padding(.horizontal, shelfMargin)
        } else if let filters = narrowedToNothing(shelf) {
            nothingMatches(filters)
        } else {
            // The preference sets the density at phone width; a wider window
            // (iPad, Split View, iPhone Duo open) keeps that cover size and fits
            // more columns, so the grid follows the space rather than the idiom.
            LazyVGrid(columns: gridColumnsLayout, spacing: hasUpNextTab ? 24 : gridSpacing) {
                ForEach(shelfEntries(shelf.books)) { gridCell($0).opens(AppOpening.nextCell()).transition(.shelfCell) }
            }
            .padding(.horizontal, shelfMargin)
        }
    }
}
