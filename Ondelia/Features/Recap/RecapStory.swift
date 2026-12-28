import LibraryModels
import SwiftUI

/// The story, short or from its start: the words light up as the voice says them, and a tap on a sentence has it
/// said from there.
struct RecapStory: View {
    let audiobook: AudiobookModel
    let length: RecapLength
    let margin: CGFloat
    let failure: RecapFailure?
    let onLength: (RecapLength) -> Void
    let onQuestion: () -> Void
    let onPlotline: (Int) -> Void

    @State private var isFollowing = true
    /// Stays while the next one is being written.
    @State private var shown: Recap?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    private let player = RecapPlayer.shared
    private let notes = ChapterNotes.shared

    private var isActive: Bool { player.isActive(for: audiobook) && player.length == length }
    private var recap: Recap? { isActive ? player.recap ?? notes.told(length, of: audiobook) : notes.told(length, of: audiobook) }
    private var isWriting: Bool { notes.draft(length, of: audiobook) != nil || recap == nil && failure == nil }

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    lengths.padding(.top, 12).padding(.bottom, 10).id(Self.top)
                    // The start of it is in chapters without notes.
                    if length == .full { NotesToPrepare(audiobook: audiobook).padding(.bottom, 14) }
                    if let recap = recap ?? shown { sentences(recap) }
                    if isWriting { waiting }
                    if let failure = shownFailure { notice(message(for: failure)) }
                    if (recap ?? shown) != nil { foot.padding(.top, 26) }
                }
                .padding(.horizontal, margin)
                .padding(.bottom, 60)
            }
            .scrollIndicators(.hidden)
            .onScrollPhaseChange { _, phase in if phase == .interacting, isSpeaking { isFollowing = false } }
            .onChange(of: isActive ? player.index : nil) { if isFollowing { scroll(proxy) } }
            .onChange(of: isFollowing) { _, follows in if follows { scroll(proxy) } }
            .onChange(of: isSpeaking) { _, speaks in if !speaks { isFollowing = true } }
            .overlay(alignment: .bottom) {
                if !isFollowing { BackToVoiceButton { isFollowing = true } }
            }
            .animation(reduceMotion ? nil : .easeInOut(duration: 0.2), value: isFollowing)
        }
        .onChange(of: length) { shown = nil }
        .onChange(of: recap, initial: true) { _, recap in if let recap { shown = recap } }
    }

    private var isSpeaking: Bool { isActive && player.state == .speaking }

    private var shownFailure: RecapFailure? {
        if isActive, case .failed(let failure) = player.state { return failure }
        return recap == nil ? failure : nil
    }

    private func message(for failure: RecapFailure) -> String {
        failure == .unwritable && notes.isTooSoon(for: length, in: audiobook)
            ? NSLocalizedString("There is nothing to tell yet.", comment: "The story so far: the audiobook has only begun")
            : failure.message
    }

    private func scroll(_ proxy: ScrollViewProxy) {
        guard isActive else { return }
        withAnimation(reduceMotion ? nil : Motion.rise) {
            // The title over the first one comes with it.
            if player.index == 0 { proxy.scrollTo(Self.top, anchor: .top) } else {
                proxy.scrollTo(player.index, anchor: UnitPoint(x: 0.5, y: 0.24))
            }
        }
    }

    private static let top = "top"

    // MARK: - Short or not

    private var lengths: some View {
        ScrollView(.horizontal) {
            HStack(spacing: 8) {
                if length == .lately || notes.canTellLately(of: audiobook) {
                    choice(.lately, NSLocalizedString("Last 5 Minutes", comment: "The story so far: what was just heard"))
                }
                choice(.brief, NSLocalizedString("In Brief", comment: "The story so far: the short one"))
                choice(.full, NSLocalizedString("In Detail", comment: "The story so far: the long one"))
            }
        }
        .scrollIndicators(.hidden)
        .scrollBounceBehavior(.basedOnSize, axes: .horizontal)
        .scrollClipDisabled()
        .accessibilityElement(children: .contain)
        .accessibilityLabel(NSLocalizedString("Length of the summary", comment: "The story so far: short or long"))
    }

    private func choice(_ choice: RecapLength, _ name: String) -> some View {
        let isChosen = choice == length
        return Button {
            withHapticFeedback {
                isFollowing = true
                onLength(choice)
            }
        } label: {
            HStack(spacing: 5) {
                Text(name)
                if notes.draft(choice, of: audiobook) == nil, let recap = notes.told(choice, of: audiobook) {
                    Text(RecapButton.time(recap.duration, by: 5)).fontWeight(.regular).monospacedDigit()
                }
            }
            .scaledFont(14.5, weight: .semibold)
            .foregroundStyle(isChosen ? AnyShapeStyle(.tint) : AnyShapeStyle(.primary))
            .padding(.horizontal, 16)
            .frame(minHeight: 44)
            .overlay {
                Capsule().strokeBorder(isChosen ? AnyShapeStyle(.tint) : AnyShapeStyle(.primary.opacity(0.24)), lineWidth: 1.5)
            }
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isChosen ? .isSelected : [])
        .accessibilityIdentifier("recap_\(choice)")
    }

    // MARK: - The sentences

    private func sentences(_ recap: Recap) -> some View {
        ForEach(Array(recap.sentences.enumerated()), id: \.offset) { index, sentence in
            VStack(alignment: .leading, spacing: 9) {
                if let heading = recap.headings[index] {
                    Text(heading)
                        .scaledFont(14.5, weight: .semibold)
                        .accentText()
                        .padding(.top, index == 0 ? 6 : 14)
                        .accessibilityAddTraits(.isHeader)
                }
                Button {
                    withHapticFeedback { say(index) }
                } label: {
                    RecapSentence(
                        text: sentence, isCurrent: isActive && index == player.index, isDimmed: isSpeaking && index != player.index,
                        isPast: index < player.index
                    )
                }
                .buttonStyle(.plain)
                .accessibilityLabel(sentence)
                .accessibilityAddTraits(isActive && index == player.index ? .isSelected : [])
                .accessibilityHint(NSLocalizedString("Reads it from here", comment: "The recap: a sentence to tap"))
            }
            .padding(.vertical, 8)
            .id(index)
            .arrives(when: isWriting)
        }
    }

    private func say(_ index: Int) {
        isFollowing = true
        if isActive, player.recap != nil {
            player.go(to: index)
        } else {
            player.start(audiobook, length, at: index, inPage: true)
        }
    }

    private var waiting: some View {
        HStack(spacing: 12) {
            LibrarianOrb(size: 18, breath: .thinking)
            if recap == nil {
                notice(NSLocalizedString("Finding the thread again…", comment: "The recap of an audiobook is being written"))
            }
        }
        .padding(.vertical, 12)
    }

    private func notice(_ text: String) -> some View {
        Text(text)
            .scaledFont(17)
            .foregroundStyle(.secondary)
            .fixedSize(horizontal: false, vertical: true)
    }

    private var foot: some View {
        VStack(alignment: .leading, spacing: 22) {
            if length != .lately { OpenPlotlines(audiobook: audiobook, onOpen: onPlotline) }
            RecapQuestionButton(action: onQuestion)
            Text(origin).scaledFont(14).foregroundStyle(.secondary)
        }
    }

    private var origin: String {
        let isChatGPT = (recap ?? shown)?.writer == ChapterNoteModel.Writer.chatGPT.rawValue
        if length == .lately {
            return isChatGPT
                ? NSLocalizedString(
                    "Written with your ChatGPT, from the five minutes you just heard. Nothing about what comes next.",
                    comment: "Under the summary of the last five minutes"
                )
                : NSLocalizedString(
                    "Written on your device, from the five minutes you just heard. Nothing about what comes next.",
                    comment: "Under the summary of the last five minutes"
                )
        }
        return isChatGPT
            ? NSLocalizedString(
                "Written with your ChatGPT, from the chapters you heard. Nothing about what comes next.",
                comment: "Under the recap of an audiobook"
            )
            : NSLocalizedString(
                "Written on your device, from the chapters you heard. Nothing about what comes next.",
                comment: "Under the recap of an audiobook"
            )
    }
}

/// One sentence. The one being said is the only one that follows the voice. The same view for all of them: another one
/// in its place would fade in.
private struct RecapSentence: View {
    let text: String
    let isCurrent: Bool
    let isDimmed: Bool
    let isPast: Bool
    private let player = RecapPlayer.shared

    var body: some View {
        let words = Self.words(in: text)
        LitText(words: words.map(\.text), lit: lit(of: words), isCurrent: !isDimmed)
        .scaledFont(22, weight: .bold)
        .tracking(-0.45)
        .lineSpacing(3)
        .multilineTextAlignment(.leading)
        .frame(maxWidth: .infinity, alignment: .leading)
        .contentShape(Rectangle())
    }

    private func lit(of words: [(text: String, start: Int)]) -> Int {
        // To come, it starts dark. Said, it goes out whole.
        guard isCurrent else { return isDimmed && !isPast ? 0 : words.count }
        return player.state == .speaking ? words.count { $0.start <= player.spoken } : words.count
    }

    /// Each with the space before it, and how many characters come before it: the voice counts in UTF-16.
    private static func words(in sentence: String) -> [(text: String, start: Int)] {
        var start = 0
        return sentence.split(separator: " ", omittingEmptySubsequences: false).enumerated().map { index, word in
            let text = index == 0 ? String(word) : " \(word)"
            defer { start += text.utf16.count }
            // The voice says where the word begins, not the space.
            return (text, index == 0 ? start : start + 1)
        }
    }
}

/// "A question about the story?", under it and over its people.
struct RecapQuestionButton: View {
    let action: () -> Void

    var body: some View {
        Button {
            withHapticFeedback { action() }
        } label: {
            HStack(spacing: 14) {
                LibrarianOrb(size: 24)
                Text(NSLocalizedString("A question about the story?", comment: "The story so far: opens the questions"))
                    .scaledFont(16, weight: .semibold)
                    .frame(maxWidth: .infinity, alignment: .leading)
                Image(systemName: "chevron.right")
                    .font(.system(size: 13, weight: .bold))
                    .foregroundStyle(.secondary)
                    .accessibilityHidden(true)
            }
            .padding(.horizontal, 18)
            .frame(minHeight: 58)
            .card(cornerRadius: 29)
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier(AccessibilityIdentifiers.Recap.questionButton)
    }
}
