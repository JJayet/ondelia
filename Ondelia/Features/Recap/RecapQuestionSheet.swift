import LibraryModels
import SwiftUI

/// A question about the story, answered from the notes on the chapters heard and never from what comes next.
struct RecapQuestionSheet: View {
    let audiobook: AudiobookModel
    let questions: RecapQuestions
    let onChapter: (Int) -> Void

    @State private var draft = ""
    @FocusState private var isTyping: Bool
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    private let service = ChapterNotes.shared

    /// The last chapter there is something to say about.
    private var last: Int? {
        RecapPlan.written(ChapterNotes.heard(in: audiobook), in: service.notes(for: audiobook.id)).last?.number
    }

    var body: some View {
        VStack(spacing: 0) {
            SheetHeader(closeIdentifier: AccessibilityIdentifiers.Recap.questionCloseButton) {
                HStack(spacing: 14) {
                    LibrarianOrb(size: 32, breath: questions.isBusy ? .thinking : .calm)
                    VStack(alignment: .leading, spacing: 3) {
                        Text(NSLocalizedString("A question?", comment: "The story so far: title of the questions"))
                            .scaledFont(20, weight: .bold)
                            .accessibilityAddTraits(.isHeader)
                        if !isLarge { terms }
                    }
                }
            }
            talk
            field.padding(.horizontal, 16).padding(.bottom, 12)
        }
        .tintedSheet()
        .presentationDetents([.medium, .large])
        .onDisappear { PassagePlayer.shared.stop() }
    }

    private var unit: RecapUnit { ChapterNotes.unit(of: audiobook) }

    /// Larger text goes with the talk: over it, it would leave no room.
    private var isLarge: Bool { dynamicTypeSize.isAccessibilitySize }

    /// Who answers, what that is worth, and where they stop.
    private var terms: some View {
        let writer = ChatGPTAccount.shared.answers(for: .recap)
            ? NSLocalizedString("Answers by your ChatGPT, which can make mistakes.", comment: "The story so far: over the questions")
            : NSLocalizedString("Answers by AI on your device, which can make mistakes.", comment: "The story so far: over the questions")
        return Text([writer, last.map(unit.promise)].compactMap(\.self).joined(separator: "\n"))
            .scaledFont(13.5)
            .foregroundStyle(Color.quietText)
            .fixedSize(horizontal: false, vertical: true)
    }

    private var suggestions: [String] {
        let names = (service.people[audiobook.id] ?? []).compactMap { person in person.properName.map { _ in person.name } }
        return [
            names.last.map { String(format: NSLocalizedString("Who is %@, again?", comment: "The story so far: a question to tap"), $0) },
            names.first.map { String(format: NSLocalizedString("What does %@ want?", comment: "The story so far: a question to tap"), $0) },
            last.map(unit.whatHappened)
        ].compactMap(\.self)
    }

    private var talk: some View {
        ScrollViewReader { proxy in
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    if isLarge { terms.padding(.bottom, 12) }
                    if questions.turns.isEmpty {
                        ForEach(Array(suggestions.enumerated()), id: \.element) { index, suggestion in
                            Button {
                                withHapticFeedback { ask(suggestion) }
                            } label: {
                                Text(suggestion)
                                    .scaledFont(17, weight: .semibold)
                                    .multilineTextAlignment(.leading)
                                    .frame(maxWidth: .infinity, minHeight: 54, alignment: .leading)
                                    .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                            .overlay(alignment: .bottom) { if index < suggestions.count - 1 { RowHairline() } }
                        }
                    }
                    ForEach(questions.turns) { turn($0).id($0.id) }
                }
                .padding(.horizontal, 24)
                .padding(.vertical, 8)
            }
            .scrollIndicators(.hidden)
            .scrollDismissesKeyboard(.interactively)
            .onChange(of: questions.turns) { _, turns in
                guard let last = turns.last else { return }
                withAnimation(reduceMotion ? nil : .easeOut(duration: 0.25)) { proxy.scrollTo(last.id, anchor: .bottom) }
            }
        }
        // Tells an answer that is there, not each word of it.
        .accessibilityElement(children: .contain)
    }

    private func turn(_ turn: RecapQuestions.Turn) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(turn.question)
                .scaledFont(16, weight: .semibold)
                .accentText()
                .multilineTextAlignment(.trailing)
                .frame(maxWidth: .infinity, alignment: .trailing)
                .padding(.leading, 48)
                .padding(.vertical, 8)
            switch turn.state {
            case .waiting:
                Text(NSLocalizedString("Going back over your chapters…", comment: "The story so far: a model is reading the notes"))
                    .scaledFont(17, weight: .semibold)
                    .foregroundStyle(Color.quietText)
            case .answered(let answer):
                Text(answer.text).scaledFont(19, weight: .semibold).lineSpacing(3).textSelection(.enabled)
                if Distress.isVoiced(in: turn.question) { HelplineButton().padding(.top, 16) }
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: 22) { sources(of: answer) }
                    VStack(alignment: .leading, spacing: 0) { sources(of: answer) }
                }
            case .failed(let failure):
                Text(failure.message).scaledFont(17, weight: .semibold)
                Button(NSLocalizedString("Try Again", comment: "Retry button")) { withHapticFeedback { ask(turn.question) } }
                    .buttonStyle(.capsule(.quiet, height: 44))
                    .fixedSize()
                    .padding(.top, 12)
            }
        }
        .padding(.bottom, 20)
        .arrives(when: true)
    }

    /// Where it comes from: to hear, and to read.
    @ViewBuilder
    private func sources(of answer: RecapAnswer) -> some View {
        if let start = answer.start { PassageButton(audiobook: audiobook, start: start, chapter: answer.chapter.map(unit.name)) }
        if let chapter = answer.chapter, answer.isNoted {
            Button {
                withHapticFeedback {
                    dismiss()
                    onChapter(chapter)
                }
            } label: {
                Text(unit.see(chapter))
                    .scaledFont(14.5, weight: .semibold)
                    .accentText()
                    .multilineTextAlignment(.leading)
                    .frame(minHeight: 44)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
        }
    }

    private var hasDraft: Bool { !draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }

    private var field: some View {
        HStack(spacing: 6) {
            TextField(NSLocalizedString("Who is that, again?", comment: "The story so far: the empty field for a question"), text: $draft)
                .scaledFont(16)
                .focused($isTyping)
                .submitLabel(.send)
                .onSubmit { ask(draft) }
                .frame(minHeight: 44)
                .accessibilityLabel(NSLocalizedString("Your question", comment: "Accessibility: field for a question about the story"))
                .accessibilityIdentifier(AccessibilityIdentifiers.Recap.questionField)
            Button {
                withHapticFeedback { ask(draft) }
            } label: {
                Image(systemName: "arrow.up")
                    .font(.system(size: 17, weight: .bold))
                    .foregroundStyle(hasDraft ? AnyShapeStyle(Color.onAccent) : AnyShapeStyle(Color.quietText))
                    .frame(width: 44, height: 44)
                    .background(hasDraft ? AnyShapeStyle(.tint) : AnyShapeStyle(.clear), in: Circle())
                    .contentShape(Circle())
            }
            .buttonStyle(.plain)
            .disabled(!hasDraft || questions.isBusy)
            .accessibilityLabel(NSLocalizedString("Send", comment: "The Librarian: send the message"))
        }
        .padding(4)
        .padding(.leading, 14)
        .background(.primary.opacity(0.08), in: Capsule())
        .overlay { Capsule().strokeBorder(Color.hairline, lineWidth: 0.5) }
    }

    private func ask(_ question: String) {
        guard !questions.isBusy else { return }
        draft = ""
        isTyping = false
        questions.ask(question)
    }
}
