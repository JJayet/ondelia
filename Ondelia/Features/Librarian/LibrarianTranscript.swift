import SwiftUI

/// What was said, from the opening question on.
struct LibrarianTranscript: View {
    /// The offered audiobook is beside it: here, only what was said and the older offers.
    let isBeside: Bool
    let shownTurn: UUID?
    let onPick: (UUID) -> Void
    @State private var height: CGFloat = 0
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    private let conversation = LibrarianConversation.shared

    private static let bottom = "bottom"

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    LibrarianOpening().frame(minHeight: conversation.turns.isEmpty || !isBeside ? height : 0, alignment: .top)
                    ForEach(conversation.turns) { turn in
                        LibrarianTurnView(
                            turn: turn, isLast: turn.id == conversation.turns.last?.id,
                            isBeside: isBeside, isShown: turn.id == shownTurn, onPick: onPick
                        )
                        // The last turn starts at the top of the screen, with the earlier ones above it.
                        .frame(minHeight: !isBeside && turn.id == conversation.turns.last?.id ? height : 0, alignment: .top)
                        .id(turn.id)
                    }
                    Color.clear.frame(height: 1).id(Self.bottom)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .scrollIndicators(.hidden)
            .scrollDismissesKeyboard(.interactively)
            .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { height = $0 }
            .onAppear { scroll(proxy) }
            .onChange(of: conversation.turns.last?.id) { animated { scroll(proxy) } }
            .onChange(of: conversation.isThinking) { animated { scroll(proxy) } }
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel(NSLocalizedString("Conversation with the Librarian", comment: "The Librarian: accessibility label of the messages"))
    }

    private func scroll(_ proxy: ScrollViewProxy) {
        guard let last = conversation.turns.last else { return }
        if isBeside { proxy.scrollTo(Self.bottom, anchor: .bottom) } else { proxy.scrollTo(last.id, anchor: .top) }
    }

    private func animated(_ change: () -> Void) { withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.35), change) }
}

/// The question everything starts from.
private struct LibrarianOpening: View {
    @Environment(\.isShortScreen) private var isShort

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            LibrarianOrb(size: isShort ? 50 : 62, breath: .calm)
            Text(NSLocalizedString("How are you feeling today?", comment: "The Librarian's opening question"))
                .scaledFont(isShort ? 28 : 34, weight: .bold)
                .accessibilityAddTraits(.isHeader)
                .padding(.top, 26)
            Text(DeviceLibrarian.unavailability?.message ?? NSLocalizedString(
                "Say it however it comes. I pick from your own books.",
                comment: "The Librarian's opening, when only this device answers"
            ))
            .scaledFont(16.5)
            .foregroundStyle(.secondary)
            .padding(.top, 12)
        }
        .padding(.top, isShort ? 26 : 54)
        .padding(.bottom, 40)
    }
}

/// One message and its answer.
private struct LibrarianTurnView: View {
    let turn: LibrarianConversation.Turn
    let isLast: Bool
    let isBeside: Bool
    /// Its audiobook is the one beside the conversation.
    let isShown: Bool
    let onPick: (UUID) -> Void
    @Environment(\.isShortScreen) private var isShort
    private let conversation = LibrarianConversation.shared
    private let tastes = LibrarianTastes.shared

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(turn.message)
                .scaledFont(16.5, weight: .semibold)
                .accentText()
                .multilineTextAlignment(.trailing)
                .frame(maxWidth: .infinity, alignment: .trailing)
                .padding(.leading, 52)
                .padding(.top, 14)
                .padding(.bottom, 16)
            switch turn.state {
            case .thinking: thinking
            case .answered(let reply): answer(reply)
            case .failed(let failure): failed(failure)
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
                .foregroundStyle(.secondary)
        }
        .accessibilityElement(children: .combine)
    }

    @ViewBuilder
    private func answer(_ reply: LibrarianConversation.Reply) -> some View {
        Text(reply.say)
            .scaledFont(isShort ? 21 : 23, weight: .bold)
            .textSelection(.enabled)
            .accessibilityIdentifier(AccessibilityIdentifiers.Librarian.answer)
        if let offer = reply.offer {
            if !isBeside {
                LibrarianOfferView(offer: offer, layout: .inline(cover: isShort ? 104 : 116)).padding(.top, 18)
            } else if !(isShown && isLast) {
                chip(offer).padding(.top, 14)
            }
        }
        if let taste = reply.taste, tastes.notes.contains(taste) { note(taste).padding(.top, 12) }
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
                    Text(offer.tag).scaledFont(12.5).foregroundStyle(.secondary)
                }
                .lineLimit(1)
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
            Text(NSLocalizedString("I couldn’t answer you.", comment: "The Librarian: no answer came")).scaledFont(21, weight: .bold)
            Text(failure.message).scaledFont(15).foregroundStyle(.secondary).padding(.top, 8)
            if isLast {
                Button(NSLocalizedString("Try Again", comment: "Retry button")) {
                    withHapticFeedback { conversation.retry() }
                }
                .buttonStyle(.capsule(height: 52))
                .fixedSize(horizontal: true, vertical: false)
                .padding(.top, 16)
                .accessibilityIdentifier(AccessibilityIdentifiers.Librarian.retryButton)
            }
        }
    }
}
