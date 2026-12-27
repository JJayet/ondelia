import LibraryModels
import SwiftUI
import TipKit

// MARK: - List / Grid content
extension LibraryView {
    /// Books stacked to play next, in queue order.
    var queuedBooks: [AudiobookModel] {
        PlayQueue.shared.books(in: visibleAudiobooks)
    }

    /// How far the shelf stands from the edges.
    var shelfMargin: CGFloat { hasUpNextTab ? WideLayout.margin : 16 }

    /// The covers of iPad and Mac are larger, for the same choice of density.
    private var gridColumnsLayout: [GridItem] {
        [GridItem(
            .adaptive(minimum: (hasUpNextTab ? 372 : 300) / CGFloat(gridColumns)), spacing: gridSpacing, alignment: .top
        )]
    }

    private var gridSpacing: CGFloat { gridColumns >= 4 ? 10 : hasUpNextTab ? 18 : 16 }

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
                    case .table: listModeContent(shelf, asTable: hasUpNextTab)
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

            Section {
                listSection(shelf, asTable: asTable)
            } header: {
                if showsShelfBar {
                    shelfBar(shelf)
                        .textCase(nil)
                        .foregroundStyle(.primary)
                        .background { ShelfScrollReader(scroll: shelfScroll).accessibilityHidden(true) }
                        .listRowInsets(EdgeInsets(top: 4, leading: shelfMargin, bottom: 4, trailing: shelfMargin))
                }
            }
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
                    WantedBookRow(book: book) { openedWanted = book }.slidesInRow(shelfScroll)
                }
                WantToReadFooter().slidesInRow(shelfScroll)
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
                .slidesInRow(shelfScroll)
                .listRowBackground(Color.clear)
                .listRowSeparator(.hidden)
                .listRowInsets(EdgeInsets(top: 8, leading: shelfMargin, bottom: 8, trailing: shelfMargin))
        } else {
            if asTable {
                LibraryTableHeading(sort: $sortOption)
                    .slidesInRow(shelfScroll)
                    .listRowBackground(Color.clear)
                    .listRowSeparator(.hidden)
                    .listRowInsets(EdgeInsets(top: 0, leading: shelfMargin - 10, bottom: 0, trailing: shelfMargin - 10))
                ForEach(Array(shelfEntries(shelf.books).enumerated()), id: \.element.id) { index, entry in
                    listRow(entry, line: index).slidesInRow(shelfScroll)
                }
            } else {
                ForEach(shelfEntries(shelf.books)) { listRow($0).opens(AppOpening.nextCell()).slidesInRow(shelfScroll) }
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

                    if showsShelfBar {
                        shelfBar(shelf)
                            .sticksToTop(margin: shelfMargin)
                            .background { ShelfScrollReader(scroll: shelfScroll).accessibilityHidden(true) }
                            .padding(.horizontal, shelfMargin)
                    }

                    gridSection(shelf)
                        // Tall enough for the tabs to stay at the top, whichever is shown.
                        .frame(minHeight: showsShelfBar ? max(gridHeight - 70, 0) : 0, alignment: .top)
                        .slidesIn(from: shelfScroll.side)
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

// MARK: - Row Builders
extension LibraryView {
    /// The bands of a table reach a little past the margin, so its titles line up with the rest.
    func rowInsets(inTable: Bool) -> EdgeInsets {
        let vertical: CGFloat = inTable ? 0 : 8
        let side = inTable ? shelfMargin - 10 : shelfMargin
        return EdgeInsets(top: vertical, leading: side, bottom: vertical, trailing: side)
    }

    /// `line`: its place in the table; nil for a card of the list.
    func libraryRow(audiobook: AudiobookModel, line: Int?) -> some View {
        Group {
            if let line {
                tableLine(audiobook, line: line)
            } else {
                EnhancedAudiobookRowView(
                    audiobook: audiobook,
                    selection: selecting ? selectedIDs.contains(audiobook.id) : nil
                ) { tapBook(audiobook) }
            }
        }
        .accessibilityIdentifier(AccessibilityIdentifiers.Library.audiobookCell)
        .listRowBackground(Color.clear)
        .listRowSeparator(.hidden)
        .listRowInsets(rowInsets(inTable: line != nil))
        // No full swipe: the gesture would delete the book, its progress and its
        // bookmarks with nothing to confirm and nothing to undo.
        // No swipes on the Mac at all: a trackpad swipe left the row pushed aside under
        // two tall blocks, and the right-click menu already holds every action.
        .swipeActions(edge: .trailing, allowsFullSwipe: false) {
            if !Platform.isMac {
                Button(NSLocalizedString("Delete", comment: "Delete button"), role: .destructive) {
                    withHapticFeedback { activeAlert = .confirmDelete(audiobook) }
                }
                // The app-wide accent tint wins over the destructive role's red without this.
                .tint(.red)
            }
        }
        .swipeActions(edge: .leading) {
            if !Platform.isMac {
            Button(audiobook.isFinished ? NSLocalizedString("Mark Unread", comment: "Mark as unread") : NSLocalizedString("Mark Read", comment: "Mark as read")) {
                withHapticFeedback {
                    withAnimation(.easeInOut(duration: 0.3)) {
                        _ = ListenerState.shared.apply(
                            audiobook.isFinished ? .unfinish : .finish, to: audiobook, from: .listener
                        )
                    }
                }
            }
            .tint(audiobook.isFinished ? .orange : .green)

            Button(NSLocalizedString("Edit", comment: "Edit bookmark button")) {
                withHapticFeedback { audiobookToEdit = audiobook }
            }
            .tint(.blue)
            }
        }
        .contextMenu {
            BookActionsMenu(audiobook: audiobook, actions: bookActions)
        }
    }

    private func tableLine(_ audiobook: AudiobookModel, line: Int) -> some View {
        let isSelected = selecting && selectedIDs.contains(audiobook.id)
        return Button {
            withHapticFeedback { tapBook(audiobook) }
        } label: {
            LibraryTableLine(
                title: audiobook.title ?? AudiobookModel.unknownTitle,
                author: audiobook.author ?? "",
                progress: audiobook.latestProgress,
                isFinished: audiobook.isFinished,
                duration: audiobook.duration,
                isBanded: line.isMultiple(of: 2)
            ) {
                CoverArtView(audiobook: audiobook, size: 36, cornerRadius: 6, shadowOpacity: 0)
                    .coverPlace(.shelf, of: .book(audiobook), cornerRadius: 6, pops: 1.08)
                    .overlay { if selecting { SelectionMark(isSelected: isSelected) } }
            } marks: {
                if !audiobookManager.isOnDevice(audiobook) {
                    Image(systemName: "icloud.and.arrow.down")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(.secondary)
                        .accessibilityLabel(NSLocalizedString("Not on this device", comment: "Missing audio badge"))
                }
                if audiobook.hardcover != nil { HardcoverLinkMark(size: 11) }
                CreditsScanMark(audiobook: audiobook, size: 11)
            }
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}
