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
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            LibrarianOrb(size: isShort ? 50 : 62, breath: .calm)
                .coverPlace(CoverSpot(spot: .orb, cover: CoverSpot.orb), cornerRadius: 0) { AnyView(LibrarianOrb.flying($0)) }
                .background { if arrives { LibrarianRipple() } }
            RisingWords(Self.question, when: arrives)
                .scaledFont(isShort ? 28 : 34, weight: .bold)
                .accessibilityAddTraits(.isHeader)
                .padding(.top, 26)
            if let apology {
                Text(apology).scaledFont(16.5).foregroundStyle(Color.quietText).padding(.top, 12)
                    .rises(by: 30, after: Self.wordsEnd + 0.08, when: arrives)
            }
            if !LibrarianConversation.hasChatGPT {
                Button(NSLocalizedString("Connect ChatGPT", comment: "The Librarian: answer with the listener's ChatGPT")) {
                    withHapticFeedback { isConnecting = true }
                }
                .buttonStyle(.text)
                .scaledFont(16, weight: .semibold)
                .accentText()
                .padding(.top, 6)
                .rises(by: 30, after: Self.wordsEnd + 0.14, when: arrives)
                .accessibilityIdentifier(AccessibilityIdentifiers.ChatGPT.connectButton)
            }
            // Under the field otherwise, where large words would leave no room for the conversation.
            if dynamicTypeSize.isAccessibilitySize { LibrarianWriter().padding(.top, 12) }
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

    /// Why nobody can answer on this device, if so.
    private var apology: String? {
        LibrarianConversation.silence.map {
            $0.message + " "
                + NSLocalizedString("With ChatGPT, I can answer all the same.", comment: "The Librarian's opening, after why this device cannot answer")
        }
    }
}

/// Who answers, and what that is worth. Nothing where nobody can.
struct LibrarianWriter: View {
    var body: some View {
        if LibrarianConversation.silence == nil {
            Text(Self.words)
                .scaledFont(12.5)
                .foregroundStyle(Color.quietText)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    static var words: String {
        LibrarianConversation.hasChatGPT
            ? NSLocalizedString("Answers by your ChatGPT, which can make mistakes.", comment: "The Librarian: by the field")
            : NSLocalizedString("Answers by AI on your device, which can make mistakes.", comment: "The Librarian: by the field")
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
