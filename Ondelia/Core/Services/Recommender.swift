import Foundation
import FoundationModels

/// "What next?" in at least three picks: the book to continue and the next volume of a series
/// the listener finished a volume of, when there are such, then something different for every
/// slot left. Said by a `Persona`, who then takes requests ("something shorter") and picks again.
///
/// The first two are facts the app knows, so it states them itself. The rest is the model's:
/// Apple's on-device model, which knows little about books by itself, picks by number from a
/// shortlist of books the listener can already play, with their blurbs, and speaks in the
/// persona's voice. Nothing leaves the device.
@MainActor
enum Recommender {
    struct Pick: Identifiable {
        enum Kind { case resume, nextInSeries, different }

        let kind: Kind
        let candidate: Candidate
        let reason: String
        var id: String { candidate.id }
    }

    static let pickCount = 3
    /// How many books the model reads: they must fit its 4k-token context with the history and
    /// blurbs, in French too.
    static let shortlistSize = 20
    static let historySize = 10

    static var isModelAvailable: Bool { SystemLanguageModel.default.isAvailable }

    static func recommend(
        books: [AudiobookModel],
        collections: [CollectionModel],
        server: [AudiobookShelfAPI.Item],
        persona: Persona,
        useModel: Bool = isModelAvailable
    ) async throws -> Reply {
        guard !history(books).isEmpty else { throw Failure.noHistory }
        let picks = [resume(history(books)), nextInSeries(books: books, collections: collections)].compactMap { $0 }
        let different = await different(
            Conversation(persona: persona, already: picks, earlier: [], request: nil),
            count: pickCount - picks.count,
            books: books,
            collections: collections,
            server: server,
            useModel: useModel
        )
        return Reply(intro: different.intro, picks: picks + different.picks)
    }

    /// The listener's answer: three new picks for it, none suggested before.
    static func reply(
        to request: String,
        earlier: [Exchange],
        suggested: Set<String>,
        books: [AudiobookModel],
        collections: [CollectionModel],
        server: [AudiobookShelfAPI.Item],
        persona: Persona,
        useModel: Bool = isModelAvailable
    ) async -> Reply {
        await different(
            Conversation(persona: persona, already: [], earlier: earlier, request: request, suggested: suggested),
            count: pickCount,
            books: books,
            collections: collections,
            server: server,
            useModel: useModel
        )
    }

    /// What the model is told besides the books: who it is, what the app already picked, and
    /// what was said so far.
    struct Conversation {
        let persona: Persona
        let already: [Pick]
        let earlier: [Exchange]
        let request: String?
        var suggested: Set<String> = []
    }

    /// The book most recently played and not finished, past a sample.
    static func resume(_ history: [AudiobookModel]) -> Pick? {
        guard let book = history.first(where: { !$0.isFinished }) else { return nil }
        let reason = String(
            format: NSLocalizedString("%d%% listened · %@ left", comment: "Recommendations: why to continue a book"),
            Int(book.currentPosition / max(book.duration, 1) * 100),
            max(book.duration - book.currentPosition, 0).hoursMinutesFormatted
        )
        return Pick(kind: .resume, candidate: Candidate(book), reason: reason)
    }

    /// The volume after the furthest one played, in the series most recently played, when that
    /// furthest one is finished: never an earlier volume, and never a series still underway
    /// (that is `resume`). A server series counts its server books too, in the server's order.
    static func nextInSeries(books: [AudiobookModel], collections: [CollectionModel]) -> Pick? {
        let groups = CollectionGroup.build(collections: seriesCollections(collections), audiobooks: books, keepEmpty: false)
        var best: (pick: Pick, played: Date)?
        for group in groups {
            let volumes = group.volumes(showMissing: false)
            guard let last = volumes.lastIndex(where: { volume in
                if case .owned(let book) = volume { isStarted(book) } else { false }
            }), case .owned(let furthest) = volumes[last], furthest.isFinished,
                  furthest.lastPlayed > best?.played ?? .distantPast else { continue }
            let next = volumes[(last + 1)...].lazy.compactMap { volume -> Candidate? in
                switch volume {
                case .owned(let book): isStarted(book) ? nil : Candidate(book, series: group.name)
                case .server(let item): Candidate(item)
                case .missing: nil
                }
            }.first
            guard let next else { continue }
            let reason = String(
                format: NSLocalizedString("Next in %@, after %@", comment: "Recommendations: series name, then the volume finished"),
                group.name,
                furthest.title ?? AudiobookModel.unknownTitle
            )
            best = (Pick(kind: .nextInSeries, candidate: next, reason: reason), furthest.lastPlayed)
        }
        return best?.pick
    }

    /// `count` books away from the listener's authors and series, picked by the model. What it
    /// does not fill — out of range, repeated, or no model on this device — the shortlist's
    /// order fills, with a reason and an opening line the persona has ready.
    static func different(
        _ conversation: Conversation,
        count: Int,
        books: [AudiobookModel],
        collections: [CollectionModel],
        server: [AudiobookShelfAPI.Item],
        useModel: Bool
    ) async -> Reply {
        let persona = conversation.persona
        let history = Array(history(books).prefix(historySize))
        let excluded = conversation.suggested.union(conversation.already.map(\.id))
        let shortlist = differentShortlist(books: books, collections: collections, server: server, excluding: excluded, atLeast: count)
        guard count > 0, !history.isEmpty, !shortlist.isEmpty else { return Reply(intro: persona.greeting, picks: []) }

        var picks: [Pick] = []
        var taken = Set<Int>()
        var generated: GeneratedPicks?
        if useModel {
            do {
                generated = try await modelReply(conversation, history: history, shortlist: shortlist)
            } catch {
                // Context too long, a guardrail, a language it lacks: the shortlist still picks.
                Log.ui.error("Recommendations: the model failed: \(error.localizedDescription)")
            }
        }
        // The number is 1-based and only a guide: a model can still go out of range or repeat.
        for pick in generated?.picks ?? [] where picks.count < count {
            guard shortlist.indices.contains(pick.number - 1), taken.insert(pick.number - 1).inserted else { continue }
            picks.append(Pick(kind: .different, candidate: shortlist[pick.number - 1], reason: pick.reason))
        }
        for (index, candidate) in shortlist.enumerated() where picks.count < count && !taken.contains(index) {
            picks.append(Pick(kind: .different, candidate: candidate, reason: statedReason(candidate, history: history, persona: persona)))
        }
        let intro = generated?.intro.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        return Reply(intro: intro.isEmpty ? persona.greeting : intro, picks: picks)
    }

    /// A genre the candidate shares with a book played, or that it is a change of author.
    static func statedReason(_ candidate: Candidate, history: [AudiobookModel], persona: Persona) -> String {
        for book in history {
            let genres = book.hardcover?.genres ?? []
            if let genre = candidate.genres.first(where: { genre in genres.contains { $0.caseInsensitiveCompare(genre) == .orderedSame } }) {
                return persona.sharedGenre(genre, with: book.title ?? AudiobookModel.unknownTitle)
            }
        }
        return persona.changeOfAuthor
    }

    /// Unstarted books by none of the history's authors and in none of its series, a series
    /// entered only at its first volume, those
    /// sharing its genres first, the rest shuffled so asking again gives other picks. Fewer
    /// than `atLeast` and the history's authors are let back in, after the others.
    static func differentShortlist(
        books: [AudiobookModel],
        collections: [CollectionModel],
        server: [AudiobookShelfAPI.Item],
        excluding excluded: Set<String>,
        atLeast: Int = 0
    ) -> [Candidate] {
        let history = history(books)
        let started = books.filter(isStarted)
        let authors = Set(history.compactMap { $0.author?.lowercased() })
        let titles = Set(started.compactMap { $0.title.map(normalizedTitle) })
        let genres = Set(history.flatMap { $0.hardcover?.genres ?? [] }.map { $0.lowercased() })
        let startedIDs = Set(started.map(\.id))
        let series = seriesCollections(collections)
        let listenedSeries = Set(series.filter { $0.bookIDs.contains(where: startedIDs.contains) }.map { $0.name.lowercased() })
        let seriesOf = Dictionary(series.flatMap { collection in collection.bookIDs.map { ($0, collection.name) } }) { first, _ in first }

        let candidates = books.filter { !isStarted($0) }.map { Candidate($0, series: seriesOf[$0.id]) }
            + server.map(Candidate.init)
        let unstarted = candidates.filter { candidate in
            let names = candidate.series.map(seriesNames) ?? []
            return !excluded.contains(candidate.id)
                && !titles.contains(normalizedTitle(candidate.title))
                && listenedSeries.isDisjoint(with: names)
                // An unknown place in a series counts as midway.
                && (names.isEmpty || (candidate.position ?? 2) <= 1)
        }
        func shared(_ candidate: Candidate) -> Int {
            candidate.genres.filter { genres.contains($0.lowercased()) }.count
        }
        func ranked(_ candidates: [Candidate]) -> [Candidate] { candidates.shuffled().sorted { shared($0) > shared($1) } }
        let byOthers = unstarted.filter { !authors.contains($0.author?.lowercased() ?? "") }
        let shortlist = byOthers.count >= atLeast
            ? ranked(byOthers)
            : ranked(byOthers) + ranked(unstarted.filter { authors.contains($0.author?.lowercased() ?? "") })
        return Array(shortlist.prefix(shortlistSize))
    }
}
