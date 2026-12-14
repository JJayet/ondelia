import SwiftUI

/// The persona's screen, pushed from the Library (design 16a/16e): one sentence, one book in
/// evidence and two beside it, and chips to answer with. No keyboard: each chip reshapes the
/// picks, and "Not This One" turns the book in evidence down for good.
struct LibraireView: View {
    let books: [AudiobookModel]
    let collections: [CollectionModel]
    let server: [AudiobookShelfAPI.Item]

    @AppStorage(Recommender.Persona.key) private var persona: Recommender.Persona = .ondine
    @State private var mood: Recommender.Mood = .base
    /// A suggested answer the listener tapped, in place of a mood.
    @State private var ask: String?
    @State private var reply: Recommender.Reply?
    @State private var hero = 0
    @State private var busy = false
    @State private var note: String?
    @State private var failure: String?
    @State private var showsThread = false
    /// This visit's turns, for the model: the week's thread would have it repeat itself.
    @State private var exchanges: [Recommender.Exchange] = []
    @Environment(\.playerRouter) private var playerRouter

    private let thread = LibraireThread.shared

    private var picks: [Recommender.Pick] { reply?.picks ?? [] }
    private var heroPick: Recommender.Pick? { picks.indices.contains(hero) ? picks[hero] : nil }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                header
                if let failure {
                    ContentUnavailableView(
                        NSLocalizedString("No Picks", comment: "Recommendations: none could be made"),
                        systemImage: "sparkles",
                        description: Text(failure)
                    )
                } else if let heroPick {
                    LibraireHeroCard(pick: heroPick) { Libraire.play(heroPick.candidate, router: playerRouter) }
                        .padding(.top, 16)
                        .opacity(busy ? 0.35 : 1)
                    others.padding(.top, 12).opacity(busy ? 0.35 : 1)
                }
            }
            .padding(.horizontal, 16)
            .padding(.bottom, 16)
                .animation(.easeInOut(duration: 0.3), value: busy)
        }
        .animation(.easeInOut(duration: 0.25), value: busy)
        .scrollBounceBehavior(.basedOnSize)
        .safeAreaInset(edge: .bottom) {
            // Answers only to something said: none while it thinks, nor before it has spoken.
            if reply != nil, !busy { chips.transition(.opacity) }
        }
        .background { TintedBackground(tint: tint, intensity: 1.1).ignoresSafeArea() }
        .navigationBarTitleDisplayMode(.inline)
        .toolbar(.hidden, for: .tabBar)
        .toolbar { toolbar }
        .sheet(isPresented: $showsThread) { LibraireThreadView() }
        .task(id: persona) { await load(.base) }
    }

    private static let ground = Color(red: 0.027, green: 0.031, blue: 0.039)

    private var tint: CoverTint {
        if case .book(let book) = heroPick?.candidate.source { return CoverTintCache.tint(for: book) }
        return .fallback
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 10) {
                LibraireOrb(busy: busy)
                Text(persona.name).font(.system(size: 13, weight: .semibold))
                if let answered = ask ?? (mood == .base ? nil : mood.label) {
                    Text(String(format: NSLocalizedString("you · %@", comment: "Recommendations: the chip the listener answered with"), answered))
                        .font(.system(size: 11.5, weight: .medium))
                        .foregroundStyle(.secondary)
                        .padding(.horizontal, 11)
                        .frame(height: 26)
                        .overlay { Capsule().strokeBorder(Color.primary.opacity(0.24), lineWidth: 0.5) }
                        .frame(maxWidth: .infinity, alignment: .trailing)
                }
            }
            .frame(minHeight: 30)
            Text(busy ? String(format: NSLocalizedString("%@ is looking…", comment: "Recommendations: the persona's name, picking"), persona.name) : Libraire.headline(reply?.intro ?? ""))
                .font(.system(size: 26, weight: .semibold))
                .tracking(-0.8)
                .lineSpacing(-2)
                .frame(maxWidth: .infinity, minHeight: 91, alignment: .topLeading)
                .padding(.top, 14)
                .accessibilityAddTraits(.updatesFrequently)
                .contentTransition(.opacity)
            if let note, !busy {
                Text(note)
                    .font(.system(size: 12.5))
                    .foregroundStyle(.secondary)
                    .padding(.top, 6)
            }
        }
        .padding(.horizontal, 4)
        .padding(.top, 8)
    }

    private var others: some View {
        HStack(spacing: 10) {
            ForEach(Array(picks.enumerated()).filter { $0.offset != hero }, id: \.element.id) { index, pick in
                LibraireOtherPick(pick: pick) {
                    withAnimation { hero = index; note = nil }
                }
            }
        }
    }

    private var chips: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(NSLocalizedString("Answer", comment: "Recommendations: label over the reply chips").uppercased())
                .font(.system(size: 10.5, weight: .semibold))
                .tracking(1.2)
                .foregroundStyle(.secondary)
                .padding(.horizontal, 4)
            ChipFlow {
                // Length is a fact the model cannot weigh: Shorter stays the app's own chip.
                LibraireChip(label: Recommender.Mood.shorter.label, pressed: mood == .shorter) {
                    answer(mood == .shorter ? .base : .shorter)
                }
                if let suggestions = reply?.suggestions, !suggestions.isEmpty {
                    ForEach(suggestions, id: \.self) { suggestion in
                        LibraireChip(label: suggestion, pressed: ask == suggestion) {
                            answer(.base, ask: ask == suggestion ? nil : suggestion)
                        }
                    }
                } else {
                    LibraireChip(label: Recommender.Mood.sameWorld.label, pressed: mood == .sameWorld) {
                        answer(mood == .sameWorld ? .base : .sameWorld)
                    }
                }
                LibraireChip(label: NSLocalizedString("Not This One", comment: "Recommendations: reply chip, turn the book down"), action: skip)
                if Recommender.isModelAvailable {
                    LibraireChip(label: Recommender.Mood.surprise.label, pressed: mood == .surprise, lively: mood != .surprise) {
                        answer(mood == .surprise ? .base : .surprise)
                    }
                }
            }
        }
        .padding(.horizontal, 16)
        .padding(.top, 36)
        .padding(.bottom, 8)
        // The picks scroll under the chips: the ground covers them, as at the foot of design 16a.
        .background {
            LinearGradient(
                stops: [.init(color: .clear, location: 0), .init(color: Self.ground.opacity(0.97), location: 0.1)],
                startPoint: .top,
                endPoint: .bottom
            )
            .ignoresSafeArea()
        }
    }

    @ToolbarContentBuilder
    private var toolbar: some ToolbarContent {
        ToolbarItem(placement: .topBarTrailing) {
            Menu {
                Picker(NSLocalizedString("Personality", comment: "Recommendations: who speaks, a menu"), selection: $persona) {
                    ForEach(Recommender.Persona.allCases) { option in
                        Text(option.name).tag(option)
                    }
                }
                Text(persona.summary)
            } label: {
                Image(systemName: "theatermasks")
            }
            .accessibilityLabel(NSLocalizedString("Personality", comment: "Recommendations: who speaks, a menu"))
        }
        ToolbarItem(placement: .topBarTrailing) {
            Button { showsThread = true } label: {
                Label(NSLocalizedString("What We Said", comment: "Recommendations: the thread of this week"), systemImage: "clock.arrow.circlepath")
                    .labelStyle(.titleAndIcon)
                    .font(.system(size: 13, weight: .semibold))
            }
        }
    }

    private func answer(_ next: Recommender.Mood, ask asked: String? = nil) {
        withHapticFeedback {}
        Task { await load(next, ask: asked) }
    }

    /// Turns the book in evidence down, for good, and brings the next one forward.
    private func skip() {
        guard let heroPick else { return }
        withHapticFeedback {}
        thread.reject(heroPick.id)
        if hero + 1 < picks.count {
            withAnimation { hero += 1 }
            note = NSLocalizedString("Noted: I won't suggest it again.", comment: "Recommendations: after Not This One")
        } else {
            Task { await load(mood, ask: ask) }
        }
    }

    private func load(_ next: Recommender.Mood, ask asked: String? = nil) async {
        busy = true
        note = nil
        defer { busy = false }
        do {
            let result = try await Recommender.recommend(
                books: books,
                collections: collections,
                server: server,
                persona: persona,
                mood: next,
                ask: asked,
                earlier: exchanges,
                rejected: Set(thread.rejected)
            )
            guard !Task.isCancelled else { return }
            let nothing = NSLocalizedString("Nothing stood out this time. Try again.", comment: "Recommendations: the model picked nothing usable")
            // Nothing for this answer: the picks before it stay, with a word why.
            guard !result.picks.isEmpty else {
                if reply == nil { failure = nothing } else { note = nothing }
                return
            }
            withAnimation {
                mood = next
                ask = asked
                hero = 0
                failure = nil
                reply = result
            }
            let answered = asked ?? (next == .base ? nil : next.label)
            if let answered { exchanges.append(Recommender.Exchange(request: answered, reply: result.intro)) }
            thread.record(speaker: persona.name, reply: answered, line: Libraire.headline(result.intro), picks: result.picks)
        } catch {
            failure = error.localizedDescription
        }
    }
}
