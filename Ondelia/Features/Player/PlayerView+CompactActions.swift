import LibraryModels
import SwiftUI

// MARK: - The phone's player, under the transport
extension PlayerView {
    // MARK: Actions

    /// Speed, sleep timer, AirPlay, and the rest behind "···".
    var compactActions: some View {
        HStack(spacing: 0) {
            speedMenu {
                Text(PlaybackSpeed.displayName(playbackRate))
                    .scaledFont(16, weight: .semibold)
                    .frame(maxWidth: .infinity, minHeight: 48)
                    .contentShape(Rectangle())
            }

            sleepMenu {
                HStack(spacing: 6) {
                    Image(systemName: sleepTimeRemaining > 0 ? "moon.fill" : "moon")
                        .font(.system(size: 19, weight: .medium))
                    // A running timer keeps its countdown beside the moon.
                    if sleepTimeRemaining > 0 {
                        Text(sleepTimeRemaining.clockFormatted)
                            .scaledFont(14, weight: .semibold)
                            .monospacedDigit()
                            .lineLimit(1)
                            .minimumScaleFactor(0.7)
                    }
                }
                .foregroundStyle(sleepTimeRemaining > 0 ? AnyShapeStyle(.tint) : AnyShapeStyle(.primary))
                .frame(maxWidth: .infinity, minHeight: 48)
                .contentShape(Rectangle())
            }

            RoutePickerButton(isBare: true).frame(maxWidth: .infinity)

            moreMenu
        }
    }

    private var moreMenu: some View {
        Menu {
            Button {
                withHapticFeedback {
                    let time = currentTime
                    audiobookManager.createBookmark(
                        for: audiobook, at: time, title: BookmarkModel.defaultTitle(at: time), note: nil
                    )
                }
            } label: {
                Label(NSLocalizedString("Add Bookmark", comment: "Add bookmark button title"), systemImage: "bookmark.fill")
            }
            Button {
                withHapticFeedback { showingBookmarks = true }
            } label: {
                Label {
                    Text(verbatim: "\(NSLocalizedString("Bookmarks", comment: "Bookmarks button title")) · \(audiobook.bookmarks.count)")
                } icon: {
                    Image(systemName: "bookmark")
                }
            }
            .accessibilityIdentifier(AccessibilityIdentifiers.Player.bookmarksButton)
            Button {
                withHapticFeedback { showingTranscription = true }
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

    // MARK: Slot

    /// The end of an audiobook: when the next one shows itself.
    private static let endingSoon: TimeInterval = 15 * 60

    var compactSlot: some View {
        ZStack {
            if let credits = audioManager.creditsAtPlayhead {
                slotButton(skipCreditsTitle(credits.kind), systemImage: "forward.end.fill") {
                    audioManager.skipCreditsAtPlayhead()
                }
                .accessibilityIdentifier(AccessibilityIdentifiers.Player.skipCreditsRow)
            } else if let origin = audioManager.undoSeekOrigin {
                slotButton(undoSeekTitle(origin), systemImage: "arrow.uturn.backward") {
                    audioManager.undoLastSeek()
                }
                .accessibilityIdentifier(AccessibilityIdentifiers.Player.undoSeekRow)
            } else if duration > 0, bookTimeLeft <= Self.endingSoon {
                NextBookRowView(audiobook: audiobook).equatable()
            }
        }
        .frame(maxWidth: .infinity, minHeight: 44)
    }

    private func slotButton(_ title: String, systemImage: String, action: @escaping () -> Void) -> some View {
        Button {
            withHapticFeedback { action() }
        } label: {
            HStack(spacing: 9) {
                Image(systemName: systemImage)
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(.tint)
                Text(title)
                    .scaledFont(14, weight: .medium)
                    .monospacedDigit()
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
            }
            .padding(.horizontal, 8)
            .frame(minHeight: 44)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    /// "Back to 12:34", offered for a minute after a jump the listener may not have meant, or
    /// what was skipped when the jump was the player's own.
    private func undoSeekTitle(_ origin: TimeInterval) -> String {
        let back = String(
            format: NSLocalizedString("Back to %@", comment: "Player: undo the last seek, with the position it left"),
            origin.clockFormatted
        )
        guard let skipped = audioManager.skippedCredits, skipped.origin == origin else { return back }
        let what = switch skipped.kind {
        case .opening: NSLocalizedString("Skipped opening credits", comment: "Player: playback just skipped the opening credits")
        case .closing: NSLocalizedString("Skipped closing credits", comment: "Player: playback just skipped the closing credits")
        }
        return "\(what) · \(back)"
    }

    /// Offered while credits play: one tap goes to where the audiobook picks up again.
    private func skipCreditsTitle(_ kind: CreditsSpan.Kind) -> String {
        kind == .opening
            ? NSLocalizedString("Skip opening credits", comment: "Player: skip the opening credits playing now")
            : NSLocalizedString("Skip closing credits", comment: "Player: skip the closing credits playing now")
    }
}
