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
            onShowUpNext: { showUpNext(fromCollection: true) },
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
        .navigationDestination(isPresented: $upNextFromCollection) { upNext }
    }

    /// Its sheet on a phone; its tab on iPad and Mac, and on iPhone Duo open its page, over the shelf or
    /// the collection it was asked from.
    func showUpNext(fromCollection: Bool = false) {
        if playerRouter?.hasUpNextPage != true {
            showingUpNextSheet = true
        } else if fromCollection, !hasUpNextTab {
            upNextFromCollection = true
        } else {
            playerRouter?.openUpNext()
        }
    }

    /// Up Next as a page, where it has no tab of its own.
    var upNext: some View {
        UpNextView { bookFromUpNext = $0 }
            .navigationDestination(item: $bookFromUpNext) { BookDetailView(audiobook: $0, actions: bookActions) }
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
