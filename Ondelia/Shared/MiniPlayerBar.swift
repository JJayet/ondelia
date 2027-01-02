import LibraryModels
import SwiftUI
import UIKit

struct MiniPlayerBar: View {
    let audio = GlobalAudioManager.shared
    /// The player grows out of this bar and shrinks back into it.
    var morph: PlayerMorph?
    /// A row of the left half on iPhone Duo (see `FoldSplit`) rather than the tab accessory.
    var docked = false
    var onOpen: () -> Void = {}

    /// The system moves the accessory into the minimized tab bar when the user scrolls down.
    /// That strip is one tab-bar row tall: cover, title and play/pause fit, nothing else does.
    @Environment(\.tabViewBottomAccessoryPlacement) private var placement
    private var isInline: Bool { placement == .inline }
    var side: PlayerMorph.Side { docked ? .dockedBar : isInline ? .inlineBar : .expandedBar }

    @Environment(\.horizontalSizeClass) private var horizontalSizeClass

    var book: AudiobookModel? { audio.currentAudiobook }

    var body: some View {
        // The accessory's height is the system's and does not grow with the text.
        placedBar.holdsTextSize(at: .xxLarge)
    }

    @ViewBuilder private var placedBar: some View {
        Group {
            if docked {
                dockedBar
            } else if !isInline, horizontalSizeClass == .regular {
                wideBar
            } else {
                bar
            }
        }
        .buttonStyle(.plain)
        .frame(maxHeight: .infinity)
        .flies(.bar, on: side, with: morph)
        .contentShape(Rectangle())
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier(AccessibilityIdentifiers.MiniPlayer.container)
        // The gaps between the buttons open the player too. VoiceOver has `opener` for that.
        .onTapGesture { open() }
    }

    /// Not from the player's clock, which ticks four times a second. See `latestPosition`.
    private var chapterTitle: String? {
        book.flatMap { $0.sortedChapters.current(at: $0.latestPosition)?.displayTitle }
    }

    /// The chapter, then the time left in the audiobook: a long chapter name is the one cut.
    /// What the player has to say takes the place of both.
    var details: some View {
        Group {
            if let notice = audio.playbackNotice {
                Text(notice)
            } else if book?.isFinished == true, audio.playbackState != .playing {
                Text(NSLocalizedString("Completed", comment: "Filter: completed books"))
            } else if let timeLeft = book?.timeLeft {
                if let chapterTitle {
                    ViewThatFits(in: .horizontal) {
                        HStack(spacing: 0) {
                            // No room for a readable piece of its name: the time alone, below.
                            Text(chapterTitle).frame(idealWidth: Self.readableChapter)
                            Text(verbatim: " · \(timeLeft.timeLeftInline)").layoutPriority(1)
                        }
                        Text(timeLeft.timeLeftLabel)
                    }
                } else {
                    Text(timeLeft.timeLeftLabel)
                }
            }
        }
        .font(.footnote)
        .foregroundStyle(.secondary)
        .lineLimit(1)
    }

    private static let readableChapter: CGFloat = 56
    private static let readableTitle: CGFloat = 120

    /// Skip leaves before the title is cut to nothing: the bar is narrow on a folded iPhone Duo.
    private var bar: some View {
        ViewThatFits(in: .horizontal) {
            if !isInline { bar(canSkip: true) }
            bar(canSkip: false)
        }
    }

    private func bar(canSkip: Bool) -> some View {
        HStack(spacing: 12) {
            opener(spacing: 12) {
                cover(size: isInline ? 28 : 40)
                titleAndDetails
                    .frame(minWidth: 0, idealWidth: Self.readableTitle, maxWidth: .infinity, alignment: .leading)
            }

            Button {
                if audio.playbackState != .loading {
                    withHapticFeedback(.medium) { audio.togglePlayback() }
                }
            } label: {
                PlayPauseIcon()
                    .controlSize(.small)
                    .frame(width: 44, height: 44)
                    .contentShape(Rectangle())
            }
            .namesPlayButton(for: audio)

            if canSkip {
                skipButton(.forward) { Image(systemName: $0) }
            }
        }
        .font(.title3)
        .padding(.leading, 12)
        .padding(.trailing, 4)
    }

    /// The cover and the name, one button: what is playing, and the way to the player.
    func opener(spacing: CGFloat, @ViewBuilder label: () -> some View) -> some View {
        Button { open() } label: {
            HStack(spacing: spacing) { label() }
                .frame(maxHeight: .infinity)
                .contentShape(Rectangle())
        }
        .accessibilityHint(NSLocalizedString("Opens the player.", comment: "Mini player: accessibility hint of the cover and the title"))
        .accessibilityShowsLargeContentViewer { Text(book?.title ?? AudiobookModel.unknownTitle) }
    }

    private func open() { withHapticFeedback { onOpen() } }

    func cover(size: CGFloat) -> some View {
        CoverArtView(audiobook: book, size: size, cornerRadius: side.coverCornerRadius)
            .accessibilityHidden(true)
            .flies(.cover, on: side, with: morph)
    }

    var titleAndDetails: some View {
        VStack(alignment: .leading, spacing: 1) {
            PlayerTitle(title: book?.title, isInMiniPlayer: true).flies(.title, on: side, with: morph)
            if !isInline { details }
        }
    }
}

#Preview {
    MiniPlayerBar()
}
