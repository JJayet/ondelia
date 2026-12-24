import LibraryModels
import SwiftUI

/// Picks the Hardcover book an audiobook stands for.
///
/// Opens on the results for the audiobook's own title and author, those of its length first; the
/// search field is there for the rips whose tags are wrong enough that the automatic query
/// misses, and takes a link to the book on Hardcover too.
struct HardcoverBookPickerView: View {
    let audiobook: AudiobookModel

    @Environment(\.dismiss) private var dismiss
    private let service = HardcoverService.shared

    @State private var matches: [HardcoverMatch] = []
    @State private var errorMessage: String?
    @State private var isSearching = false
    @State private var query = ""
    @State private var searchTask: Task<Void, Never>?

    var body: some View {
        NavigationStack {
            content
                .navigationTitle(NSLocalizedString("Link to Hardcover", comment: "Hardcover link menu item"))
                .navigationSubtitle(NSLocalizedString("Adds the summary, publication date and series.", comment: "Hardcover picker: what a link does"))
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        Button(NSLocalizedString("Cancel", comment: "Cancel button")) {
                            withHapticFeedback { dismiss() }
                        }
                    }
                    if audiobook.hardcover != nil {
                        ToolbarItem(placement: .confirmationAction) {
                            Button(NSLocalizedString("Unlink", comment: "Hardcover unlink button"), role: .destructive) {
                                withHapticFeedback {}
                                Task {
                                    await service.link(nil, to: audiobook)
                                    dismiss()
                                }
                            }
                        }
                    }
                }
                .searchable(
                    text: $query,
                    prompt: Text(NSLocalizedString("Title and author", comment: "Hardcover search prompt"))
                )
                .safeAreaInset(edge: .bottom) { pasteLink }
                .onChange(of: query) { _, newValue in scheduleSearch(newValue) }
                .task { await runSearch(service.searchQuery(for: audiobook)) }
                .onDisappear { searchTask?.cancel() }
        }
    }

    @ViewBuilder
    private var content: some View {
        if isSearching {
            ProgressView(NSLocalizedString("Searching…", comment: "Hardcover search in progress"))
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else if let errorMessage {
            ContentUnavailableView(
                NSLocalizedString("Search Failed", comment: "Hardcover search failure title"),
                systemImage: "exclamationmark.triangle",
                description: Text(errorMessage)
            )
        } else if matches.isEmpty {
            ContentUnavailableView(
                NSLocalizedString("No Matches", comment: "Hardcover empty results title"),
                systemImage: "magnifyingglass",
                description: Text(NSLocalizedString(
                    "Try fewer words, or the author's name.",
                    comment: "Hardcover empty results message"
                ))
            )
        } else {
            List(matches) { match in
                let hit = match.hit
                Button {
                    withHapticFeedback {}
                    Task {
                        await service.link(HardcoverLink(hit), to: audiobook)
                        dismiss()
                    }
                } label: {
                    HardcoverBookRow(
                        title: hit.title,
                        author: hit.author,
                        artworkURL: hit.artworkURL,
                        isLinked: audiobook.hardcover?.id == hit.id,
                        reason: match.reason
                    )
                }
                .buttonStyle(.plain)
            }
            .listStyle(.plain)
        }
    }

    /// The system's own button: it reads the clipboard without asking each time.
    private var pasteLink: some View {
        HStack {
            Text(NSLocalizedString("Paste a Hardcover link", comment: "Hardcover picker: paste the address of a book"))
                .scaledFont(15, weight: .semibold)
            Spacer()
            PasteButton(payloadType: String.self) { strings in
                guard let text = strings.first else { return }
                Task { @MainActor in query = text }
            }
            .labelStyle(.iconOnly)
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 10)
        .background(.bar)
    }

    /// Waits out the typing before searching: one request per pause, not one per keystroke.
    private func scheduleSearch(_ text: String) {
        searchTask?.cancel()
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        let effective = trimmed.isEmpty ? service.searchQuery(for: audiobook) : trimmed
        searchTask = Task {
            try? await Task.sleep(for: .milliseconds(500))
            guard !Task.isCancelled else { return }
            await runSearch(effective)
        }
    }

    private func runSearch(_ text: String) async {
        isSearching = true
        errorMessage = nil
        do {
            let found = try await service.matches(for: audiobook, searching: text)
            guard !Task.isCancelled else { return }
            matches = found
        } catch {
            guard !Task.isCancelled else { return }
            errorMessage = error.localizedDescription
            Log.hardcover.error("Search failed: \(error.localizedDescription)")
        }
        isSearching = false
    }
}

/// One search result, or the book an audiobook is already linked to.
struct HardcoverBookRow: View {
    let title: String
    let author: String
    let artworkURL: URL?
    var isLinked = false
    /// "Same title, same length": why it is proposed.
    var reason: String?

    var body: some View {
        HStack(spacing: 12) {
            AsyncImage(url: artworkURL) { image in
                image.resizable().aspectRatio(contentMode: .fill)
            } placeholder: {
                RoundedRectangle(cornerRadius: 6)
                    .fill(Color.secondary.opacity(0.2))
            }
            .frame(width: 44, height: 60)
            .clipShape(RoundedRectangle(cornerRadius: 6))
            .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .foregroundStyle(Color.primaryText)
                    .lineLimit(2)
                Text(author)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                if let reason {
                    Text(reason).scaledFont(13, weight: .semibold).accentText()
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            if isLinked {
                Image(systemName: "checkmark")
                    .foregroundStyle(.tint)
                    .accessibilityLabel(NSLocalizedString("Linked", comment: "Hardcover linked book"))
            }
        }
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }
}

#Preview("Hardcover Row") {
    List {
        HardcoverBookRow(
            title: "Awaken Online: Catharsis",
            author: "Travis Bagwell",
            artworkURL: nil,
            isLinked: true
        )
    }
}
