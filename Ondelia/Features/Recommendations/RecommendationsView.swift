import SwiftUI

/// A persona's picks, up to three audiobooks each with why, then a conversation: the listener
/// asks for something else ("shorter", "less sci-fi") and gets three new picks. Picked on device
/// (`Recommender`).
struct RecommendationsView: View {
    let history: [AudiobookModel]
    let collections: [CollectionModel]
    let server: [AudiobookShelfAPI.Item]

    struct Turn: Identifiable {
        let id = UUID()
        let request: String?
        let speaker: String
        let reply: Recommender.Reply
    }

    @AppStorage(Recommender.Persona.key) private var persona: Recommender.Persona = .ondine
    @State private var turns: [Turn] = []
    @State private var failure: String?
    @State private var loading = false
    @State private var request = ""
    @Environment(\.dismiss) private var dismiss
    @Environment(\.audiobookShelfPlay) private var play

    var body: some View {
        NavigationStack {
            ScrollViewReader { proxy in
                List {
                    if let failure, turns.isEmpty {
                        ContentUnavailableView(
                            NSLocalizedString("No Picks", comment: "Recommendations: none could be made"),
                            systemImage: "sparkles",
                            description: Text(failure)
                        )
                    }
                    ForEach(turns) { turn in
                        Section { rows(turn) }
                    }
                    if loading { thinking }
                }
                .listStyle(.plain)
                .onChange(of: turns.count) {
                    guard let last = turns.last?.id else { return }
                    withAnimation { proxy.scrollTo(last, anchor: .top) }
                }
            }
            .safeAreaInset(edge: .bottom) {
                if Recommender.isModelAvailable, !turns.isEmpty { chatBar }
            }
            .navigationTitle(NSLocalizedString("Recommended for You", comment: "Recommendations screen title"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { toolbar }
        }
        .task(id: persona) { await load() }
    }

    @ToolbarContentBuilder
    private var toolbar: some ToolbarContent {
        ToolbarItem(placement: .cancellationAction) {
            Button(NSLocalizedString("Done", comment: "Done button")) { dismiss() }
        }
        ToolbarItemGroup(placement: .primaryAction) {
            Menu {
                ForEach(Recommender.Persona.allCases) { option in
                    Button { persona = option } label: {
                        if option == persona { Label(option.name, systemImage: "checkmark") } else { Text(option.name) }
                        Text(option.summary)
                    }
                }
            } label: {
                Image(systemName: "theatermasks")
            }
            .accessibilityLabel(NSLocalizedString("Personality", comment: "Recommendations: who speaks, a menu"))
            Button {
                Task { await load() }
            } label: {
                Image(systemName: "arrow.clockwise")
            }
            .disabled(loading)
            .accessibilityLabel(NSLocalizedString("Other Picks", comment: "Recommendations: ask again"))
        }
    }

    @ViewBuilder
    private func rows(_ turn: Turn) -> some View {
        if let request = turn.request {
            Text(request)
                .padding(.horizontal, 12)
                .padding(.vertical, 8)
                .background(Color.accentColor.opacity(0.18), in: RoundedRectangle(cornerRadius: 16))
                .frame(maxWidth: .infinity, alignment: .trailing)
                .listRowBackground(Color.clear)
                .listRowSeparator(.hidden)
        }
        VStack(alignment: .leading, spacing: 4) {
            SectionLabel(turn.speaker)
            Text(turn.reply.picks.isEmpty
                ? NSLocalizedString("Nothing stood out this time. Try again.", comment: "Recommendations: the model picked nothing usable")
                : turn.reply.intro)
                .font(.system(size: 15))
        }
        .listRowBackground(Color.clear)
        ForEach(turn.reply.picks) { pick in
            VStack(alignment: .leading, spacing: 6) {
                SectionLabel(title(pick.kind))
                row(pick.candidate)
                Text(pick.reason)
                    .font(.system(size: 13))
                    .foregroundStyle(.secondary)
            }
            .listRowBackground(Color.clear)
        }
    }

    private var thinking: some View {
        HStack(spacing: 10) {
            ProgressView()
            Text(String(format: NSLocalizedString("%@ is looking…", comment: "Recommendations: the persona's name, picking"), persona.name))
                .foregroundStyle(.secondary)
        }
        .listRowBackground(Color.clear)
    }

    private var chatBar: some View {
        HStack(spacing: 8) {
            TextField(String(format: NSLocalizedString("Ask %@…", comment: "Recommendations: the persona's name, in the chat field"), persona.name), text: $request)
                .submitLabel(.send)
                .onSubmit(send)
                .padding(.horizontal, 14)
                .padding(.vertical, 10)
                .glassEffect(.regular, in: Capsule())
            Button(action: send) {
                Image(systemName: "arrow.up")
                    .font(.system(size: 15, weight: .semibold))
                    .frame(width: 40, height: 40)
            }
            .buttonStyle(.plain)
            .glassEffect(.regular.interactive(), in: Circle())
            .disabled(loading || request.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            .accessibilityLabel(NSLocalizedString("Send", comment: "Recommendations: send the request to the persona"))
        }
        .padding(.horizontal)
        .padding(.bottom, 8)
    }

    private func title(_ kind: Recommender.Pick.Kind) -> String {
        switch kind {
        case .resume: NSLocalizedString("Continue", comment: "Recommendations: the book in progress")
        case .nextInSeries: NSLocalizedString("Next in a Series", comment: "Recommendations: the next volume of a series")
        case .different: NSLocalizedString("Something Different", comment: "Recommendations: the model's pick away from the usual")
        }
    }

    @ViewBuilder
    private func row(_ candidate: Recommender.Candidate) -> some View {
        switch candidate.source {
        case .server(let item):
            AudiobookShelfBookRow(item: item)
        case .book(let book):
            EnhancedAudiobookRowView(audiobook: book) {
                dismiss()
                play?.run(book)
            }
        }
    }

    /// Starts over: a new opening, the conversation dropped.
    private func load() async {
        loading = true
        failure = nil
        turns = []
        defer { loading = false }
        do {
            let reply = try await Recommender.recommend(books: history, collections: collections, server: server, persona: persona)
            guard !Task.isCancelled else { return }
            if reply.picks.isEmpty {
                failure = NSLocalizedString("Nothing stood out this time. Try again.", comment: "Recommendations: the model picked nothing usable")
            } else {
                turns = [Turn(request: nil, speaker: persona.name, reply: reply)]
            }
        } catch {
            failure = error.localizedDescription
        }
    }

    private func send() {
        let text = request.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty, !loading else { return }
        request = ""
        Task { await answer(text) }
    }

    private func answer(_ text: String) async {
        loading = true
        defer { loading = false }
        let earlier = turns.compactMap { turn in turn.request.map { Recommender.Exchange(request: $0, reply: turn.reply.intro) } }
        let reply = await Recommender.reply(
            to: text,
            earlier: earlier,
            suggested: Set(turns.flatMap { $0.reply.picks.map(\.id) }),
            books: history,
            collections: collections,
            server: server,
            persona: persona
        )
        turns.append(Turn(request: text, speaker: persona.name, reply: reply))
    }
}

/// The Library's way in: opens the picks in a sheet, reading the history and the server books
/// only then.
struct RecommendationsButton: View {
    let history: () -> [AudiobookModel]
    let server: () -> [AudiobookShelfAPI.Item]
    @State private var shown = false

    var body: some View {
        Button {
            withHapticFeedback { shown = true }
        } label: {
            Image(systemName: "sparkles")
                .font(.system(size: 15, weight: .semibold))
        }
        .accessibilityLabel(NSLocalizedString("Recommended for You", comment: "Recommendations screen title"))
        .sheet(isPresented: $shown) {
            RecommendationsView(history: history(), collections: AudiobookManager.shared.collections, server: server())
        }
    }
}
