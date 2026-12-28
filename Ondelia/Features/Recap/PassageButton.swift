import LibraryModels
import SwiftUI

/// "Listen to the Passage": about a minute of the audiobook, on the spot. The listener keeps their place in it.
struct PassageButton: View {
    let audiobook: AudiobookModel
    let start: TimeInterval
    /// Beside the words it is about, with none of its own.
    var isCompact = false
    private let player = PassagePlayer.shared

    var body: some View {
        let isPlaying = player.isPlaying(audiobook, from: start)
        let title = isPlaying
            ? NSLocalizedString("Stop", comment: "Stop what is in progress")
            : NSLocalizedString("Listen to the Passage", comment: "The story so far: hear again where this was told")
        Button {
            withHapticFeedback { player.toggle(audiobook, from: start) }
        } label: {
            HStack(spacing: 8) {
                Image(systemName: isPlaying ? "stop.fill" : "play.fill")
                    .font(.system(size: 10, weight: .bold))
                    .contentTransition(.symbolEffect(.replace))
                    .frame(width: 26, height: 26)
                    .overlay { PassageRing(isPlaying: isPlaying) }
                if !isCompact { Text(title).scaledFont(14.5, weight: .semibold).lineLimit(1) }
            }
            .accentText()
            .frame(minWidth: 44, minHeight: 44)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(title)
        .accessibilityIdentifier(AccessibilityIdentifiers.Recap.passageButton)
    }
}

/// How far the passage is. A view of its own: it moves several times a second.
private struct PassageRing: View {
    let isPlaying: Bool

    var body: some View {
        ZStack {
            Circle().strokeBorder(.tint.opacity(0.35), lineWidth: 1.5)
            if isPlaying {
                Circle()
                    .inset(by: 0.75)
                    .trim(from: 0, to: PassagePlayer.shared.fraction)
                    .stroke(.tint, style: StrokeStyle(lineWidth: 1.5, lineCap: .round))
                    .rotationEffect(.degrees(-90))
            }
        }
    }
}
