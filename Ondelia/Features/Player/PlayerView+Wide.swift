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
        .overlay(alignment: .topLeading) { corner(VStackLayout(spacing: 8)) }
    }

    /// What there is to look through in the audiobook, always in sight.
    private var contentsPanel: some View {
        BookContentsView(audiobook: audiobook, opensOn: .chapters, isPanel: true).equatable()
            .takesOwnTextSize()
            .fadesInFlight(2, with: playerRouter?.morph)
    }

    // MARK: Either side of the fold

    var foldCover: some View {
        ZStack {
            readAlong.padding(.top, 44)
            flexibleCover(maxSide: readsAlong ? .infinity : 384, readingMiddle: 10)
        }
            .padding(.horizontal, 12)
            .padding(.vertical, 20)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .closesOnSwipe(closePlayer)
            .overlay(alignment: .topLeading) { corner(HStackLayout(spacing: 8)) }
    }

    var foldControls: some View {
        controls(hasPanel: false)
            .frame(maxWidth: 356, maxHeight: .infinity)
            .frame(maxWidth: .infinity)
            .closesOnSwipe(closePlayer)
    }

    // MARK: Pieces

    private func stage(@ViewBuilder cover: () -> some View) -> some View {
        VStack(spacing: 0) {
            cover()
            controls(hasPanel: true).padding(.top, 24)
        }
        .frame(maxWidth: 440)
    }

    /// `hasPanel`: the chapters, the bookmarks and the text are beside them.
    private func controls(hasPanel: Bool) -> some View {
        let morph = playerRouter?.morph
        return VStack(spacing: 0) {
            titleAndTimeLeft.fadesInFlight(with: morph)
            chapterRow(opensList: !hasPanel, inPopover: true).padding(.top, 18).fadesInFlight(0, with: morph)
            ChapterScrubber(chapters: chapters).padding(.top, 20).fadesInFlight(1, with: morph)
            transport(playSize: 78).padding(.top, 16).fadesInFlight(2, with: morph)
            actions(hasPanel: hasPanel).padding(.top, 10).fadesInFlight(3, with: morph)
            PlayerSlot(audiobook: audiobook).fadesInFlight(4, with: morph)
            playerTips
        }
    }

    private func corner(_ layout: some Layout) -> some View {
        layout {
            closeButton
            RecapMenu(audiobook: audiobook, onOpen: openRecap).equatable()
        }
        .fadesInFlight(with: playerRouter?.morph)
        .padding(.top, 12)
        .padding(.leading, 20)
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
        .accessibilityLabel(NSLocalizedString("Close Player", comment: "Close player accessibility label"))
        .accessibilityShowsLargeContentViewer {
            Label(NSLocalizedString("Close Player", comment: "Close player accessibility label"), systemImage: "chevron.down")
        }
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
