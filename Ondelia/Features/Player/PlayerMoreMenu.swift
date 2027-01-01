import LibraryModels
import SwiftUI

/// "···" on the player: what there is no room for beside it. Used with `.equatable()`:
/// see `PlayerMenuStyle`.
struct PlayerMoreMenu: View, Equatable {
    let audiobook: AudiobookModel
    /// None where the bookmarks are already in sight.
    let showsBookmarks: Binding<Bool>?
    /// None where the text has its own tab, beside the player.
    let readsAlong: Binding<Bool>?
    let onRecap: (RecapEntry) -> Void
    /// The audiobook's id and whether its text shows, held as values so `==` can read them off the main actor.
    private let audiobookID: UUID
    private let isReading: Bool
    /// A bookmark was just added: the button says so for a moment.
    @State private var addedAt: Date?
    @AppStorage(RecapPlan.daysKey) private var days = RecapPlan.defaultDays
    @Environment(\.playerRouter) private var playerRouter

    init(
        audiobook: AudiobookModel, showsBookmarks: Binding<Bool>?, readsAlong: Binding<Bool>?,
        onRecap: @escaping (RecapEntry) -> Void
    ) {
        self.audiobook = audiobook
        self.audiobookID = audiobook.id
        self.showsBookmarks = showsBookmarks
        self.readsAlong = readsAlong
        self.onRecap = onRecap
        isReading = readsAlong?.wrappedValue == true
    }

    nonisolated static func == (lhs: Self, rhs: Self) -> Bool {
        lhs.audiobookID == rhs.audiobookID && lhs.isReading == rhs.isReading
            && (lhs.readsAlong == nil) == (rhs.readsAlong == nil)
            && (lhs.showsBookmarks == nil) == (rhs.showsBookmarks == nil)
    }

    var body: some View {
        Menu {
            if let readsAlong {
                Button {
                    withHapticFeedback { readsAlong.wrappedValue.toggle() }
                } label: {
                    Label(
                        isReading
                            ? NSLocalizedString("Back to the Cover", comment: "Player: stop reading along")
                            : NSLocalizedString("Read Along", comment: "Player: show what is being said in place of the cover"),
                        systemImage: isReading ? "photo" : "text.alignleft"
                    )
                }
            }
            // While reading, the small cover is where the summary's own button was.
            if isReading, days > 0, ChapterNotes.shared.canTell(about: audiobook) {
                Menu { RecapMenuItems(onOpen: onRecap) } label: {
                    Label(
                        NSLocalizedString("Summary", comment: "Player: accessibility label of the menu of the story so far"),
                        systemImage: RecapEntry.story.symbol
                    )
                }
            }
            Button {
                withHapticFeedback {
                    addedAt = .now
                    let time = GlobalAudioManager.shared.getCurrentTime()
                    AudiobookManager.shared.createBookmark(
                        for: audiobook, at: time, title: BookmarkModel.defaultTitle(at: time), note: nil
                    )
                }
            } label: {
                Label(NSLocalizedString("Add Bookmark", comment: "Add bookmark button title"), systemImage: "bookmark.fill")
            }
            if let showsBookmarks {
                Button {
                    withHapticFeedback { showsBookmarks.wrappedValue = true }
                } label: {
                    Label {
                        Text(verbatim: "\(NSLocalizedString("Bookmarks", comment: "Bookmarks button title")) · \(audiobook.bookmarks.count)")
                    } icon: {
                        Image(systemName: "bookmark")
                    }
                }
                .accessibilityIdentifier(AccessibilityIdentifiers.Player.bookmarksButton)
            }
            if let playerRouter {
                Button {
                    withHapticFeedback { playerRouter.openPage(of: audiobook) }
                } label: {
                    Label(NSLocalizedString("Book Page", comment: "Player: open the audiobook's page in the Library"), systemImage: "book")
                }
            }
        } label: {
            Image(systemName: addedAt == nil ? "ellipsis" : "bookmark.fill")
                .font(.system(size: 20, weight: .bold))
                .foregroundStyle(addedAt == nil ? AnyShapeStyle(.primary) : AnyShapeStyle(.tint))
                .nudges(from: CGSize(width: 0, height: -13), scale: 1.18, fades: true, trigger: addedAt)
                .frame(maxWidth: .infinity, minHeight: 48)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .task(id: addedAt) {
            guard addedAt != nil else { return }
            // Once the menu is gone: VoiceOver would say its button over it.
            try? await Task.sleep(for: .seconds(0.5))
            guard !Task.isCancelled else { return }
            PlaybackCommands.announceBookmark()
            try? await Task.sleep(for: .seconds(1))
            if !Task.isCancelled { addedAt = nil }
        }
        .accessibilityLabel(NSLocalizedString("More", comment: "Book actions menu"))
        .accessibilityIdentifier(AccessibilityIdentifiers.Player.moreButton)
    }
}
