import LibraryModels
import SwiftUI

// MARK: - What a result, and the page it opens, can do
extension SearchView {
    /// The Library's own actions, their sheets hosted here.
    var bookActions: BookActions {
        BookActions(
            edit: { actionSheet = .edit($0) },
            linkHardcover: { actionSheet = .hardcover($0) },
            addToCollection: { actionSheet = .collection($0) },
            linkServer: { actionSheet = .server($0) },
            delete: { pendingDelete = $0 }
        )
    }

    func present(_ book: AudiobookModel) {
        let audio = GlobalAudioManager.shared
        audio.loadAudiobook(book)
        audio.resumePlayback()
        playerRouter?.present(book)
    }

    func listenButton(_ action: @escaping () -> Void) -> some View {
        Button {
            withHapticFeedback(.medium) {
                rememberSearch()
                action()
            }
        } label: {
            Label(NSLocalizedString("Listen", comment: "Search: play the result"), systemImage: "play.fill")
        }
    }
}

/// The sheet one of an audiobook's actions opens.
enum BookActionSheet: Identifiable {
    case edit(AudiobookModel), hardcover(AudiobookModel), collection(AudiobookModel), server(AudiobookModel)

    var id: String {
        switch self {
        case .edit(let book): "edit-\(book.id)"
        case .hardcover(let book): "hardcover-\(book.id)"
        case .collection(let book): "collection-\(book.id)"
        case .server(let book): "server-\(book.id)"
        }
    }

    @MainActor @ViewBuilder
    var content: some View {
        switch self {
        case .edit(let book): AudiobookEditView(audiobook: book)
        case .hardcover(let book): HardcoverBookPickerView(audiobook: book)
        case .collection(let book): CollectionPickerView(books: [book])
        case .server(let book): AudiobookShelfLinkPickerView(audiobook: book)
        }
    }
}
