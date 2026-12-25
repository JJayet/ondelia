import LibraryModels
import SwiftUI
import UIKit

struct MiniPlayerBar: View {
    let audio = GlobalAudioManager.shared
    /// The zoom into the full player flies from here.
    let namespace: Namespace.ID
    /// A row of the left half on iPhone Duo (see `FoldSplit`) rather than the tab accessory.
    var docked = false

    /// The system moves the accessory into the minimized tab bar when the user scrolls down.
    /// That strip is one tab-bar row tall: cover, title and play/pause fit, nothing else does.
    @Environment(\.tabViewBottomAccessoryPlacement) private var placement
    private var isInline: Bool { placement == .inline }

    @Environment(\.horizontalSizeClass) private var horizontalSizeClass

    var book: AudiobookModel? { audio.currentAudiobook }

    var body: some View {
        // The accessory's height is the system's and does not grow with the text.
        placedBar.dynamicTypeSize(...DynamicTypeSize.xxLarge)
    }

    @ViewBuilder private var placedBar: some View {
        // The accessory exists twice — expanded above the tab bar and inline inside it — and
        // a source on both sends the zoom to whichever the system resolves first, which was
        // the hidden inline copy: the player shrank into the bottom-left corner.
        if isInline {
            bar
        } else if horizontalSizeClass == .regular || docked {
            // Regular width: the accessory is the pane's transport (MiniPlayerBar+Wide.swift),
            // and the player opens as a tab rather than flying out of here.
            wideBar
        } else {
            bar.matchedTransitionSource(id: "MINIPLAYER", in: namespace)
        }
    }

    /// Not from the player's clock, which ticks four times a second. See `latestPosition`.
    private var chapterTitle: String? {
        book.flatMap { $0.sortedChapters.current(at: $0.latestPosition)?.displayTitle }
    }

    /// The chapter, then the time left in the audiobook: a long chapter name is the one cut.
    /// What the player has to say takes the place of both.
    private var details: some View {
        HStack(spacing: 0) {
            if let notice = audio.playbackNotice {
                Text(notice)
            } else if let timeLeft = book?.timeLeft {
                if let chapterTitle {
                    Text(chapterTitle)
                    Text(verbatim: " · \(timeLeft.timeLeftInline)").layoutPriority(1)
                } else {
                    Text(timeLeft.timeLeftLabel)
                }
            }
        }
        .font(.footnote)
        .foregroundStyle(.secondary)
        .lineLimit(1)
    }

    private var bar: some View {
        HStack(spacing: 12) {
            CoverArtView(audiobook: book, size: isInline ? 28 : 40, cornerRadius: isInline ? 7 : 8)

            VStack(alignment: .leading, spacing: 1) {
                Text(book?.title ?? AudiobookModel.unknownTitle)
                    .font(.subheadline).fontWeight(.medium)
                    .lineLimit(1)
                    // As in the player: the volume is at the end.
                    .truncationMode(.middle)
                if !isInline { details }
            }

            Spacer(minLength: 8)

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
            .accessibilityLabel(PlayPauseIcon.label(for: audio.playbackState))
            .accessibilityIdentifier(AccessibilityIdentifiers.MiniPlayer.playPauseButton)

            if !isInline {
                Button {
                    withHapticFeedback { audio.skipForward() }
                } label: {
                    Image(systemName: "goforward.\(ThemeManager.shared.skipForwardInterval.rawValue)")
                        .frame(width: 44, height: 44)
                        .contentShape(Rectangle())
                }
                .accessibilityLabel(NSLocalizedString("Skip Forward", comment: "Skip forward accessibility label"))
            }
        }
        .font(.title3)
        .buttonStyle(.plain)
        .padding(.leading, 12)
        .padding(.trailing, 4)
        // The accessory is one tap target: without a shape, the gaps between cover, text and
        // buttons swallow the tap that expands the player.
        .contentShape(Rectangle())
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier(AccessibilityIdentifiers.MiniPlayer.container)
    }
}

#Preview {
    @Previewable @Namespace var namespace
    MiniPlayerBar(namespace: namespace)
}
