import LibraryModels
import SwiftUI

// MARK: - The player on a large screen
//
// The phone's controls, and room for what it opens as a sheet: iPad and Mac keep the chapters and
// the bookmarks beside them. Around iPhone Duo's fold there is only room for the cover on one side
// and the controls on the other.
extension PlayerView {
    /// The controls on the left and the lists on the right, or under them in a tall window.
    @ViewBuilder
    func wideLayout(in size: CGSize) -> some View {
        Group {
            if size.width > size.height {
                HStack(spacing: WideLayout.spacing(40, in: size.width)) {
                    stage { flexibleCover(maxSide: 372) }
                        .padding(.vertical, 20)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        .closesOnSwipe(closePlayer)
                    contentsPanel
                        .frame(width: min(360, size.width * 0.4))
                        .padding(.vertical, 28)
                }
                .padding(.leading, 60)
            } else {
                VStack(spacing: 24) {
                    stage { flyingCover(side: min(330, size.height * 0.28)) }
                        .fixedSize(horizontal: false, vertical: true)
                        .padding(.top, 48)
                        .frame(maxWidth: .infinity)
                        .closesOnSwipe(closePlayer)
                    contentsPanel
                        .frame(maxWidth: 640)
                        .padding(.bottom, 24)
                }
                .padding(.leading, 28)
            }
        }
        .padding(.trailing, 28)
        .overlay(alignment: .topLeading) { closeButton }
    }

    /// What there is to look through in the audiobook, always in sight.
    private var contentsPanel: some View {
        BookContentsView(audiobook: audiobook, opensOn: .chapters, isPanel: true).equatable()
    }

    // MARK: Either side of the fold

    var foldCover: some View {
        flexibleCover(maxSide: 384)
            .padding(.horizontal, 12)
            .padding(.vertical, 20)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .closesOnSwipe(closePlayer)
            .overlay(alignment: .topLeading) { closeButton }
    }

    var foldControls: some View {
        controls(opensChapters: true)
            .frame(maxWidth: 356, maxHeight: .infinity)
            .frame(maxWidth: .infinity)
            .closesOnSwipe(closePlayer)
    }

    // MARK: Pieces

    private func stage(@ViewBuilder cover: () -> some View) -> some View {
        VStack(spacing: 0) {
            cover()
            controls(opensChapters: false).padding(.top, 24)
        }
        .frame(maxWidth: 440)
    }

    private func controls(opensChapters: Bool) -> some View {
        VStack(spacing: 0) {
            titleAndTimeLeft
            chapterRow(opensList: opensChapters).padding(.top, 18)
            ChapterScrubber(chapters: chapters).padding(.top, 20)
            transport(playSize: 78).padding(.top, 16)
            actions(showsBookmarks: opensChapters).padding(.top, 10)
            PlayerSlot(audiobook: audiobook)
            playerTips
        }
    }

    private var closeButton: some View {
        Button {
            withHapticFeedback { closePlayer() }
        } label: {
            Image(systemName: "chevron.down")
                .font(.system(size: 17, weight: .semibold))
                .frame(width: 44, height: 44)
                .background(Color.quietFill, in: Circle())
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .keyboardShortcut(.cancelAction)
        .padding(.top, 12)
        .padding(.leading, 20)
        .accessibilityLabel(NSLocalizedString("Close Player", comment: "Close player accessibility label"))
        .accessibilityIdentifier(AccessibilityIdentifiers.Player.closeButton)
    }
}

private extension View {
    /// The gaps between the controls take the swipe that closes the player too. Not the lists beside
    /// them, which scroll.
    func closesOnSwipe(_ close: @escaping () -> Void) -> some View {
        contentShape(Rectangle()).gesture(SwipeDownGesture { close() })
    }
}
