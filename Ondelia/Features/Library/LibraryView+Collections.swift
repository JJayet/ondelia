import LibraryModels
import SwiftUI

// MARK: - Collections on the shelf
extension LibraryView {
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
            onOpen: { group in
                PageFlights.shared.open(.collection(group.id))
                collectionFromAll = group.collection
            },
            menu: collectionMenu,
            detail: { collectionDetail($0.collection, embedded: true) }
        )
        .modifier(LibraryRefresh())
        // On the screen, not the shelf: two state-driven destinations on the shelf stack in no
        // set order, so the Collection could land under the Collections screen or replace it.
        .navigationDestination(item: $collectionFromAll) { collectionDetail($0) }
    }

    /// A Collection's long-press menu: hear it now or after the rest, download what is not on this device,
    /// rename, and remove it.
    @ViewBuilder
    func collectionMenu(_ group: CollectionGroup) -> some View {
        let service = AudiobookShelfService.shared
        let streamed = group.books.filter(service.canStream)
        CollectionStreamAllButton(group: group)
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
        RemoveCollectionButton(group: group) { askToRemove(group.collection) }
    }

    /// A server's series is hidden at once: Settings shows it again. Nothing brings back the others, so they ask.
    func askToRemove(_ collection: CollectionModel) {
        withHapticFeedback {}
        let isOnServer = AudiobookShelfCatalog.shared.seriesByCollection[collection.id] != nil
        guard !isOnServer || collection.isSeries else { return removeCollection(collection) }
        activeAlert = .confirmDeleteCollection(collection)
    }

    func removeCollection(_ collection: CollectionModel) {
        // Not left on the page of a collection that no longer exists.
        if collectionForDetail?.id == collection.id { collectionForDetail = nil }
        if collectionFromAll?.id == collection.id { collectionFromAll = nil }
        audiobookManager.deleteCollection(collection)
    }

    func collectionDetail(_ collection: CollectionModel, embedded: Bool = false) -> some View {
        CollectionDetailView(
            collection: collection,
            bookActions: bookActions,
            onSelectBook: { book in
                PageFlights.shared.open(.book(book.id))
                bookFromCollection = book
            },
            onRename: { collection in
                collectionToRename = collection
                newCollectionName = collection.name
                activeAlert = .renameCollection
            },
            onDelete: askToRemove,
            embedded: embedded
        )
        .modifier(LibraryRefresh())
        // On the collection's screen, like the Collections screen's own: see `allCollections`.
        .navigationDestination(item: $bookFromCollection) { BookDetailView(audiobook: $0, actions: bookActions) }
    }

    /// Opens a collection. A series of one book has nothing more to say than the book's own page.
    func open(_ group: CollectionGroup) {
        if group.isSeries, let book = group.books.first, group.volumes(showMissing: true).count == 1 {
            openPage(of: book)
        } else {
            PageFlights.shared.open(.collection(group.id))
            collectionForDetail = group.collection
        }
    }

    func openPage(of book: AudiobookModel) {
        PageFlights.shared.open(.book(book.id))
        audiobookForDetail = book
    }

    /// Its sheet on a phone, its tab on iPad and Mac.
    func showUpNext() {
        if playerRouter?.hasUpNextPage != true { showingUpNextSheet = true } else { playerRouter?.openUpNext() }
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
