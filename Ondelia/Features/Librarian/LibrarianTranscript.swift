import LibraryModels
import SwiftUI

/// What was said, from the opening question on.
struct LibrarianTranscript: View {
    /// The offered audiobook is beside it: here, only what was said and the older offers.
    let isBeside: Bool
    let margin: CGFloat
    let shownTurn: UUID?
    let onPick: (UUID) -> Void
    @State private var height: CGFloat = 0
    /// Without the keyboard.
    @State private var fullHeight: CGFloat = 0
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    private let conversation = LibrarianConversation.shared

    private static let bottom = "bottom"

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    // Over the keyboard, every line of it counts.
                    LibrarianOpening(isTight: height < 360 && conversation.turns.isEmpty)
                        // At its own height: words are cut short to fit in the screen's otherwise.
                        .fixedSize(horizontal: false, vertical: true)
                    ForEach(conversation.turns) { turn in
                        let isLast = turn.id == conversation.turns.last?.id
                        ZStack(alignment: .topLeading) {
                            // The last turn starts at the top of the screen, with the earlier ones above it. As tall
                            // over the keyboard: when it goes, a shorter one is pushed down before it can grow.
                            if isLast, !isBeside {
                                Color.clear.containerRelativeFrame(.vertical) { length, _ in max(length, fullHeight) }
                            }
                            LibrarianTurnView(
                                turn: turn, isLast: isLast, isBeside: isBeside, isShown: turn.id == shownTurn, onPick: onPick
                            )
                            .fixedSize(horizontal: false, vertical: true)
                        }
                        .id(turn.id)
                    }
                    Color.clear.frame(height: 1).id(Self.bottom)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, margin)
            }
            .scrollIndicators(.hidden)
            .scrollDismissesKeyboard(.interactively)
            // The automatic one cuts the words in two under the bar, along a line.
            .scrollEdgeEffectStyle(.soft, for: .top)
            .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { new in
                height = new
                fullHeight = max(fullHeight, new)
            }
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
struct LibrarianOpening: View {
    let isTight: Bool
    @State private var isConnecting = false
    @Environment(\.isShortScreen) private var isShort

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            LibrarianOrb(size: isShort ? 50 : 62, breath: .calm)
                .coverPlace(CoverSpot(spot: .orb, cover: CoverSpot.orb), cornerRadius: 0) { AnyView(LibrarianOrb.flying($0)) }
                .background { if arrives { LibrarianRipple() } }
            RisingWords(Self.question, when: arrives)
                .scaledFont(isShort ? 28 : 34, weight: .bold)
                .accessibilityAddTraits(.isHeader)
                .padding(.top, 26)
            Text(introduction).scaledFont(16.5).foregroundStyle(.secondary).padding(.top, 12)
                .rises(by: 30, after: Self.wordsEnd + 0.08, when: arrives)
            if !LibrarianConversation.hasChatGPT {
                Button(NSLocalizedString("Connect ChatGPT", comment: "The Librarian: answer with the listener's ChatGPT")) {
                    withHapticFeedback { isConnecting = true }
                }
                .buttonStyle(.plain)
                .scaledFont(16, weight: .semibold)
                .accentText()
                .frame(minHeight: 44)
                .padding(.top, 6)
                .rises(by: 30, after: Self.wordsEnd + 0.14, when: arrives)
                .accessibilityIdentifier(AccessibilityIdentifiers.ChatGPT.connectButton)
            }
        }
        .padding(.top, isShort || isTight ? 26 : 54)
        .padding(.bottom, 40)
        .sheet(isPresented: $isConnecting) { ChatGPTConsentSheet(use: .librarian) }
    }

    private var arrives: Bool { PageFlights.shared.isArriving }

    /// Seconds after the page opens.
    static var wordsEnd: Double { 0.3 + Double(RisingWords.count(in: question)) * RisingWords.step }

    private static var question: String {
        guard let finished = LibrarianConversation.finishedBook else {
            return NSLocalizedString("How are you feeling today?", comment: "The Librarian's opening question")
        }
        return String(
            format: NSLocalizedString("You finished %@. What now?", comment: "The Librarian's opening question, after an audiobook"),
            finished.title ?? AudiobookModel.unknownTitle
        )
    }

    private var introduction: String {
        if LibrarianConversation.hasChatGPT {
            return NSLocalizedString(
                "Say it however it comes. I’ll take care of the book.", comment: "The Librarian's opening, when ChatGPT answers"
            )
        }
        guard let silence = LibrarianConversation.silence else {
            return NSLocalizedString(
                "I pick from your own books. With ChatGPT, I also know all the others.",
                comment: "The Librarian's opening, when only this device answers"
            )
        }
        return silence.message + " "
            + NSLocalizedString("With ChatGPT, I can answer all the same.", comment: "The Librarian's opening, after why this device cannot answer")
    }
}

/// Goes out from the orb as it lands.
private struct LibrarianRipple: View {
    @State private var isOut = false

    var body: some View {
        Circle()
            .stroke(Color.chosenAccent, lineWidth: 1.5)
            .scaleEffect(isOut ? 3.4 : 0.6)
            .opacity(isOut ? 0 : 0.7)
            // Nothing to see before it starts.
            .animation(.easeOut(duration: 1.1).delay(0.43), value: isOut)
            .onAppear { isOut = true }
            .accessibilityHidden(true)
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
    @State private var isConnecting = false
    /// Asked with the conversation on screen, as opposed to found there: what it shows comes in.
    @State private var isNew: Bool
    @Environment(\.isShortScreen) private var isShort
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
            .arrives(when: isNew)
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
                HStack(spacing: 10) {
                    // What would change something comes before asking again.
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
                .fixedSize(horizontal: true, vertical: false)
                .padding(.top, 16)
                .sheet(isPresented: $isConnecting) { ChatGPTConsentSheet(use: .librarian) }
            }
        }
    }
}
