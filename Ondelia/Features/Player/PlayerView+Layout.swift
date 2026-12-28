import LibraryModels
import SwiftUI
import TipKit
import UIKit

extension PlayerView {
    // MARK: - Full Player View
    //
    // The phone's layout is PlayerView+Compact.swift, the larger ones PlayerView+Wide.swift.
    @ViewBuilder
    func fullPlayerView(geometry: GeometryProxy) -> some View {
        ZStack {
            // Two backdrops that cross-fade let through what is under them: the player's black.
            PageBackground()
            // Keyed on the book: rolling into the next one cross-fades the backdrop instead of
            // swapping it in one frame. The rest of the screen redraws in place under the same
            // animation, so title and rows settle rather than jump.
            BookBackdrop(audiobook: audiobook)
                .id(audiobook.id)
                .transition(.opacity)

            Group {
                if horizontalSizeClass == .regular {
                    FoldSplit(showsMiniPlayer: false) {
                        foldCover
                    } secondary: {
                        foldControls
                    } fallback: {
                        // A window made very narrow is a phone's.
                        if geometry.size.width >= WideLayout.minimumWidth {
                            wideLayout(in: geometry.size)
                        } else {
                            swipedCompactLayout
                        }
                    }
                } else {
                    swipedCompactLayout
                }
            }
        }
        .animation(reduceMotion ? nil : .easeInOut(duration: 0.6), value: audiobook.id)
    }

    private var swipedCompactLayout: some View {
        compactLayout
            .padding(.horizontal, 16)
            .frame(maxWidth: .infinity)
            // The gaps between the controls take the swipe too.
            .contentShape(Rectangle())
            .gesture(SwipeDownGesture { closePlayer() })
    }

    // MARK: - Tips
    //
    // Inline, not popovers: a popover anchored on a chip sat on top of it and ate its taps.
    // TipKit shows at most one of these at a time, so the slot never stacks.
    @ViewBuilder
    var playerTips: some View {
        TipView(ChaptersTip())
        TipView(SleepTimerTip())
    }

    /// Clears the router's presentation, or dismisses when there is no router (previews).
    func closePlayer() {
        if let router = playerRouter {
            router.presented = nil
        } else {
            dismiss()
        }
    }

    /// "Author · narrated by X", collapsed to the author alone when there is no narrator.
    var credits: String {
        let author = audiobook.author ?? AudiobookModel.unknownAuthor
        guard let narrator = audiobook.narrator else { return author }
        return String(
            format: NSLocalizedString("%@ · narrated by %@", comment: "Author and narrator credit"),
            author,
            narrator
        )
    }

    /// The chapter at `time`, or the audiobook's name when it has none there.
    func chapterTitle(in chapters: [ChapterModel], at time: TimeInterval) -> String {
        chapters.current(at: time)?.displayTitle ?? audiobook.title ?? AudiobookModel.unknownTitle
    }
}
