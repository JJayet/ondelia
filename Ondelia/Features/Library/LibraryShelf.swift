import Foundation
import LibraryModels
import Observation

/// What the Library screen lists, worked out when something it depends on changes rather than
/// each time the screen is drawn.
///
/// The screen is drawn again for many reasons, and filtering, sorting and grouping read every
/// audiobook. Done in the view's body, that also tied the screen to every audiobook's position,
/// so each save of the one playing sorted the whole library.
@MainActor
@Observable
final class LibraryShelf {
    /// What the listener chose, and which library it is about. A new key is answered at once:
    /// the content held may name an audiobook that was just deleted.
    struct Key: Equatable {
        var filter: LibraryView.FilterOption
        var person: LibraryPerson?
        var sort: LibraryView.SortOption
        /// `AudiobookManager.libraryVersion`.
        var library: Int
        var showsServerBooks = false
    }

    struct Content {
        /// Every audiobook that can be shown, before the filter.
        var visible: [AudiobookModel] = []
        /// Those the filter lets through, in order.
        var books: [AudiobookModel] = []
        /// The collections holding a book the filter lets through, each with all of its books.
        var groups: [CollectionGroup] = []
        /// The same, in progress first and then by last played.
        var recentGroups: [CollectionGroup] = []
        /// The one to pick up, over the shelf.
        var hero: AudiobookModel?

        /// Whether both draw the same screen. What the rows show of an audiobook they read
        /// themselves.
        @MainActor
        func lists(sameAs other: Content) -> Bool {
            func same(_ lhs: [CollectionGroup], _ rhs: [CollectionGroup]) -> Bool {
                lhs.elementsEqual(rhs) { $0.collection === $1.collection && $0.books.elementsEqual($1.books, by: ===) }
            }
            return visible.elementsEqual(other.visible, by: ===)
                && books.elementsEqual(other.books, by: ===)
                && same(groups, other.groups)
                && same(recentGroups, other.recentGroups)
                && hero === other.hero
        }
    }

    /// Changes when the content did without a new key: an audiobook was played, or finished.
    private(set) var revision = 0
    @ObservationIgnored private var key: Key?
    @ObservationIgnored private var content = Content()
    @ObservationIgnored private let build: @MainActor (Key) -> Content

    init(build: @escaping @MainActor (Key) -> Content) {
        self.build = build
    }

    func content(for key: Key) -> Content {
        _ = revision
        return key == self.key ? content : rebuild(for: key)
    }

    private func rebuild(for key: Key) -> Content {
        self.key = key
        content = withObservationTracking {
            build(key)
        } onChange: { [weak self] in
            // Told before the change is made: looked at once it is.
            Task { @MainActor in self?.refresh(key) }
        }
        return content
    }

    private func refresh(_ key: Key) {
        guard key == self.key else { return }
        let shown = content
        if !rebuild(for: key).lists(sameAs: shown) { revision += 1 }
    }
}

extension LibraryShelf {
    /// The shelf of `manager`'s library.
    convenience init(of manager: AudiobookManager) {
        self.init { key in
            let visible = AudiobookShelfCatalog.shared.visible(
                manager.audiobooks, linked: AudiobookShelfService.shared.libraryBooks
            )
            let books = visible
                .filter { key.filter.includes($0, in: manager) }
                .filter { key.person?.matches(author: $0.author, narrator: $0.narrator) ?? true }
                .sorted { key.sort.isOrderedBefore($0, $1) }
            let groups = CollectionGroup.build(
                collections: manager.collections, audiobooks: visible, matching: books,
                keepEmpty: key.filter == .all && key.person == nil
            )
            return Content(
                visible: visible,
                books: books,
                groups: groups,
                recentGroups: groups.sorted(by: CollectionGroup.byRecent),
                hero: LibraryShelf.hero(among: visible, loaded: GlobalAudioManager.shared.currentAudiobook)
            )
        }
    }

    /// The audiobook in progress played last. One that just started has no position saved yet: it is the one in
    /// the player, `loaded`.
    static func hero(among books: [AudiobookModel], loaded: AudiobookModel?) -> AudiobookModel? {
        if let loaded, loaded.currentPosition == 0, !loaded.isFinished { return loaded }
        return books.filter { $0.currentPosition > 0 && !$0.isFinished }.max { $0.lastPlayed < $1.lastPlayed } ?? loaded
    }
}

extension LibraryView.FilterOption {
    @MainActor
    func includes(_ book: AudiobookModel, in manager: AudiobookManager) -> Bool {
        switch self {
        case .all: true
        case .inProgress: SearchFilter.inProgress.includes(book)
        case .completed: SearchFilter.completed.includes(book)
        case .notStarted: SearchFilter.notStarted.includes(book)
        case .downloaded: manager.isOnDevice(book)
        }
    }
}
