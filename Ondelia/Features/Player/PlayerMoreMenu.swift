import LibraryModels
import SwiftUI

/// "···" on the player: what there is no room for beside it. Used with `.equatable()`:
/// see `PlayerMenuStyle`.
struct PlayerMoreMenu: View, Equatable {
    let audiobook: AudiobookModel
    /// None where the bookmarks are already in sight.
    let showsBookmarks: Binding<Bool>?
    @Binding var showsTranscript: Bool
    /// The audiobook's id, held as a value so `==` can read it off the main actor.
    private let audiobookID: UUID
    @Environment(\.playerRouter) private var playerRouter

    init(audiobook: AudiobookModel, showsBookmarks: Binding<Bool>?, showsTranscript: Binding<Bool>) {
        self.audiobook = audiobook
        self.audiobookID = audiobook.id
        self.showsBookmarks = showsBookmarks
        _showsTranscript = showsTranscript
    }

    nonisolated static func == (lhs: Self, rhs: Self) -> Bool {
        lhs.audiobookID == rhs.audiobookID && (lhs.showsBookmarks == nil) == (rhs.showsBookmarks == nil)
    }

    var body: some View {
        Menu {
            Button {
                withHapticFeedback {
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
            Button {
                withHapticFeedback { showsTranscript = true }
            } label: {
                Label(NSLocalizedString("Transcript", comment: "Transcription button title"), systemImage: "text.alignleft")
            }
            if let playerRouter {
                Button {
                    withHapticFeedback { playerRouter.openPage(of: audiobook) }
                } label: {
                    Label(NSLocalizedString("Book Page", comment: "Player: open the audiobook's page in the Library"), systemImage: "book")
                }
            }
        } label: {
            Image(systemName: "ellipsis")
                .font(.system(size: 20, weight: .bold))
                .frame(maxWidth: .infinity, minHeight: 48)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(NSLocalizedString("More", comment: "Book actions menu"))
        .accessibilityIdentifier(AccessibilityIdentifiers.Player.moreButton)
    }
}
