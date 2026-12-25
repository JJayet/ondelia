import LibraryModels
import SwiftUI

// MARK: - Collections on the shelf
extension LibraryView {
    /// The strip holds this many: the rest wait behind See All.
    static let stripLimit = 8

    /// One row of Collection tiles, from `LibraryShelf.Content.recentGroups`, and See All to the
    /// Collections screen. Server collections and series with no Collection yet fill what room
    /// is left: they have never been played.
    func collectionsStrip(_ collectionGroups: [CollectionGroup]) -> some View {
        let groups = collectionGroups.prefix(Self.stripLimit)
        let serverCollections = displayOnlyServerCollections
        let server = serverCollections.prefix(Self.stripLimit - groups.count)
        let total = collectionGroups.count + serverCollections.count
        let tileWidth: CGFloat = 200
        let padding: CGFloat = 24
        return VStack(alignment: .leading, spacing: 12) {
            collectionsHeader(total: total)
                .padding(.horizontal, padding)

            ScrollView(.horizontal, showsIndicators: false) {
                // Not lazy: at most nine tiles, and the last one takes the others' height.
                HStack(spacing: 11) {
                    ForEach(groups) { group in
                        CollectionTileView(group: group, onOpen: { collectionForDetail = group.collection }, width: tileWidth)
                            .contextMenu { collectionMenu(group) }
                    }
                    ForEach(server) { AudiobookShelfSeriesTile(series: $0, width: tileWidth) }
                    if total > groups.count + server.count {
                        seeAllTile(total: total, width: tileWidth)
                    }
                }
                .fixedSize(horizontal: false, vertical: true)
                .padding(.horizontal, padding)
            }
            // The glass casts a shadow past the tiles; cut off, it drew a grey band across a light screen.
            .scrollClipDisabled()
        }
    }

    /// iPhone Duo's left half: the strip's first four in a 2 × 2 grid, since a row scrolling
    /// sideways would run into the fold. See All, as on the strip, opens the rest.
    func collectionsGrid(_ collectionGroups: [CollectionGroup]) -> some View {
        let groups = collectionGroups.prefix(4)
        let serverCollections = displayOnlyServerCollections
        let server = serverCollections.prefix(4 - groups.count)
        return VStack(alignment: .leading, spacing: 12) {
            collectionsHeader(total: collectionGroups.count + serverCollections.count)
            LazyVGrid(columns: [GridItem(.flexible(), spacing: 12), GridItem(.flexible())], spacing: 12) {
                ForEach(groups) { group in
                    CollectionTileView(group: group, onOpen: { collectionForDetail = group.collection }, width: nil)
                        .contextMenu { collectionMenu(group) }
                }
                ForEach(server) { AudiobookShelfSeriesTile(series: $0, width: nil) }
            }
        }
        .padding(.horizontal)
    }

    /// "Collections 12", and See All to the Collections screen.
    private func collectionsHeader(total: Int) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 9) {
            Text(NSLocalizedString("Collections", comment: "Section title for collections"))
                .scaledFont(19, weight: .bold)
            Text(verbatim: "\(total)")
                .scaledFont(13)
                .foregroundStyle(.secondary)
            Spacer(minLength: 0)
            Button(NSLocalizedString("See All", comment: "Library: open the Collections screen")) {
                withHapticFeedback { showsAllCollections = true }
            }
            .scaledFont(14, weight: .medium)
            .foregroundStyle(.tint)
            .buttonStyle(.plain)
            .accessibilityIdentifier(AccessibilityIdentifiers.Library.seeAllCollections)
        }
    }

    /// The strip's last tile, for whoever scrolls to its end: the same way in as See All.
    private func seeAllTile(total: Int, width: CGFloat) -> some View {
        Button {
            withHapticFeedback { showsAllCollections = true }
        } label: {
            VStack(spacing: 8) {
                Image(systemName: "square.grid.2x2")
                    .font(.system(size: 22, weight: .semibold))
                Text(NSLocalizedString("See All", comment: "Library: open the Collections screen"))
                    .scaledFont(14.5, weight: .semibold)
                Text(verbatim: "\(total)")
                    .scaledFont(12.5)
                    .foregroundStyle(.secondary)
            }
            .foregroundStyle(.tint)
            .frame(width: width)
            .frame(maxHeight: .infinity)
            .contentShape(Rectangle())
            .card(cornerRadius: 17)
        }
        .buttonStyle(.plain)
    }

    /// The Collections screen: every Collection, unfiltered, and every server collection and
    /// series with none yet.
    var allCollections: some View {
        CollectionsView(
            groups: CollectionGroup.build(
                collections: audiobookManager.collections,
                audiobooks: visibleAudiobooks,
                keepEmpty: true
            ),
            serverOnly: serverOnlyCollections,
            onOpen: { collectionFromAll = $0.collection },
            menu: collectionMenu,
            detail: { collectionDetail($0.collection, embedded: true) }
        )
        .modifier(LibraryRefresh())
        // On the screen, not the shelf: two state-driven destinations on the shelf stack in no
        // set order, so the Collection could land under the Collections screen or replace it.
        .navigationDestination(item: $collectionFromAll) { collectionDetail($0) }
    }

    /// A Collection's long-press menu: hear it after the rest, download what is not on this device,
    /// rename, and remove it. A server series or server collection is hidden rather than deleted, which is
    /// what deleting it does anyway (`deleteCollection`).
    @ViewBuilder
    func collectionMenu(_ group: CollectionGroup) -> some View {
        let service = AudiobookShelfService.shared
        let streamed = group.books.filter(service.canStream)
        CollectionUpNextButton(group: group)
        if let serverGroup = group.serverSeries {
            Button {
                withHapticFeedback(.medium) {}
                Task { await service.downloadAll(.series(serverGroup), library: "") }
            } label: {
                Label(NSLocalizedString("Download All", comment: "AudiobookShelf: download every book of a series or author"), systemImage: "arrow.down.circle")
            }
        } else if !streamed.isEmpty {
            Button {
                withHapticFeedback(.medium) {}
                streamed.forEach { service.download($0) }
            } label: {
                Label(NSLocalizedString("Download All", comment: "AudiobookShelf: download every book of a series or author"), systemImage: "arrow.down.circle")
            }
        }
        Button {
            collectionToRename = group.collection
            newCollectionName = group.collection.name
            activeAlert = .renameCollection
        } label: {
            Label(NSLocalizedString("Rename", comment: "Rename button"), systemImage: "pencil")
        }
        Divider()
        Button(role: .destructive) {
            withHapticFeedback { audiobookManager.deleteCollection(group.collection) }
        } label: {
            if group.serverSeries != nil {
                Label(NSLocalizedString("Hide", comment: "Hide a server audiobook, series or author"), systemImage: "eye.slash")
            } else {
                Label(NSLocalizedString("Delete Collection", comment: "Delete a collection, keeping its books"), systemImage: "trash")
            }
        }
        .tint(.red)
    }

    func collectionDetail(_ collection: CollectionModel, embedded: Bool = false) -> some View {
        CollectionDetailView(
            collection: collection,
            bookActions: bookActions,
            onSelectBook: { bookFromCollection = $0 },
            onRename: { collection in
                collectionToRename = collection
                newCollectionName = collection.name
                activeAlert = .renameCollection
            },
            onDelete: { collection in
                collectionForDetail = nil
                collectionFromAll = nil
                audiobookManager.deleteCollection(collection)
            },
            embedded: embedded
        )
        .modifier(LibraryRefresh())
        // On the collection's screen, like the Collections screen's own: see `allCollections`.
        .navigationDestination(item: $bookFromCollection) { BookDetailView(audiobook: $0, actions: bookActions) }
    }

    func openCollectionPicker(for books: [AudiobookModel]) {
        booksForCollectionPicker = books
        showingCollectionPicker = true
    }

    /// One alert slot: a series offer waits while another alert is up and is raised again when
    /// that one closes (see `dismissActiveAlert`).
    func offerCollectionPromptIfIdle() {
        guard let prompt = collectionPrompt, activeAlert == nil else { return }
        Task { @MainActor in
            guard collectionPrompt?.id == prompt.id, activeAlert == nil else { return }
            activeAlert = .createCollection(prompt)
        }
    }

    func commitCollectionRename() {
        if let collection = collectionToRename {
            audiobookManager.renameCollection(collection, to: newCollectionName)
        }
    }
}
