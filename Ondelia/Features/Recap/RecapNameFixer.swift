import SwiftUI

/// "Correct a Name": the transcript misheard one that is not a character's, and it is put right in every note.
struct RecapNameFixer: View {
    let audiobookID: UUID
    let notes: [String]
    @State private var isOpen = false
    @State private var names: [String] = []
    @State private var heard: String?
    @State private var written = ""
    @FocusState private var isTyping: Bool

    var body: some View {
        if isOpen {
            VStack(alignment: .leading, spacing: 12) {
                if let heard {
                    Text(String(
                        format: NSLocalizedString("Heard “%@”. The right name:", comment: "Chapter notes: over the field to correct a name"),
                        heard
                    ))
                    .scaledFont(14)
                    .foregroundStyle(Color.quietText)
                    HStack(spacing: 10) {
                        TextField(heard, text: $written)
                            .scaledFont(16)
                            .focused($isTyping)
                            .autocorrectionDisabled()
                            .submitLabel(.done)
                            .onSubmit(fix)
                            .padding(.horizontal, 14)
                            .frame(minHeight: 44)
                            .background(.primary.opacity(0.08), in: .rect(cornerRadius: 14, style: .continuous))
                        Button(NSLocalizedString("Correct", comment: "Chapter notes: put a name right everywhere"), action: fix)
                            .buttonStyle(.capsule(height: 44))
                            .fixedSize()
                            .disabled(written.trimmingCharacters(in: .whitespaces).isEmpty)
                    }
                } else {
                    Text(names.isEmpty
                        ? NSLocalizedString("No name was found in these notes.", comment: "Chapter notes: nothing to correct")
                        : NSLocalizedString("Which one?", comment: "Chapter notes: over the names to choose from"))
                        .scaledFont(14)
                        .foregroundStyle(Color.quietText)
                    ScrollView(.horizontal) {
                        HStack(spacing: 8) {
                            ForEach(names, id: \.self) { name in
                                Button(name) {
                                    withHapticFeedback {
                                        (heard, written) = (name, name)
                                        isTyping = true
                                    }
                                }
                                .buttonStyle(.capsule(.quiet, height: 40))
                                .fixedSize()
                            }
                        }
                    }
                    .scrollIndicators(.hidden)
                }
            }
            .padding(16)
            .card(cornerRadius: 20)
            .overlay(alignment: .topTrailing) {
                Button {
                    withHapticFeedback { close() }
                } label: {
                    Image(systemName: "xmark")
                        .font(.system(size: 12, weight: .bold))
                        .foregroundStyle(Color.quietText)
                        .frame(width: 44, height: 44)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(NSLocalizedString("Close", comment: "Close button"))
            }
            .padding(.vertical, 6)
        } else {
            Button {
                withHapticFeedback {
                    Task {
                        names = await RecapNames.names(in: notes)
                        isOpen = true
                    }
                }
            } label: {
                Text(NSLocalizedString("Correct a Name", comment: "Chapter notes: the transcript misheard one"))
                    .scaledFont(14.5, weight: .semibold)
                    .accentText()
                    .frame(minHeight: 44)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
        }
    }

    private func fix() {
        guard let heard else { return }
        withHapticFeedback { ChapterNotes.shared.fix(heard, as: written, in: audiobookID) }
        close()
    }

    private func close() {
        (isOpen, heard, written, isTyping) = (false, nil, "", false)
    }
}
