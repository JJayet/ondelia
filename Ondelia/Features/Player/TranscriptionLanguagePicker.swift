import Speech
import SwiftUI

/// The language a book is recognised in. The default is the one heard in the audio; a choice
/// here is for when that is wrong.
struct TranscriptionLanguagePicker: View {
    /// The language heard in the audio, as a locale identifier. Nil until a first transcript.
    let detected: String?
    /// A locale identifier, or nil for the default.
    @Binding var selection: String?

    @Environment(\.dismiss) private var dismiss
    @State private var locales: [Locale] = []
    @State private var search = ""

    private var filtered: [Locale] {
        guard !search.isEmpty else { return locales }
        return locales.filter { Self.name(of: $0).localizedStandardContains(search) }
    }

    var body: some View {
        NavigationStack {
            List {
                Section {
                    Button { pick(nil) } label: {
                        row(
                            NSLocalizedString("Detect automatically", comment: "Transcription language: default option"),
                            detail: detected.map { Self.name(of: Locale(identifier: $0)) },
                            checked: selection == nil
                        )
                    }
                }
                .cardRows()
                Section {
                    ForEach(filtered, id: \.identifier) { locale in
                        Button { pick(locale.identifier) } label: {
                            row(Self.name(of: locale), detail: locale.identifier, checked: selection == locale.identifier)
                        }
                    }
                }
                .cardRows()
            }
            .searchable(text: $search, prompt: NSLocalizedString("Search languages", comment: "Transcription language: search field"))
            .navigationTitle(NSLocalizedString("Transcription language", comment: "Transcription language picker title"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button(NSLocalizedString("Done", comment: "Done button")) { withHapticFeedback { dismiss() } }
                }
            }
            .task {
                locales = await SpeechTranscriber.supportedLocales
                    .sorted { Self.name(of: $0).localizedStandardCompare(Self.name(of: $1)) == .orderedAscending }
            }
        }
        .tintedSheet()
    }

    private func pick(_ identifier: String?) {
        withHapticFeedback { selection = identifier }
        dismiss()
    }

    private func row(_ title: String, detail: String?, checked: Bool) -> some View {
        HStack {
            VStack(alignment: .leading, spacing: 2) {
                Text(title).foregroundStyle(.primary)
                if let detail {
                    Text(detail).font(.footnote).foregroundStyle(.secondary)
                }
            }
            Spacer()
            if checked {
                Image(systemName: "checkmark").foregroundStyle(.tint)
            }
        }
    }

    static func name(of locale: Locale) -> String {
        Locale.current.localizedString(forIdentifier: locale.identifier) ?? locale.identifier
    }
}
