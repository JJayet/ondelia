import LibraryModels
import SwiftUI

/// The voice's controls: play, a line with a piece for each sentence, what is left, and the chapter the sentence
/// comes from.
struct RecapDock: View {
    let audiobook: AudiobookModel
    let length: RecapLength
    let isCover: Bool
    let onChapter: (Int) -> Void
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    private let player = RecapPlayer.shared
    private let notes = ChapterNotes.shared

    private var isActive: Bool { player.isActive(for: audiobook) && player.length == length }
    private var recap: Recap? { isActive ? player.recap : notes.told(length, of: audiobook) }
    private var unit: RecapUnit { ChapterNotes.unit(of: audiobook) }
    private var isSpeaking: Bool { isActive && (player.state == .speaking || player.state == .preparing) }

    var body: some View {
        HStack(spacing: 13) {
            Button(action: toggle) {
                Image(systemName: isSpeaking ? "pause.fill" : "play.fill")
                    .font(.system(size: 19, weight: .bold))
                    .foregroundStyle(.tint)
                    .contentTransition(.symbolEffect(.replace))
                    .frame(width: 50, height: 50)
                    .background(.primary.opacity(0.1), in: Circle())
                    .contentShape(Circle())
            }
            .buttonStyle(.plain)
            .disabled(recap == nil)
            .accessibilityLabel(isSpeaking
                ? NSLocalizedString("Pause the Summary", comment: "The story so far: the voice")
                : NSLocalizedString("Listen to the Summary", comment: "The story so far: the voice"))
            .accessibilityIdentifier(AccessibilityIdentifiers.Recap.playPauseButton)

            VStack(spacing: 0) {
                RecapPieces(recap: recap, isActive: isActive).padding(.top, 13)
                words
                    .scaledFont(13.5, weight: .medium)
                    .frame(minHeight: 44)
                    .padding(.top, -7)
            }
        }
        .padding(.leading, 8)
        .padding(.trailing, 18)
        .frame(minHeight: 66)
        .background(Color.sheet.opacity(0.9), in: Self.shape)
        .overlay { Self.shape.strokeBorder(Color.hairline, lineWidth: 0.5) }
    }

    /// A capsule, until larger text makes it taller.
    private static let shape = RoundedRectangle(cornerRadius: 33, style: .continuous)

    @ViewBuilder
    private var words: some View {
        if dynamicTypeSize.isAccessibilitySize {
            // One line leaves more of the page to the story.
            ViewThatFits(in: .horizontal) { line; stack }
        } else {
            line.lineLimit(1).minimumScaleFactor(0.85)
        }
    }

    private var stack: some View {
        VStack(alignment: .leading, spacing: 0) {
            timeLeft.padding(.top, 14)
            if let chapter { link(to: chapter) }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.bottom, 4)
    }

    private var line: some View {
        HStack {
            timeLeft
            Spacer()
            if let chapter { link(to: chapter) }
        }
    }

    private var timeLeft: some View { Text(left).foregroundStyle(Color.quietText).monospacedDigit() }

    private func link(to chapter: Int) -> some View {
        Button {
            withHapticFeedback { onChapter(chapter) }
        } label: {
            HStack(spacing: 4) {
                Text(unit.name(chapter))
                    .contentTransition(.numericText())
                    .animation(.easeInOut(duration: 0.25), value: chapter)
                Image(systemName: "chevron.right").scaledSymbol(9, weight: .heavy)
            }
            .fontWeight(.semibold)
            .accentText()
            .frame(minHeight: 44)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(unit.origin(chapter))
    }

    private var chapter: Int? {
        guard let recap else { return nil }
        let index = isActive ? player.index : 0
        return recap.chapters.indices.contains(index) ? recap.chapters[index] : nil
    }

    private var left: String {
        guard let recap else { return "" }
        if isActive, player.state == .ended {
            return NSLocalizedString("And now…", comment: "The story so far was told: the audiobook goes on")
        }
        return TimeInterval.timeLeftLabel(RecapButton.time(isActive ? player.timeLeft : recap.duration))
    }

    private func toggle() {
        withHapticFeedback(.medium) {
            if isActive { player.toggle() } else { player.start(audiobook, length, inPage: !isCover) }
        }
    }
}

/// A piece for each sentence, as wide as it is long to say.
private struct RecapPieces: View {
    let recap: Recap?
    let isActive: Bool
    private let player = RecapPlayer.shared

    var body: some View {
        if let sentences = recap?.sentences { pieces(sentences) } else { ProgressLine(value: 0) }
    }

    private func pieces(_ sentences: [String]) -> some View {
        GeometryReader { geometry in
            let gap: CGFloat = sentences.count > 16 ? 2 : 3
            let room = geometry.size.width - gap * CGFloat(sentences.count - 1)
            let total = max(sentences.reduce(0) { $0 + Recap.seconds(toSay: $1) }, 1)
            HStack(spacing: gap) {
                ForEach(Array(sentences.enumerated()), id: \.offset) { index, sentence in
                    ProgressLine(value: value(of: index))
                        .frame(width: max(1, room * Recap.seconds(toSay: sentence) / total))
                }
            }
        }
        .frame(height: 4)
        .accessibilityHidden(true)
    }

    private func value(of index: Int) -> Double {
        guard isActive, player.recap != nil else { return 0 }
        if player.state == .ended || index < player.index { return 1 }
        return index == player.index ? player.fraction : 0
    }
}
