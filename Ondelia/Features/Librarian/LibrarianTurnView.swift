import LibraryModels
import SwiftUI

/// One message and its answer.
struct LibrarianTurnView: View {
    let turn: LibrarianConversation.Turn
    let isLast: Bool
    let isBeside: Bool
    /// Its audiobook is the one beside the conversation.
    let isShown: Bool
    let onPick: (UUID) -> Void
    @State private var isConnecting = false
    /// Asked with the conversation on screen, as opposed to found there: what it shows comes in.
    @State private var isNew: Bool
    @Environment(\.isShortScreen) private var isShort
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.openURL) private var openURL
    private let conversation = LibrarianConversation.shared
    private let tastes = LibrarianTastes.shared

    init(turn: LibrarianConversation.Turn, isLast: Bool, isBeside: Bool, isShown: Bool, onPick: @escaping (UUID) -> Void) {
        (self.turn, self.isLast, self.isBeside, self.isShown, self.onPick) = (turn, isLast, isBeside, isShown, onPick)
        let isThinking = if case .thinking = turn.state { true } else { false }
        _isNew = State(initialValue: isThinking)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(turn.message)
                .scaledFont(16.5, weight: .semibold)
                .accentText()
                .multilineTextAlignment(.trailing)
                .frame(maxWidth: .infinity, alignment: .trailing)
                .padding(.leading, 52)
                // Clear of the bar, which blurs what is right under it.
                .padding(.top, 24)
                .padding(.bottom, 16)
                .accessibilityLabel(String(
                    format: NSLocalizedString("You: %@", comment: "The Librarian: what the listener said, read aloud"), turn.message
                ))
                .arrives(when: isNew)
            switch turn.state {
            case .thinking: thinking.arrives(1, when: isNew)
            case .answered(let reply): answer(reply)
            case .failed(let failure): failed(failure).arrives(when: isNew)
            }
        }
        .padding(.bottom, isLast ? 20 : 30)
    }

    private var thinking: some View {
        HStack(spacing: 15) {
            LibrarianOrb(size: 32, breath: .thinking)
            Text(conversation.isSlow
                ? NSLocalizedString("I’m going through the shelves…", comment: "The Librarian, when the answer takes its time")
                : NSLocalizedString("I’m thinking…", comment: "The Librarian, before the answer"))
                .scaledFont(18, weight: .semibold)
                .foregroundStyle(Color.quietText)
        }
        .accessibilityElement(children: .combine)
    }

    @ViewBuilder
    private func answer(_ reply: LibrarianConversation.Reply) -> some View {
        Text(reply.say)
            .scaledFont(isShort ? 21 : 23, weight: .bold)
            .textSelection(.enabled)
            .accessibilityIdentifier(AccessibilityIdentifiers.Librarian.answer)
            .arrives(when: isNew)
        if Distress.isVoiced(in: turn.message), let helpline = Distress.helpline() {
            Button {
                withHapticFeedback { openURL(helpline) }
            } label: {
                Label(NSLocalizedString("Call 3114", comment: "The Librarian, in France: call the suicide prevention line"), systemImage: "phone.fill")
            }
            .buttonStyle(.capsule(height: 52))
            .padding(.top, 18)
            .arrives(1, when: isNew)
        }
        if let offer = reply.offer {
            if !isBeside {
                LibrarianOfferView(offer: offer, layout: .inline(cover: isShort ? 104 : 116)).padding(.top, 18).arrives(1, when: isNew)
            } else if !(isShown && isLast) {
                chip(offer).padding(.top, 14)
            }
        }
        if let taste = reply.taste, tastes.notes.contains(taste) { note(taste).padding(.top, 12).arrives(2, when: isNew) }
    }

    /// An older offer: a tap brings it beside the conversation again.
    private func chip(_ offer: LibrarianConversation.Offer) -> some View {
        Button {
            withHapticFeedback { onPick(turn.id) }
        } label: {
            HStack(spacing: 11) {
                LibrarianOfferCover(offer: offer, size: 42, cornerRadius: 9)
                VStack(alignment: .leading, spacing: 1) {
                    Text(offer.title).scaledFont(14.5, weight: .semibold)
                    Text(offer.tag).scaledFont(12.5).foregroundStyle(Color.quietText)
                }
                .multilineTextAlignment(.leading)
                .lineLimit(dynamicTypeSize.isAccessibilitySize ? nil : 1)
            }
            .padding(7)
            .padding(.trailing, 9)
            .background(isShown ? Color.primary.opacity(0.13) : .calmFill, in: .rect(cornerRadius: 16, style: .continuous))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(isShown ? .isSelected : [])
    }

    private func note(_ taste: String) -> some View {
        HStack(spacing: 10) {
            Text(String(format: NSLocalizedString("I’ll remember: %@", comment: "The Librarian notes a lasting taste of the listener"), taste))
                .scaledFont(14)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.vertical, 11)
            ForgetButton(note: taste)
        }
        .padding(.horizontal, 15)
        .background(.primary.opacity(0.08), in: .rect(cornerRadius: 16, style: .continuous))
    }

    private func failed(_ failure: LibrarianFailure) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(LibrarianConversation.noAnswer).scaledFont(21, weight: .bold)
            Text(failure.message).scaledFont(15).foregroundStyle(Color.quietText).padding(.top, 8)
            if isLast {
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: 10) { remedies(for: failure) }.fixedSize(horizontal: true, vertical: false)
                    VStack(spacing: 10) { remedies(for: failure) }
                }
                .padding(.top, 16)
                .sheet(isPresented: $isConnecting) { ChatGPTConsentSheet(use: .librarian) }
            }
        }
    }

    /// What would change something comes before asking again.
    @ViewBuilder
    private func remedies(for failure: LibrarianFailure) -> some View {
        if failure == .limitReached, let usage = ChatGPTAccount.usageURL {
            Button(ChatGPTAccountRow.usageTitle) { withHapticFeedback { openURL(usage) } }
                .buttonStyle(.capsule(height: 52))
        } else if failure == .signedOut, !LibrarianConversation.hasChatGPT {
            Button(NSLocalizedString("Connect ChatGPT", comment: "The Librarian: answer with the listener's ChatGPT")) {
                withHapticFeedback { isConnecting = true }
            }
            .buttonStyle(.capsule(height: 52))
        }
        Button(NSLocalizedString("Try Again", comment: "Retry button")) {
            withHapticFeedback { conversation.retry() }
        }
        .buttonStyle(.capsule([.limitReached, .signedOut].contains(failure) ? .quiet : .prominent, height: 52))
        .accessibilityIdentifier(AccessibilityIdentifiers.Librarian.retryButton)
    }
}
