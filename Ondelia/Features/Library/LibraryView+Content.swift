import LibraryModels
import SwiftUI
import TipKit

// MARK: - List / Grid content
extension LibraryView {
    /// Books stacked to play next, in queue order.
    var queuedBooks: [AudiobookModel] {
        PlayQueue.shared.books(in: visibleAudiobooks)
    }

    /// The filter, sort and view mode above the shelf, in every mode.
    var shelfHeader: some View {
        LibraryHeaderView(
            viewMode: $viewMode,
            sortOption: $sortOption,
            filterOption: $filterOption,
            gridColumns: $gridColumns,
            person: $person,
            onBrowsePeople: { showingPeople = true }
        )
    }

    var gridSpacing: CGFloat { gridColumns >= 4 ? 10 : 16 }

    /// The shelf everywhere but either side of the Duo's fold.
    /// The shelf lists every book, whether or not a collection card also shows it.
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
                    case .table: if isWide { tableModeContent(shelf) } else { listModeContent(shelf) }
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
    func listModeContent(_ shelf: LibraryShelf.Content, shelfOnly: Bool = false) -> some View {
        List {
            if !shelfOnly { listTop(shelf) }

            TipView(LongPressBookTip())
                .listRowBackground(Color.clear)
                .listRowSeparator(.hidden)
                .listRowInsets(EdgeInsets(top: 4, leading: 16, bottom: 4, trailing: 16))

            Group {
                if isWide { shelfHeader } else if !isShelfEmpty { shelfBar(shelf) }
            }
            .listRowBackground(Color.clear)
            .listRowSeparator(.hidden)
            .listRowInsets(EdgeInsets(top: 8, leading: 16, bottom: 8, trailing: 16))

            // Library Items
            if isShelfEmpty && !audiobookManager.isImporting
                && AudiobookShelfService.shared.downloads.isEmpty {
                EmptyLibraryView(onImport: { showingImporter = true }, onAudiobookShelf: openServerShelf)
                    .listRowBackground(Color.clear)
                    .listRowSeparator(.hidden)
                    .listRowInsets(EdgeInsets(top: 40, leading: 0, bottom: 40, trailing: 0))
            } else if listsCollections(shelf) {
                compactCollections(shelf)
                    .listRowBackground(Color.clear)
                    .listRowSeparator(.hidden)
                    .listRowInsets(EdgeInsets(top: 8, leading: 16, bottom: 8, trailing: 16))
            } else {
                LibraryActivityView(manager: audiobookManager)

                ForEach(shelfEntries(shelf.books), content: listRow)
            }
        }
        .listStyle(PlainListStyle())
        .scrollContentBackground(.hidden)
    }

    // Grid mode - use ScrollView
    @ViewBuilder
    func gridModeContent(_ shelf: LibraryShelf.Content, shelfOnly: Bool = false) -> some View {
        ScrollView {
            // The grid is the only lazy container. Inside a lazy stack, a row of another height
            // than expected had the whole stack laid out again mid-scroll, and the sections above
            // were built anew on the way back up.
            VStack(spacing: 24) {
                if !shelfOnly { gridTop(shelf) }

                // Main Library Section
                VStack(alignment: .leading, spacing: 16) {
                    if isWide, !isShelfEmpty {
                        SectionLabel(NSLocalizedString("Library", comment: "Library navigation title"))
                            .padding(.horizontal)
                    }

                    TipView(LongPressBookTip())
                        .padding(.horizontal)

                    Group {
                        if isWide { shelfHeader } else if !isShelfEmpty { shelfBar(shelf) }
                    }
                    .padding(.horizontal)

                    // Content
                    if isShelfEmpty && !audiobookManager.isImporting
                        && AudiobookShelfService.shared.downloads.isEmpty {
                        EmptyLibraryView(onImport: { showingImporter = true }, onAudiobookShelf: openServerShelf)
                        .padding(.horizontal)
                    } else if listsCollections(shelf) {
                        compactCollections(shelf).padding(.horizontal)
                    } else {
                        VStack(spacing: 16) {
                            LibraryActivityView(manager: audiobookManager, padding: 16)

                            // The preference sets the density at phone width; a wider window
                            // (iPad, Split View, iPhone Duo open) keeps that cover size and fits
                            // more columns, so the grid follows the space rather than the idiom.
                            LazyVGrid(
                                columns: [
                                    GridItem(
                                        .adaptive(minimum: 300 / CGFloat(gridColumns)), spacing: gridSpacing, alignment: .top
                                    )
                                ],
                                spacing: gridSpacing
                            ) {
                                ForEach(shelfEntries(shelf.books), content: gridCell)
                            }
                            .padding(.horizontal)
                        }
                    }
                }
            }
            .padding(.vertical)
        }
    }
}

// MARK: - Above the shelf
extension LibraryView {
    @ViewBuilder
    private func listTop(_ shelf: LibraryShelf.Content) -> some View {
        Group {
            if isWide {
                if !shelf.continueReading.isEmpty {
                    ContinueReadingSection(entries: shelf.continueReading) { playAndPresent($0) }
                        .listRowInsets(EdgeInsets(top: 8, leading: 16, bottom: 8, trailing: 16))
                }
                if !queuedBooks.isEmpty {
                    QueueSectionView(books: queuedBooks, horizontalPadding: 0, onSelect: playQueued)
                        .listRowInsets(EdgeInsets(top: 8, leading: 16, bottom: 8, trailing: 16))
                }
                // One strip; See All pushes the rest.
                if hasCollections(shelf.groups) {
                    collectionsStrip(shelf.recentGroups)
                        .listRowInsets(EdgeInsets(top: 8, leading: 0, bottom: 8, trailing: 0))
                }
                if !isShelfEmpty {
                    SectionLabel(NSLocalizedString("Library", comment: "Library navigation title"))
                        .listRowInsets(EdgeInsets(top: 8, leading: 16, bottom: 2, trailing: 16))
                }
            } else {
                compactTop(shelf)
                    .listRowInsets(EdgeInsets(top: 8, leading: 16, bottom: 8, trailing: 16))
            }
        }
        .listRowBackground(Color.clear)
        .listRowSeparator(.hidden)
    }

    @ViewBuilder
    private func gridTop(_ shelf: LibraryShelf.Content) -> some View {
        if isWide {
            if !shelf.continueReading.isEmpty {
                ContinueReadingSection(entries: shelf.continueReading) { playAndPresent($0) }
                    .padding(.horizontal)
            }
            if !queuedBooks.isEmpty {
                QueueSectionView(books: queuedBooks, horizontalPadding: nil, onSelect: playQueued)
            }
            if hasCollections(shelf.groups) { collectionsStrip(shelf.recentGroups) }
        } else {
            compactTop(shelf).padding(.horizontal)
        }
    }
}

// MARK: - Row Builders
extension LibraryView {
    @ViewBuilder
    func libraryRow(audiobook: AudiobookModel) -> some View {
        EnhancedAudiobookRowView(
            audiobook: audiobook,
            selection: selecting ? selectedIDs.contains(audiobook.id) : nil
        ) { tapBook(audiobook) }
            .accessibilityIdentifier(AccessibilityIdentifiers.Library.audiobookCell)
            .listRowBackground(Color.clear)
            .listRowSeparator(.hidden)
            .listRowInsets(EdgeInsets(top: 8, leading: 16, bottom: 8, trailing: 16))
            // No full swipe: the gesture would delete the book, its progress and its
            // bookmarks with nothing to confirm and nothing to undo.
            // No swipes on the Mac at all: a trackpad swipe left the row pushed aside under
            // two tall blocks, and the right-click menu already holds every action.
            .swipeActions(edge: .trailing, allowsFullSwipe: false) {
                if !Self.onMac {
                    Button(NSLocalizedString("Delete", comment: "Delete button"), role: .destructive) {
                        withHapticFeedback { activeAlert = .confirmDelete(audiobook) }
                    }
                    // The app-wide accent tint wins over the destructive role's red without this.
                    .tint(.red)
                }
            }
            .swipeActions(edge: .leading) {
                if !Self.onMac {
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

    static let onMac = ProcessInfo.processInfo.isiOSAppOnMac
}
