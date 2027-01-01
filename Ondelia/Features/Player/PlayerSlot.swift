import LibraryModels
import SwiftUI

/// The last row of the phone's player, always there, empty or not: credits to skip, a jump to
/// undo, the recap to hear again, or, at the end of an audiobook, the next one. A view of its own:
/// which of them it is depends on the playback position.
struct PlayerSlot: View {
    let audiobook: AudiobookModel
    private let audioManager = GlobalAudioManager.shared

    /// The end of an audiobook: when the next one shows itself.
    private static let endingSoon: TimeInterval = 15 * 60

    private var isEndingSoon: Bool {
        audioManager.getDuration() > 0 && audioManager.timeLeft(at: audioManager.getCurrentTime()) <= Self.endingSoon
    }

    var body: some View {
        ZStack {
            if let credits = audioManager.creditsAtPlayhead {
                button(skipCreditsTitle(credits.kind), systemImage: "forward.end.fill") {
                    audioManager.skipCreditsAtPlayhead()
                }
                .accessibilityIdentifier(AccessibilityIdentifiers.Player.skipCreditsRow)
            } else if let origin = audioManager.undoSeekOrigin {
                button(undoSeekTitle(origin), systemImage: "arrow.uturn.backward") {
                    audioManager.undoLastSeek()
                }
                .accessibilityIdentifier(AccessibilityIdentifiers.Player.undoSeekRow)
            } else if RecapPlayer.shared.replayable == audiobook.id {
                button(
                    NSLocalizedString("Hear the Summary Again", comment: "Player: right after the recap"),
                    systemImage: "clock.arrow.circlepath"
                ) { RecapPlayer.shared.replay() }
                .accessibilityIdentifier(AccessibilityIdentifiers.Player.replayRecapRow)
            } else if isEndingSoon {
                NextBookRowView(audiobook: audiobook).equatable()
            }
        }
        .frame(maxWidth: .infinity, minHeight: 44)
    }

    private func button(_ title: String, systemImage: String, action: @escaping () -> Void) -> some View {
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
