import SwiftUI

/// Where the listener writes: a few answers to tap, a field, and one button that dictates, sends or stops.
struct LibrarianComposer: View {
    @State private var dictation = Dictation()
    @FocusState private var isFocused: Bool
    @Environment(\.openURL) private var openURL
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    private let conversation = LibrarianConversation.shared

    private var hasDraft: Bool { !conversation.draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
    /// Nobody here can answer.
    private var isSilent: Bool { LibrarianConversation.silence != nil }

    private var suggestions: [String] {
        if hasDraft || conversation.isThinking || isSilent { return [] }
        return conversation.turns.isEmpty ? Self.openers : conversation.replies
    }

    private var arrives: Bool { PageFlights.shared.isArriving }

    private static var openers: [String] {
        if LibrarianConversation.finishedBook != nil {
            return [
                NSLocalizedString("The same mood", comment: "The Librarian: an answer to tap, to You finished X. What now?"),
                NSLocalizedString("Something else entirely", comment: "The Librarian: an answer to tap, to You finished X. What now?"),
                NSLocalizedString("Something short", comment: "The Librarian: an answer to tap, to You finished X. What now?")
            ]
        }
        return [
            NSLocalizedString("Tired", comment: "The Librarian: an answer to tap, to How are you feeling today?"),
            NSLocalizedString("In the mood to laugh", comment: "The Librarian: an answer to tap, to How are you feeling today?"),
            NSLocalizedString("Three hours on the road", comment: "The Librarian: an answer to tap, to How are you feeling today?"),
            NSLocalizedString("Surprise me", comment: "The Librarian: an answer to tap, to How are you feeling today?")
        ] + (LibrarianConversation.hasChatGPT
            // On this device, it offers no other.
            ? [NSLocalizedString("One I already have", comment: "The Librarian: an answer to tap, to How are you feeling today?")] : [])
    }

    var body: some View {
        VStack(spacing: 10) {
            if !suggestions.isEmpty { chips }
            field.rises(by: 120, after: 0.38, when: arrives)
            // With the opening question otherwise: large words here would leave no room for the conversation.
            if !dynamicTypeSize.isAccessibilitySize { LibrarianWriter().multilineTextAlignment(.center) }
            if LibrarianConversation.hasChatGPT { plan }
        }
        .padding(.top, 8)
        .padding(.bottom, LibrarianConversation.hasChatGPT ? 0 : 12)
        .onChange(of: dictation.text) { old, new in
            if !new.isEmpty { conversation.draft = Dictation.draft(conversation.draft, with: new, after: old) }
        }
        .onDisappear { dictation.stop(discarding: true) }
        .alert(
            NSLocalizedString("I can’t hear you", comment: "The Librarian: dictation did not start"),
            isPresented: Binding(get: { dictation.problem != nil }, set: { if !$0 { dictation.problem = nil } }),
            presenting: dictation.problem
        ) { problem in
            if problem == .microphoneOff, let settings = URL(string: UIApplication.openSettingsURLString) {
                Button(NSLocalizedString("Open Settings", comment: "The Librarian: allow the microphone")) { openURL(settings) }
            }
            Button(NSLocalizedString("OK", comment: "OK button"), role: .cancel) {}
        } message: { problem in
            Text(problem == .microphoneOff
                ? NSLocalizedString("Allow the microphone for Ondelia in the Settings app.", comment: "The Librarian: dictation did not start")
                : NSLocalizedString("Dictation isn’t available right now. You can still write.", comment: "The Librarian: dictation did not start"))
        }
    }

    /// Whose plan the answers use, and where to see what is left of it: OpenAI asks for both, by the field.
    private var plan: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 6) {
                planTitle.lineLimit(1)
                Text(verbatim: "·").foregroundStyle(Color.quietText).accessibilityHidden(true)
                usageLink.lineLimit(1)
            }
            VStack(spacing: 0) {
                planTitle
                usageLink
            }
            .multilineTextAlignment(.center)
        }
        .scaledFont(12.5)
        .frame(maxWidth: .infinity)
        // Tall enough to tap, and close to the line over it all the same.
        .padding(.top, dynamicTypeSize.isAccessibilitySize ? 0 : -18)
    }

    private var planTitle: some View {
        Text(NSLocalizedString("Using your ChatGPT plan", comment: "The Librarian: under the field, when ChatGPT answers"))
            .foregroundStyle(Color.quietText)
    }

    @ViewBuilder
    private var usageLink: some View {
        if let usage = ChatGPTAccount.usageURL {
            Link(destination: usage) {
                Text(ChatGPTAccountRow.usageTitle)
                    .fontWeight(.semibold)
                    .accentText()
                    .frame(minHeight: 44)
                    .contentShape(Rectangle())
            }
            .accessibilityIdentifier(AccessibilityIdentifiers.ChatGPT.usageLink)
        }
    }

    private var chips: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(Array(suggestions.enumerated()), id: \.element) { index, reply in
                    Button {
                        send(reply)
                    } label: {
                        Text(reply)
                            .scaledFont(14.5, weight: .semibold)
                            .padding(.horizontal, 16)
                            .frame(minHeight: 44)
                            .background(.primary.opacity(0.11), in: Capsule())
                            .contentShape(Capsule())
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier(AccessibilityIdentifiers.Librarian.reply)
                    .rises(index, by: 40, every: 0.055, after: LibrarianOpening.wordsEnd + 0.14, when: arrives)
                }
            }
        }
        .scrollClipDisabled()
        .accessibilityElement(children: .contain)
        .accessibilityLabel(NSLocalizedString("Possible answers", comment: "The Librarian: accessibility label of the answers to tap"))
    }

    private var field: some View {
        @Bindable var conversation = conversation
        return HStack(alignment: .bottom, spacing: 6) {
            TextField(placeholder, text: $conversation.draft, axis: .vertical)
                .lineLimit(1...4)
                .scaledFont(16)
                .submitLabel(.send)
                .focused($isFocused)
                .padding(.vertical, 12)
                .frame(minHeight: 44)
                .accessibilityLabel(NSLocalizedString("Your message to the Librarian", comment: "The Librarian: accessibility label of the field"))
                .accessibilityIdentifier(AccessibilityIdentifiers.Librarian.messageField)
                .onChange(of: conversation.draft) { old, new in keep(new, after: old) }
            button
        }
        .padding(4)
        .padding(.leading, 14)
        .background(Color.sheet, in: .rect(cornerRadius: 26, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 26, style: .continuous)
                .strokeBorder(isFocused ? AnyShapeStyle(.tint) : AnyShapeStyle(.primary.opacity(0.2)), lineWidth: isFocused ? 2 : 0.5)
        }
        .shadow(color: .black.opacity(0.12), radius: 10, y: 6)
        .disabled(isSilent)
        .opacity(isSilent ? 0.5 : 1)
    }

    private var placeholder: String {
        if dictation.isListening { return NSLocalizedString("I’m listening…", comment: "The Librarian: the field while dictating") }
        return conversation.turns.isEmpty
            ? NSLocalizedString("Tired, happy, on the road…", comment: "The Librarian: the empty field, before the first message")
            : NSLocalizedString("Answer me…", comment: "The Librarian: the empty field, once the conversation has begun")
    }

    @ViewBuilder
    private var button: some View {
        if conversation.isThinking {
            roundButton("stop.fill", NSLocalizedString("Stop", comment: "The Librarian: take the message back"), .stopButton) { conversation.stop() }
        } else if hasDraft, !dictation.isOn {
            roundButton("arrow.up", NSLocalizedString("Send", comment: "The Librarian: send the message"), .sendButton) { send(conversation.draft) }
        } else if Dictation.isSupported {
            Button {
                withHapticFeedback {
                    if dictation.isOn {
                        dictation.stop()
                    } else {
                        isFocused = false
                        dictation.start(in: Locale(identifier: Bundle.main.preferredLocalizations.first ?? "en"))
                    }
                }
            } label: {
                Group {
                    if dictation.isStarting {
                        ProgressView()
                    } else {
                        Image(systemName: dictation.isListening ? "waveform" : "mic")
                            .font(.system(size: 20, weight: .medium))
                            .foregroundStyle(.tint)
                            .symbolEffect(.variableColor.iterative, isActive: dictation.isListening)
                    }
                }
                .frame(width: 44, height: 44)
                .contentShape(Circle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(dictation.isOn
                ? NSLocalizedString("Stop Dictating", comment: "The Librarian: end the dictation")
                : NSLocalizedString("Dictate", comment: "The Librarian: say the message instead of writing it"))
            .accessibilityIdentifier(AccessibilityIdentifiers.Librarian.dictateButton)
        }
    }

    private enum ButtonID { case sendButton, stopButton }

    private func roundButton(_ symbol: String, _ label: String, _ id: ButtonID, action: @escaping () -> Void) -> some View {
        Button {
            withHapticFeedback { action() }
        } label: {
            Image(systemName: symbol)
                .font(.system(size: 17, weight: .bold))
                .foregroundStyle(Color.onAccent)
                .frame(width: 44, height: 44)
                .background(.tint, in: Circle())
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
        .accessibilityIdentifier(id == .sendButton ? AccessibilityIdentifiers.Librarian.sendButton : AccessibilityIdentifiers.Librarian.stopButton)
    }

    private func send(_ text: String) {
        dictation.stop(discarding: true)
        // The answer needs the height.
        isFocused = false
        withHapticFeedback { conversation.send(text) }
    }

    /// A field of several lines takes Return as a new one: here it sends.
    private func keep(_ new: String, after old: String) {
        if new.count == old.count + 1, new.hasSuffix("\n") {
            conversation.draft = old
            if !conversation.isThinking { send(old) }
        } else if new.count > LibrarianConversation.messageLimit {
            conversation.draft = String(new.prefix(LibrarianConversation.messageLimit))
        }
    }
}
