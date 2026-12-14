import SwiftUI

/// The one moment the persona comes forward by itself (design 16c): a book just ran out, and
/// it offers three directions, each with why. No microphone here: the rows are the answers.
struct LibraireFinishView: View {
    let book: AudiobookModel

    @AppStorage(Recommender.Persona.key) private var persona: Recommender.Persona = .ondine
    @State private var directions: [Recommender.Pick] = []
    @State private var line: String?
    @State private var thinking = true
    @Environment(\.dismiss) private var dismiss
    @Environment(\.playerRouter) private var playerRouter

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                Label(NSLocalizedString("Finished", comment: "Recommendations, after a book: the badge over its title"), systemImage: "checkmark")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(.green)
                    .padding(.horizontal, 12)
                    .frame(height: 32)
                    .glassEffect(.regular.tint(.green.opacity(0.18)), in: Capsule())
                Text(book.title ?? AudiobookModel.unknownTitle)
                    .font(.system(size: 34, weight: .bold))
                    .tracking(-1)
                    .padding(.top, 14)
                if let author = book.author {
                    Text(author).font(.system(size: 15)).foregroundStyle(.secondary).padding(.top, 4)
                }
                stats.padding(.top, 22)
                HStack(spacing: 10) {
                    LibraireOrb(busy: thinking)
                    Text(persona.name).font(.system(size: 13, weight: .semibold))
                }
                .padding(.top, 28)
                Text(line ?? Self.plainLine)
                    .font(.system(size: 22, weight: .semibold))
                    .tracking(-0.6)
                    .padding(.top, 12)
                    .contentTransition(.opacity)
                VStack(spacing: 10) {
                    ForEach(Array(directions.enumerated()), id: \.element.id) { index, pick in
                        direction(pick, first: index == 0)
                    }
                }
                .padding(.top, 18)
                Button(NSLocalizedString("Later", comment: "Recommendations, after a book: close without choosing")) { dismiss() }
                    .font(.system(size: 15, weight: .semibold))
                    .frame(maxWidth: .infinity)
                    .padding(.top, 24)
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 28)
        }
        .background { TintedBackground(tint: CoverTintCache.tint(for: book), intensity: 1.2).ignoresSafeArea() }
        .task { await load() }
    }

    private static var plainLine: String {
        NSLocalizedString("A fine journey. Three directions for what's next: your choice.", comment: "Recommendations, after a book: the line without the model")
    }

    private var stats: some View {
        let sessions = ReadingStatistics.shared.sessions.filter { $0.bookID == book.id }
        let days = sessions.map(\.startedAt).min().map { max(1, Int(ceil(Date().timeIntervalSince($0) / 86_400))) }
        let listeningDays = Set(sessions.map { Calendar.current.startOfDay(for: $0.startedAt) }).count
        return HStack(alignment: .top, spacing: 0) {
            if let days {
                stat(String(format: NSLocalizedString("%d d", comment: "Recommendations, after a book: days, abbreviated"), days),
                     NSLocalizedString("to finish it", comment: "Recommendations, after a book: under the days it took"))
            }
            if listeningDays > 0 {
                stat("\(listeningDays)", NSLocalizedString("listening days", comment: "Recommendations, after a book: days with listening"))
            }
            stat(book.speed.formatted(.number.precision(.fractionLength(0...2))) + "×",
                 NSLocalizedString("speed", comment: "Recommendations, after a book: under the playback speed"))
        }
    }

    private func stat(_ value: String, _ caption: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(value).font(.system(size: 22, weight: .bold))
            Text(caption).font(.system(size: 12)).foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func direction(_ pick: Recommender.Pick, first: Bool) -> some View {
        let accent = ThemeManager.shared.accentColor.color
        return Button {
            dismiss()
            Libraire.play(pick.candidate, router: playerRouter)
        } label: {
            HStack(spacing: 14) {
                LibraireCover(candidate: pick.candidate, side: 56, cornerRadius: 10)
                VStack(alignment: .leading, spacing: 3) {
                    Text(pick.tag.uppercased())
                        .font(.system(size: 10, weight: .semibold))
                        .tracking(1.4)
                        .foregroundStyle(first ? AnyShapeStyle(.tint) : AnyShapeStyle(.secondary))
                    Text(pick.candidate.title).font(.system(size: 16, weight: .semibold)).lineLimit(1)
                    Text(pick.reason).font(.system(size: 13)).foregroundStyle(.secondary).lineLimit(2)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                if let duration = pick.candidate.duration {
                    Text(duration.hoursMinutesFormatted).font(.system(size: 12)).foregroundStyle(.secondary)
                }
            }
            .padding(14)
            .background(first ? accent.opacity(0.1) : .clear, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
            .glassCard(cornerRadius: 22)
            .overlay {
                if first { RoundedRectangle(cornerRadius: 22, style: .continuous).strokeBorder(accent.opacity(0.35), lineWidth: 1) }
            }
        }
        .buttonStyle(.plain)
    }

    private func load() async {
        let manager = AudiobookManager.shared
        let picks = Recommender.directions(
            books: manager.audiobooks,
            collections: manager.collections,
            server: AudiobookShelfCatalog.shared.unjoined(linked: AudiobookShelfService.shared.libraryBooks),
            persona: persona,
            rejected: Set(LibraireThread.shared.rejected)
        )
        directions = picks
        let spoken = await Recommender.finishLine(for: book, directions: picks, persona: persona)
        withAnimation { line = spoken; thinking = false }
        if !picks.isEmpty {
            LibraireThread.shared.record(speaker: persona.name, reply: nil, line: spoken ?? Self.plainLine, picks: picks)
        }
    }
}

extension View {
    /// Shows design 16c when playback runs out of a book. `isActive`: whether this view is
    /// the one on screen to present it (the Library under the player cover is not).
    func finishedBookPrompt(isActive: Bool = true) -> some View {
        sheet(item: Binding(
            get: { isActive ? LibraireThread.shared.finished : nil },
            set: { LibraireThread.shared.finished = $0 }
        )) { finished in
            if let book = AudiobookManager.shared.audiobooks.first(where: { $0.id == finished.id }) {
                LibraireFinishView(book: book)
                    .presentationDragIndicator(.visible)
            }
        }
    }
}
