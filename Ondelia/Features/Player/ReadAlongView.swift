import LibraryModels
import SwiftUI

/// What is being said, to read while listening: in the player, where the cover was, and beside it on
/// iPad and Mac.
struct ReadAlongView: View {
    let audiobook: AudiobookModel
    @State private var transcript: ChapterTranscript
    /// The transcript on its own screen, to search it or change its language.
    @State private var showsTranscript = false
    private let audio = GlobalAudioManager.shared

    init(audiobook: AudiobookModel) {
        self.audiobook = audiobook
        _transcript = State(initialValue: ChapterTranscript(of: audiobook))
    }

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 8) {
                Text(transcript.title)
                    .scaledFont(14.5, weight: .semibold)
                    .accentText()
                    .lineLimit(1)
                    .frame(maxWidth: .infinity, alignment: .leading)
                Button {
                    withHapticFeedback { showsTranscript = true }
                } label: {
                    Image(systemName: "magnifyingglass")
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(Color.quietText)
                        .frame(width: 44, height: 44)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(NSLocalizedString("Search the Text", comment: "Reading along: open the transcript's own screen"))
            }
            .padding(.leading, 10)
            text
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .mask(LinearGradient(
                    stops: [
                        .init(color: .clear, location: 0), .init(color: .black, location: 0.04),
                        .init(color: .black, location: 0.9), .init(color: .clear, location: 1)
                    ],
                    startPoint: .top, endPoint: .bottom
                ))
        }
        .follows(transcript)
        .sheet(isPresented: $showsTranscript) { TranscriptionView(audiobook: audiobook) }
        .accessibilityIdentifier(AccessibilityIdentifiers.Player.readAlong)
    }

    @ViewBuilder
    private var text: some View {
        if transcript.isStreamed {
            TranscriptionStreamedView(audiobook: audiobook)
        } else if transcript.failed || transcript.isMissing {
            TranscriptionEmptyView(reason: transcript.problem) { withHapticFeedback { transcript.retry() } }
        } else if transcript.sentences.isEmpty {
            if transcript.isLoaded {
                TranscriptionEmptyView(reason: transcript.problem) { withHapticFeedback { transcript.refresh() } }
            } else {
                PreparingText().scrollsWhenLarge()
            }
        } else {
            GeometryReader { geometry in
                TranscriptSyncView(
                    sentences: transcript.sentences, isReading: true, isFollowing: $transcript.followsPlayback
                ) { time in
                    audio.seek(to: time)
                    if audio.playbackState == .paused { audio.togglePlayback() }
                }
                // The last line can come up to where the others are read.
                .contentMargins(.bottom, geometry.size.height * 0.62, for: .scrollContent)
            }
        }
    }
}

/// One sentence, each of its words lit as it is said. The one being spoken is the only one that watches
/// the clock. All are the same view, spoken or not: another one in its place would fade in over its neighbours.
struct SpokenLine: View {
    let sentence: TranscriptSentence
    let isActive: Bool

    var body: some View {
        SpokenWords(sentence: sentence, isActive: isActive)
        .scaledFont(22, weight: .bold)
        .tracking(-0.45)
        .lineSpacing(3)
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(sentence.text)
    }
}

private struct SpokenWords: View {
    let sentence: TranscriptSentence
    let isActive: Bool
    private let audio = GlobalAudioManager.shared
    /// The player's clock moves four times a second, and a word may be shorter than that.
    @State private var tick = (time: TimeInterval(0), date: Date.now)

    var body: some View {
        let isPlaying = isActive && audio.playbackState == .playing
        TimelineView(.animation(minimumInterval: 0.08, paused: !isPlaying)) { timeline in
            let ahead = isPlaying ? min(max(timeline.date.timeIntervalSince(tick.date), 0), 0.5) : 0
            let time = tick.time + ahead * Double(audio.getPlaybackRate()) + 0.05
            // No longer spoken, its words go out together, as they were.
            LitText(words: words, lit: sentence.words.count { $0.start <= time }, isCurrent: isActive)
        }
        .onChange(of: isActive ? audio.getCurrentTime() : nil, initial: true) { _, time in
            if let time { tick = (time, .now) }
        }
    }

    private var words: [String] {
        guard let first = sentence.words.first else { return [sentence.text] }
        // The recogniser puts the space before the word.
        return [String(first.text.drop { $0 == " " })] + sentence.words.dropFirst().map(\.text)
    }
}

/// A sentence, the first `lit` of its words brighter than those still to be said. None is once it is not the
/// current one.
struct LitText: View {
    /// Spaces included.
    let words: [String]
    let lit: Int
    var isCurrent = true
    @Environment(\.colorSchemeContrast) private var contrast

    var body: some View {
        text
            .textRenderer(LitWords(
                lit: Double(lit), level: isCurrent ? 1 : 0, unlit: contrast == .increased ? 0.66 : LitWords.unlit
            ))
            .animation(.easeOut(duration: 0.2), value: lit)
            .animation(.easeInOut(duration: 0.3), value: isCurrent)
    }

    private var text: Text {
        var line = LocalizedStringKey.StringInterpolation(literalCapacity: 0, interpolationCount: words.count)
        for (index, word) in words.enumerated() {
            line.appendInterpolation(Text(verbatim: word).customAttribute(WordIndex(value: index)))
        }
        return Text(LocalizedStringKey(stringInterpolation: line))
    }
}

private struct WordIndex: TextAttribute {
    let value: Int
}

/// Draws the first `lit` words whole and the others faded. At `level` 0, all are.
private struct LitWords: TextRenderer {
    /// Any fainter, large text could no longer be read on the colour of some covers.
    static let unlit = 0.46

    var lit: Double
    var level: Double
    let unlit: Double
    var animatableData: AnimatablePair<Double, Double> {
        get { AnimatablePair(lit, level) }
        set { (lit, level) = (newValue.first, newValue.second) }
    }

    func draw(layout: Text.Layout, in context: inout GraphicsContext) {
        for run in layout.flatMap({ $0 }) {
            let index = Double(run[WordIndex.self]?.value ?? 0)
            var word = context
            word.opacity = unlit + (1 - unlit) * min(max(lit - index, 0), 1) * level
            word.draw(run)
        }
    }
}

/// The chapter is being transcribed: lines still to come, and what is going on.
private struct PreparingText: View {
    @State private var isPulsing = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            ForEach(Array([0.96, 0.82, 0.58].enumerated()), id: \.offset) { index, share in
                GeometryReader { geometry in
                    Capsule()
                        .fill(.primary.opacity(0.18))
                        .frame(width: geometry.size.width * share)
                        .opacity(isPulsing ? 0.45 : 1)
                        .animation(
                            reduceMotion ? nil : .easeInOut(duration: 0.8).repeatForever().delay(Double(index) * 0.16),
                            value: isPulsing
                        )
                }
                .frame(height: 17)
                .padding(.bottom, 13)
                .rises(index, by: 60, every: 0.045, after: 0.07)
            }
            Text(NSLocalizedString("The text of this chapter is on its way", comment: "Reading along: the chapter is being transcribed"))
                .scaledFont(16.5, weight: .semibold)
                .padding(.top, 5)
                .rises(3, by: 60, every: 0.045, after: 0.07)
            Text(explanation)
                .scaledFont(14.5)
                .foregroundStyle(Color.quietText)
                .padding(.top, 4)
                .rises(4, by: 60, every: 0.045, after: 0.07)
            Spacer(minLength: 0)
        }
        .fixedSize(horizontal: false, vertical: false)
        .padding(.top, 12)
        .padding(.horizontal, 10)
        .onAppear { isPulsing = true }
    }

    private var explanation: String {
        SpeechTranscriptionManager.shared.isDownloadingModel
            ? NSLocalizedString("Downloading language model…", comment: "Transcription loader: the speech model is being fetched")
            : NSLocalizedString(
                "It is written on your device, from the voice. You can go on listening.",
                comment: "Reading along: the chapter is being transcribed"
            )
    }
}
