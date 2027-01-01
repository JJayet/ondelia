import AudiobookShelfClient
import SwiftUI

/// One header being typed.
struct AudiobookShelfHeaderField: Identifiable {
    let id = UUID()
    var name = ""
    var value = ""
    /// Often a secret: dots until the listener asks to see it.
    var showsValue = false
}

/// The rows to type extra HTTP headers in, and the one that adds another.
struct AudiobookShelfHeaderRows: View {
    @Binding var fields: [AudiobookShelfHeaderField]

    var body: some View {
        ForEach($fields) { $field in
            VStack(alignment: .leading, spacing: 6) {
                TextField(
                    NSLocalizedString("Header Name", comment: "AudiobookShelf custom header: name field"),
                    text: $field.name
                )
                .foregroundStyle(isRefused(field.name) ? AnyShapeStyle(Color.deleteRed) : AnyShapeStyle(.primary))
                valueRow($field)
                if isRefused(field.name) {
                    Text(NSLocalizedString("This header cannot be set.", comment: "AudiobookShelf custom header: reserved or invalid name"))
                        .font(.caption)
                        .foregroundStyle(Color.deleteRed)
                }
            }
            .textInputAutocapitalization(.never)
            .autocorrectionDisabled()
        }
        .onDelete { fields.remove(atOffsets: $0) }

        Button(NSLocalizedString("Add Header", comment: "AudiobookShelf custom header: adds a row"), systemImage: "plus") {
            withHapticFeedback { fields.append(AudiobookShelfHeaderField()) }
        }
    }

    private func valueRow(_ field: Binding<AudiobookShelfHeaderField>) -> some View {
        let title = NSLocalizedString("Value", comment: "AudiobookShelf custom header: value field")
        let isShown = field.wrappedValue.showsValue
        return HStack(spacing: 8) {
            Group {
                if isShown {
                    TextField(title, text: field.value)
                } else {
                    SecureField(title, text: field.value)
                }
            }
            .foregroundStyle(Color.quietText)
            Button {
                withHapticFeedback { field.wrappedValue.showsValue.toggle() }
            } label: {
                Image(systemName: isShown ? "eye.slash" : "eye").scaledSymbol(15).frame(width: 44)
            }
            .buttonStyle(.text)
            .accessibilityLabel(isShown
                ? NSLocalizedString("Hide Value", comment: "AudiobookShelf custom header: hide what is typed as its value")
                : NSLocalizedString("Show Value", comment: "AudiobookShelf custom header: show what is typed as its value"))
        }
    }

    private func isRefused(_ name: String) -> Bool {
        let name = name.trimmingCharacters(in: .whitespaces)
        return !name.isEmpty && !AudiobookShelfHeaders.isUsable(name: name)
    }
}

struct AudiobookShelfHeadersFooter: View {
    var body: some View {
        Text(NSLocalizedString(
            "Sent with every request to this server, for a reverse proxy that asks for them. Kept in your keychain.",
            comment: "AudiobookShelf custom headers footer"
        ))
    }
}

/// The extra headers of a server the listener is signed in to. Saved on the way out.
struct AudiobookShelfHeadersView: View {
    let account: AudiobookShelfAccount
    @State private var fields: [AudiobookShelfHeaderField]

    init(account: AudiobookShelfAccount) {
        self.account = account
        let stored = AudiobookShelfHeaders.stored(under: account.headersKey)
        _fields = State(initialValue: stored.sorted { $0.key < $1.key }.map { .init(name: $0.key, value: $0.value) })
    }

    var body: some View {
        List {
            Section {
                AudiobookShelfHeaderRows(fields: $fields)
            } footer: {
                AudiobookShelfHeadersFooter()
            }
            .cardRows()
        }
        .navigationTitle(NSLocalizedString("Custom Headers", comment: "AudiobookShelf: extra HTTP headers for a server"))
        .navigationBarTitleDisplayMode(.inline)
        .onPageBackground()
        .onDisappear {
            let headers = AudiobookShelfHeaders.usable(fields.map { ($0.name, $0.value) })
            guard headers != AudiobookShelfHeaders.stored(under: account.headersKey) else { return }
            AudiobookShelfService.shared.setHeaders(headers, for: account)
            Task { await AudiobookShelfCatalog.shared.refresh(force: true) }
        }
    }
}
