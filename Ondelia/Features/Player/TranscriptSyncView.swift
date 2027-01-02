import SwiftUI

/// The transcript lined up against playback: the sentence being spoken is highlighted, and
/// tapping any sentence seeks to it.
///
/// This layer is the only one that watches the clock. It turns the 4 Hz position into a
/// sentence id, and the rows below only rebuild when that id changes.
struct TranscriptSyncView: View {
    let sentences: [TranscriptSentence]
    /// In the player, to read along: large, without the times, each word lit as it is said.
    var isReading = false
    var searchText = ""
    /// The search match to scroll to.
    var searchFocus: TranscriptMatch?
    /// Whether the list keeps the line being spoken in view. Scrolling by hand turns it off,
    /// so the listener can read elsewhere; the pill, or seeking to a line, turns it back on.
    @Binding var isFollowing: Bool
    let onSeek: (TimeInterval) -> Void
    private let audio = GlobalAudioManager.shared

    var body: some View {
        TranscriptRows(
            sentences: sentences,
            isReading: isReading,
            activeID: sentences.sentenceID(at: audio.getCurrentTime()),
            searchText: searchText,
            searchFocus: searchFocus,
            isFollowing: isFollowing,
            setFollowing: { isFollowing = $0 },
            onSeek: onSeek
        )
        .equatable()
    }
}

/// A `List`, not a `LazyVStack`: the collection view underneath keeps only the visible rows
/// alive and can jump to any row without laying out the thousands before it.
private struct TranscriptRows: View, Equatable {
    let sentences: [TranscriptSentence]
    let isReading: Bool
    let activeID: TranscriptSentence.ID?
    let searchText: String
    let searchFocus: TranscriptMatch?
    let isFollowing: Bool
    let setFollowing: (Bool) -> Void
    let onSeek: (TimeInterval) -> Void
    /// The first lines come up one after another; those scrolled to later are there already.
    @State private var isEntering = true
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// Reading along, the line being spoken is near the top, over what comes next.
    private var anchor: UnitPoint { isReading ? UnitPoint(x: 0.5, y: 0.24) : .center }
    private var scroll: Animation? {
        reduceMotion ? nil : isReading ? Motion.rise : .easeInOut(duration: 0.3)
    }

    nonisolated static func == (lhs: Self, rhs: Self) -> Bool {
        lhs.activeID == rhs.activeID && lhs.sentences == rhs.sentences
            && lhs.searchText == rhs.searchText && lhs.searchFocus == rhs.searchFocus
            && lhs.isFollowing == rhs.isFollowing
    }

    var body: some View {
        ScrollViewReader { proxy in
            List(sentences) { sentence in
                Group {
                    if isReading {
                        line(sentence, isActive: sentence.id == activeID)
                    } else {
                        row(sentence, isActive: sentence.id == activeID)
                    }
                }
                .contentShape(Rectangle())
                .onTapGesture {
                    withHapticFeedback {
                        onSeek(sentence.start)
                        // Seeking to a line is asking to read along from it.
                        setFollowing(true)
                    }
                }
                .accessibilityAddTraits(sentence.id == activeID ? [.isButton, .isSelected] : .isButton)
                .listRowSeparator(.hidden)
                .listRowBackground(Color.clear)
                .listRowInsets(isReading
                    ? EdgeInsets(top: 9, leading: 10, bottom: 9, trailing: 10)
                    : EdgeInsets(top: 6, leading: 16, bottom: 6, trailing: 16))
                .id(sentence.id)
            }
            .listStyle(.plain)
            .scrollContentBackground(.hidden)
            .environment(\.defaultMinListRowHeight, 10)
            // Opening the transcript lands on the line being spoken, not on the first page.
            .onAppear {
                guard let activeID else { return }
                proxy.scrollTo(activeID, anchor: anchor)
            }
            .task {
                try? await Task.sleep(for: .seconds(1))
                isEntering = false
            }
            // A drag is the listener reading elsewhere: stop following until they ask to come
            // back. Only a finger counts; the scrolls made below report `.animating`.
            .onScrollPhaseChange { _, phase in
                if phase == .interacting, isFollowing { setFollowing(false) }
            }
            .onChange(of: activeID) { _, id in
                // While searching, following playback would drag the list away from the match.
                guard let id, isFollowing, searchText.isEmpty else { return }
                withAnimation(scroll) {
                    proxy.scrollTo(id, anchor: anchor)
                }
            }
            .onChange(of: isFollowing) { _, following in
                guard following, let activeID else { return }
                withAnimation(scroll) {
                    proxy.scrollTo(activeID, anchor: anchor)
                }
            }
            .onChange(of: searchFocus) { _, match in
                guard let match else { return }
                withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.3)) {
                    proxy.scrollTo(match.sentenceID, anchor: .center)
                }
            }
            .overlay(alignment: .bottom) {
                if !isFollowing { backButton }
            }
            .animation(reduceMotion ? nil : .easeInOut(duration: 0.2), value: isFollowing)
        }
    }

    @ViewBuilder
    private var backButton: some View {
        if isReading {
            BackToVoiceButton { setFollowing(true) }
        } else {
            Button {
                withHapticFeedback { setFollowing(true) }
            } label: {
                Label(
                    NSLocalizedString(
                        "Back to Current Line",
                        comment: "Transcript: scroll back to the line being spoken and follow playback again"
                    ),
                    systemImage: "arrow.up.and.down.text.horizontal"
                )
                .font(.subheadline.weight(.semibold))
            }
            .buttonStyle(.glass)
            .padding(.bottom, 16)
            .transition(.opacity)
        }
    }

    private func line(_ sentence: TranscriptSentence, isActive: Bool) -> some View {
        SpokenLine(sentence: sentence, isActive: isActive)
            .rises(order(of: sentence), by: 80, every: 0.045, after: 0.07, when: isEntering)
    }

    /// From the line before the one being spoken, the first in sight.
    private func order(of sentence: TranscriptSentence) -> Int {
        guard isEntering, let index = sentences.firstIndex(where: { $0.id == sentence.id }) else { return 0 }
        let first = sentences.firstIndex { $0.id == activeID } ?? 0
        return min(max(index - first + 1, 0), 10)
    }

    /// The sentence with every occurrence of the search highlighted, the focused one in orange and underlined.
    private func highlighted(_ sentence: TranscriptSentence) -> AttributedString {
        var attributed = AttributedString(sentence.text)
        let focused = searchFocus?.sentenceID == sentence.id ? searchFocus?.occurrence : nil
        for (index, range) in sentence.text.ranges(ofCaseInsensitive: searchText).enumerated() {
            // No highlight rather than a crash if the range does not map across.
            guard let range = Range(range, in: attributed) else { continue }
            attributed[range].backgroundColor = index == focused ? .orange : .yellow
            if index == focused { attributed[range].underlineStyle = Text.LineStyle.single }
            attributed[range].foregroundColor = .black
        }
        return attributed
    }

    private func row(_ sentence: TranscriptSentence, isActive: Bool) -> some View {
        RowOrColumn(alignment: .firstTextBaseline, columnSpacing: 2) {
            Text(sentence.start.clockFormatted)
                .font(.caption.monospacedDigit())
                .foregroundStyle(isActive ? AnyShapeStyle(.tint) : AnyShapeStyle(Color.quietText))
            Text(highlighted(sentence))
                .font(.body)
                .lineSpacing(4)
                .foregroundStyle(isActive ? AnyShapeStyle(.tint) : AnyShapeStyle(.primary))
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .overlay(alignment: .leading) {
            if isActive { Capsule().fill(.tint).frame(width: 3).offset(x: -10) }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(sentence.text)
        .accessibilityValue(sentence.start.spelledOut)
    }
}

/// Over the end of a text read along, once the listener scrolled away from what is being said.
struct BackToVoiceButton: View {
    let action: () -> Void

    var body: some View {
        Button {
            withHapticFeedback { action() }
        } label: {
            Text(NSLocalizedString("Back to the Voice", comment: "Reading along: scroll back to the words being spoken"))
                .scaledFont(14.5, weight: .bold)
                .foregroundStyle(Color.onAccent)
                .padding(.horizontal, 18)
                .frame(minHeight: 44)
                .background(.tint, in: Capsule())
                .shadow(color: .black.opacity(0.25), radius: 10, y: 6)
        }
        .buttonStyle(.plain)
        .padding(.bottom, 8)
        .transition(.scale(scale: 0.8).combined(with: .opacity))
    }
}
