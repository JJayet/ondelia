import LibraryModels
import SwiftUI

extension LibraryView {
    /// Every alert the library raises, funnelled through one `.alert` modifier. Stacking several
    /// on the same view lets SwiftUI drop whichever one it is not currently tracking.
    enum ActiveAlert: Identifiable {
        case merge(MergePrompt)
        case importFailed(String)
        case confirmDelete(AudiobookModel)
        case confirmDeleteMany([AudiobookModel])
        case confirmDeleteCollection(CollectionModel)
        case renameCollection
        case createCollection(CollectionPrompt)

        var id: String {
            switch self {
            case .merge(let prompt): return prompt.id.uuidString
            case .importFailed: return "importFailed"
            case .confirmDelete(let book): return "delete-\(book.id)"
            case .confirmDeleteMany: return "delete-many"
            case .confirmDeleteCollection(let collection): return "delete-collection-\(collection.id)"
            case .renameCollection: return "rename-collection"
            case .createCollection(let prompt): return prompt.id.uuidString
            }
        }

        var title: String {
            switch self {
            case .merge:
                return NSLocalizedString("Merge Audiobooks", comment: "Merge offer alert title")
            case .importFailed:
                return NSLocalizedString("Import Failed", comment: "Import error alert title")
            case .confirmDelete:
                return NSLocalizedString("Delete Audiobook", comment: "Delete confirmation alert title")
            case .confirmDeleteMany:
                return NSLocalizedString("Delete Audiobooks", comment: "Bulk delete confirmation alert title")
            case .confirmDeleteCollection(let collection):
                return collection.isSeries
                    ? NSLocalizedString("Hide Series", comment: "Hide a Hardcover series: alert title")
                    : NSLocalizedString("Delete Collection", comment: "Delete a collection, keeping its books")
            case .renameCollection:
                return NSLocalizedString("Rename Collection", comment: "Rename collection alert title")
            case .createCollection(let prompt):
                return String(
                    format: NSLocalizedString("Create the collection “%@”?", comment: "Series collection offer title"),
                    prompt.name
                )
            }
        }
    }

    // What the Library has to ask about. While the first launch covers it, that asks about its own
    // imports; anything still open is the Library's once it is done.
    private var isWelcoming: Bool { !onboardingCompleted && !OnboardingView.suppressed }
    var mergePrompt: MergePrompt? { isWelcoming ? nil : audiobookManager.mergePrompt }
    var importErrorMessage: String? { isWelcoming ? nil : audiobookManager.importErrorMessage }
    var collectionPrompt: CollectionPrompt? { isWelcoming ? nil : audiobookManager.collectionPrompt }

    /// A dismissal that did not go through a button still has to answer whatever asked.
    func dismissActiveAlert() {
        switch activeAlert {
        case .merge(let prompt):
            prompt.respond(false)
        case .importFailed:
            audiobookManager.importErrorMessage = nil
        case .createCollection(let prompt):
            audiobookManager.respondToCollectionPrompt(prompt, create: false)
        case .confirmDelete, .confirmDeleteMany, .confirmDeleteCollection, .renameCollection, .none:
            break
        }
        collectionToRename = nil
        newCollectionName = ""
        activeAlert = nil
        offerCollectionPromptIfIdle()
    }

    @ViewBuilder
    func alertActions(for alert: ActiveAlert) -> some View {
        switch alert {
        case .merge(let prompt):
            MergeAnswers(prompt: prompt)

        case .importFailed:
            Button(NSLocalizedString("OK", comment: "Dismiss alert button"), role: .cancel) {}

        case .confirmDelete(let audiobook):
            Button(NSLocalizedString("Cancel", comment: "Cancel button"), role: .cancel) {}
            Button(NSLocalizedString("Delete", comment: "Delete button"), role: .destructive) {
                withAnimation(.easeInOut(duration: 0.3)) {
                    audiobookManager.deleteAudiobook(audiobook)
                }
                // Deleting the book being shown by the pushed detail screen pops it, rather than
                // leaving that screen stranded on a book that no longer exists.
                if audiobookForDetail?.id == audiobook.id {
                    audiobookForDetail = nil
                }
                if bookFromCollection?.id == audiobook.id {
                    bookFromCollection = nil
                }
            }

        case .confirmDeleteMany(let books):
            Button(NSLocalizedString("Cancel", comment: "Cancel button"), role: .cancel) {}
            Button(NSLocalizedString("Delete", comment: "Delete button"), role: .destructive) {
                withAnimation(.easeInOut(duration: 0.3)) { deleteSelected(books) }
            }

        case .confirmDeleteCollection(let collection):
            Button(NSLocalizedString("Cancel", comment: "Cancel button"), role: .cancel) {}
            Button(
                collection.isSeries
                    ? NSLocalizedString("Hide", comment: "Hide a server audiobook, series or author")
                    : NSLocalizedString("Delete", comment: "Delete button"),
                role: .destructive
            ) {
                withAnimation(.easeInOut(duration: 0.3)) { removeCollection(collection) }
            }

        case .renameCollection:
            TextField(NSLocalizedString("Collection name", comment: "New collection name placeholder"), text: $newCollectionName)
                .onSubmit { commitCollectionRename() }
            Button(NSLocalizedString("Cancel", comment: "Cancel button"), role: .cancel) {}
            Button(NSLocalizedString("Save", comment: "Save button")) { commitCollectionRename() }
                .disabled(newCollectionName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)

        case .createCollection(let prompt):
            Button(NSLocalizedString("Create", comment: "Create button")) {
                audiobookManager.respondToCollectionPrompt(prompt, create: true)
            }
            Button(NSLocalizedString("Not Now", comment: "Decline the series collection offer"), role: .cancel) {
                audiobookManager.respondToCollectionPrompt(prompt, create: false)
            }
        }
    }

    @ViewBuilder
    func alertMessage(for alert: ActiveAlert) -> some View {
        switch alert {
        case .merge(let prompt):
            Text(prompt.message)
        case .importFailed(let message):
            Text(message)
        case .confirmDelete(let audiobook):
            Text(String(
                format: NSLocalizedString(
                    "'%@', its progress and its bookmarks will be removed. This cannot be undone.",
                    comment: "Delete confirmation alert message"
                ),
                audiobook.title ?? AudiobookModel.unknownTitle
            ))
        case .confirmDeleteMany(let books):
            Text(String(
                format: NSLocalizedString(
                    "%d audiobooks, their progress and their bookmarks will be removed. This cannot be undone.",
                    comment: "Bulk delete confirmation alert message"
                ),
                books.count
            ))
        case .confirmDeleteCollection(let collection):
            Text(String(
                format: collection.isSeries
                    ? NSLocalizedString(
                        "“%@” will no longer be a collection, and this cannot be undone. Its audiobooks stay in your library.",
                        comment: "Hide a Hardcover series: alert message"
                    )
                    : NSLocalizedString(
                        "“%@” will be deleted. Its audiobooks stay in your library.",
                        comment: "Delete a hand-made collection: alert message"
                    ),
                collection.name
            ))
        case .renameCollection:
            EmptyView()
        case .createCollection(let prompt):
            Text(String(
                format: NSLocalizedString(
                    "%d books in your library belong to this series on Hardcover. Group them into a collection?",
                    comment: "Series collection offer message"
                ),
                prompt.bookIDs.count
            ))
        }
    }
}

/// The two answers to a merge offer, for whichever alert puts it on screen.
struct MergeAnswers: View {
    let prompt: MergePrompt

    var body: some View {
        Button(NSLocalizedString("Merge", comment: "Merge the imported books into one")) {
            prompt.respond(true)
        }
        Button(NSLocalizedString("Keep Separate", comment: "Leave the imported books separate"), role: .cancel) {
            prompt.respond(false)
        }
    }
}
