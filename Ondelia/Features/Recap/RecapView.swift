import LibraryModels
import SwiftUI

/// "Previously…" on a screen of its own: what is being said, a sentence to go back to with a tap, and the
/// audiobook next.
struct RecapView: View {
    let audiobook: AudiobookModel
    private let player = RecapPlayer.shared

    var body: some View {
        FoldSplit(showsMiniPlayer: false) {
            sleeve(coverSize: 300)
        } secondary: {
            recap(showsHeader: false).padding(.horizontal, 24)
        } fallback: {
            WideColumns(leading: 360, spacing: 60) { width in
                sleeve(coverSize: min(320, width))
            } secondary: {
                recap(showsHeader: false).padding(.trailing, 44)
            } narrow: {
                recap(showsHeader: true).padding(.horizontal, 24)
            }
        }
        .background(BookBackdrop(audiobook: audiobook))
        .overlay(alignment: .topTrailing) {
            Button {
                withHapticFeedback { player.end() }
            } label: {
                Image(systemName: "xmark")
                    .font(.system(size: 14, weight: .bold))
                    .frame(width: 44, height: 44)
                    .contentShape(Circle())
                    .glassEffect(.regular.interactive(), in: Circle())
            }
            .buttonStyle(.plain)
            .padding(.trailing, 16)
            .padding(.top, 8)
            .keyboardShortcut(.cancelAction)
            .accessibilityLabel(NSLocalizedString("Close", comment: "Close button"))
            .accessibilityIdentifier(AccessibilityIdentifiers.Recap.closeButton)
        }
        .accessibilityAction(.escape) { player.end() }
    }

    private func recap(showsHeader: Bool) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            if showsHeader {
                HStack(spacing: 14) {
                    CoverArtView(audiobook: audiobook, size: 56, cornerRadius: 10)
                    VStack(alignment: .leading, spacing: 3) {
                        title.scaledFont(20, weight: .bold)
                        Text(audiobook.title ?? AudiobookModel.unknownTitle)
                            .scaledFont(13.5)
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    }
                }
                .padding(.trailing, 52)
            } else {
                title.scaledFont(26, weight: .bold).padding(.trailing, 52)
            }
            RecapSentences(size: 21).padding(.top, 14)
            RecapTransport(audiobook: audiobook).padding(.top, 12)
        }
        .padding(.top, 12)
        .padding(.bottom, 16)
        .frame(maxWidth: 620)
        .frame(maxWidth: .infinity)
    }

    private var title: some View {
        Text(RecapButton.title).accessibilityAddTraits(.isHeader)
    }

    private func sleeve(coverSize: CGFloat) -> some View {
        VStack(spacing: 0) {
            CoverArtView(audiobook: audiobook, size: coverSize, cornerRadius: 20)
            Text(audiobook.title ?? AudiobookModel.unknownTitle)
                .scaledFont(22, weight: .bold)
                .multilineTextAlignment(.center)
                .padding(.top, 22)
            if let author = audiobook.author {
                Text(author).scaledFont(15).foregroundStyle(.secondary).padding(.top, 5)
            }
        }
        .padding(.horizontal, 20)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

/// The recap in the audiobook's own page, on a large screen: what is beside the audiobook gives way to it.
struct RecapInPage: View {
    var size: CGFloat = 21

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                Text(RecapButton.title)
                    .scaledFont(22, weight: .bold)
                    .accessibilityAddTraits(.isHeader)
                Spacer()
                Button(NSLocalizedString("Skip", comment: "Onboarding: skip button")) {
                    withHapticFeedback { RecapPlayer.shared.goOnWithBook() }
                }
                .buttonStyle(.plain)
                .scaledFont(15, weight: .semibold)
                .accentText()
                .frame(minHeight: 44)
                .accessibilityIdentifier(AccessibilityIdentifiers.Recap.skipButton)
            }
            .padding(.top, 8)
            RecapSentences(size: size, scrolls: false)
            Text(RecapPlayer.shared.recap?.writer == ChapterNoteModel.Writer.chatGPT.rawValue
                ? NSLocalizedString(
                    "Written with your ChatGPT, with nothing about what comes next.",
                    comment: "Under the recap of an audiobook"
                )
                : NSLocalizedString(
                    "Written on your device, with nothing about what comes next.",
                    comment: "Under the recap of an audiobook"
                ))
            .scaledFont(13.5)
            .foregroundStyle(.secondary)
            .padding(.top, 12)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// The sentences, the one being said brighter than the others.
struct RecapSentences: View {
    var size: CGFloat = 21
    /// Off inside a page that scrolls already.
    var scrolls = true
    private let player = RecapPlayer.shared
    /// Stays while the screen closes, when the player has nothing left to say.
    @State private var shown: Recap?

    var body: some View {
        Group {
            if case .failed(let failure) = player.state, player.isActive {
                notice(failure.message)
            } else if let shown {
                if scrolls {
                    ScrollViewReader { proxy in
                        ScrollView { sentences(shown) }
                            .scrollIndicators(.hidden)
                            .onChange(of: player.index) { _, index in
                                withAnimation { proxy.scrollTo(index, anchor: .center) }
                            }
                    }
                } else {
                    sentences(shown)
                }
            } else {
                HStack(spacing: 12) {
                    ProgressView()
                    notice(NSLocalizedString(
                        "Finding the thread again…", comment: "The recap of an audiobook is being written"
                    ))
                }
                .padding(.top, 12)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: scrolls ? .infinity : nil, alignment: .topLeading)
        .onChange(of: player.recap, initial: true) { _, recap in
            if let recap { shown = recap }
        }
    }

    private func notice(_ text: String) -> some View {
        Text(text)
            .scaledFont(17)
            .foregroundStyle(.secondary)
            .fixedSize(horizontal: false, vertical: true)
    }

    private func sentences(_ recap: Recap) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            ForEach(Array(recap.sentences.enumerated()), id: \.offset) { index, sentence in
                Button {
                    withHapticFeedback { player.go(to: index) }
                } label: {
                    Text(sentence)
                        .scaledFont(size, weight: .semibold)
                        .lineSpacing(3)
                        .multilineTextAlignment(.leading)
                        .foregroundStyle(.primary.opacity(index == player.index ? 1 : 0.62))
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.vertical, 6)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .id(index)
                .accessibilityAddTraits(index == player.index ? .isSelected : [])
                .accessibilityHint(NSLocalizedString("Reads it from here", comment: "The recap: a sentence to tap"))
            }
        }
        .animation(.easeInOut(duration: 0.3), value: player.index)
        .padding(.vertical, 10)
    }
}

/// How far it is, and its buttons.
private struct RecapTransport: View {
    let audiobook: AudiobookModel
    private let player = RecapPlayer.shared

    private var isSpeaking: Bool { player.state == .speaking }

    var body: some View {
        VStack(spacing: 0) {
            if player.recap != nil {
                ProgressLine(value: max(0.02, player.fraction), height: 5)
                    .animation(.linear(duration: 0.4), value: player.fraction)
                HStack {
                    if let number {
                        Text(String(
                            format: NSLocalizedString("Next, chapter %d", comment: "The recap: what plays after it"), number
                        ))
                    }
                    Spacer()
                    Text(RecapButton.secondsLeft(player.timeLeft)).monospacedDigit()
                }
                .scaledFont(13.5, weight: .medium)
                .foregroundStyle(.secondary)
                .padding(.top, 9)
            }
            HStack {
                button("backward.fill", NSLocalizedString("Previous Sentence", comment: "The recap: go back one sentence")) {
                    player.back()
                }
                .disabled(player.recap == nil)
                Spacer()
                Button {
                    withHapticFeedback(.medium) { player.toggle() }
                } label: {
                    Image(systemName: isSpeaking ? "pause.fill" : "play.fill")
                        .font(.system(size: 34, weight: .bold))
                        .foregroundStyle(Color.onAccent)
                        .frame(width: 88, height: 88)
                        .background(.tint, in: Circle())
                        .contentShape(Circle())
                }
                .buttonStyle(.plain)
                .disabled(player.recap == nil)
                .opacity(player.recap == nil ? 0.5 : 1)
                .accessibilityLabel(isSpeaking
                    ? NSLocalizedString("Pause", comment: "Pause playback")
                    : NSLocalizedString("Play", comment: "Play playback"))
                .accessibilityIdentifier(AccessibilityIdentifiers.Recap.playPauseButton)
                Spacer()
                button("forward.fill", NSLocalizedString("Skip the Recap", comment: "The recap: go on with the audiobook")) {
                    player.goOnWithBook()
                }
                .accessibilityIdentifier(AccessibilityIdentifiers.Recap.skipButton)
            }
            .frame(maxWidth: 320)
            .padding(.top, 18)
        }
    }

    private var number: Int? {
        audiobook.sortedChapters.currentIndex(at: audiobook.latestPosition).map { $0 + 1 }
    }

    private func button(_ symbol: String, _ label: String, action: @escaping () -> Void) -> some View {
        Button {
            withHapticFeedback { action() }
        } label: {
            Image(systemName: symbol)
                .font(.system(size: 26, weight: .semibold))
                .frame(width: 64, height: 64)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
    }
}

// MARK: - Where it comes up

extension View {
    /// Covers this screen with the recap while one is being played. On the tabs, and on the player, which
    /// is over them.
    func presentsRecap(over router: PlayerRouter?, isPlayer: Bool = false) -> some View {
        modifier(RecapPresenter(router: router, isPlayer: isPlayer))
    }
}

private struct RecapPresenter: ViewModifier {
    let router: PlayerRouter?
    let isPlayer: Bool
    private let player = RecapPlayer.shared

    private var shown: Binding<AudiobookModel?> {
        Binding {
            player.isInPage || (!isPlayer && router?.presented != nil) ? nil : player.audiobook
        } set: { book in
            if book == nil, player.audiobook != nil, !player.isInPage { player.end() }
        }
    }

    func body(content: Content) -> some View {
        content.fullScreenCover(item: shown) {
            // The audiobook goes on: in its player, unless the listener closed the recap.
            if !isPlayer, player.wentOn, let audiobook = GlobalAudioManager.shared.currentAudiobook {
                router?.present(audiobook)
            }
        } content: {
            RecapView(audiobook: $0)
        }
    }
}
