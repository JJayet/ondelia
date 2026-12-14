import Foundation
import FoundationModels

/// "What next?" in at least three picks: the book to continue and the next volume of a series
/// the listener finished a volume of, when there are such, then something different for every
/// slot left. Said by the `Librarian`, who then takes requests ("something cosier") and picks again.
///
/// The first two are facts the app knows, so it states them itself. The rest is the model's:
/// Apple's on-device model, which knows little about books by itself, picks by number from a
/// shortlist of books the listener can already play, with their blurbs, and speaks in the
/// Librarian's voice. Nothing leaves the device.
@MainActor
enum Recommender {
    struct Pick: Identifiable {
        enum Kind { case resume, nextInSeries, different }

        let kind: Kind
        let candidate: Candidate
        /// Two to four words over the title: "Next in a Series", "Darker".
        let tag: String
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
        mood: Mood = .base,
        ask: Suggestion? = nil,
        earlier: [Exchange] = [],
        rejected: Set<String> = [],
        shown: Set<String> = [],
        useModel: Bool = isModelAvailable
    ) async throws -> Reply {
        guard !history(books).isEmpty else { throw Failure.noHistory }
        // A mood is the listener asking for something else: the facts give way to it.
        let picks = mood == .base && ask == nil
            ? [resume(history(books)), nextInSeries(books: books, collections: collections)].compactMap { $0 }
                .filter { !rejected.contains($0.id) }
            : []
        let different = await different(
            Conversation(mood: mood, ask: ask, already: picks, earlier: earlier, rejected: rejected, shown: shown),
            count: pickCount - picks.count,
            books: books,
            collections: collections,
            server: server,
            useModel: useModel
        )
        return Reply(intro: different.intro, picks: picks + different.picks, suggestions: different.suggestions)
    }

    /// What the model is told besides the books: who it is, what the listener asked, what the
    /// app already picked, and what was said so far.
    struct Conversation {
        var mood: Mood = .base
        /// A suggested answer the listener tapped, as the model wrote it.
        var ask: Suggestion?
        let already: [Pick]
        let earlier: [Exchange]
        var rejected: Set<String> = []
        /// Books suggested earlier this week: still allowed, but after the others.
        var shown: Set<String> = []

        var request: String? { ask?.label ?? mood.request }
    }

    /// The book most recently played and not finished, past a sample.
    static func resume(_ history: [AudiobookModel]) -> Pick? {
        guard let book = history.first(where: { !$0.isFinished }) else { return nil }
        let reason = String(
            format: NSLocalizedString("%d%% listened · %@ left", comment: "Recommendations: why to continue a book"),
            Int(book.currentPosition / max(book.duration, 1) * 100),
            max(book.duration - book.currentPosition, 0).hoursMinutesFormatted
        )
        let tag = NSLocalizedString("Continue", comment: "Recommendations: the book in progress")
        return Pick(kind: .resume, candidate: Candidate(book), tag: tag, reason: reason)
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
            let tag = NSLocalizedString("Next in a Series", comment: "Recommendations: the next volume of a series")
            best = (Pick(kind: .nextInSeries, candidate: next, tag: tag, reason: reason), furthest.lastPlayed)
        }
        return best?.pick
    }

    /// `count` books away from the listener's authors and series, picked by the model. What it
    /// does not fill — out of range, repeated, or no model on this device — the shortlist's
    /// order fills, with a reason and an opening line the Librarian has ready.
    static func different(
        _ conversation: Conversation,
        count: Int,
        books: [AudiobookModel],
        collections: [CollectionModel],
        server: [AudiobookShelfAPI.Item],
        useModel: Bool
    ) async -> Reply {
        let history = Array(history(books).prefix(historySize))
        let excluded = conversation.rejected.union(conversation.already.map(\.id))
        // A book in the Library and on the server is two candidates with one title: one pick.
        var titles = Set(conversation.already.map { normalizedTitle($0.candidate.title) })
        let shortlist = shortlist(
            for: conversation.mood,
            ask: conversation.ask,
            books: books,
            collections: collections,
            server: server,
            excluding: excluded,
            shown: conversation.shown,
            atLeast: count
        )
            .filter { titles.insert(normalizedTitle($0.title)).inserted }
        guard count > 0, !history.isEmpty, !shortlist.isEmpty else { return Reply(intro: Librarian.greeting, picks: []) }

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
            let tag = pick.tag.trimmingCharacters(in: .whitespacesAndNewlines)
            picks.append(Pick(
                kind: .different,
                candidate: shortlist[pick.number - 1],
                tag: tag.isEmpty ? conversation.mood.tag : String(tag.prefix(28)),
                reason: pick.reason
            ))
        }
        for (index, candidate) in shortlist.enumerated() where picks.count < count && !taken.contains(index) {
            picks.append(Pick(kind: .different, candidate: candidate, tag: conversation.mood.tag, reason: statedReason(candidate, history: history)))
        }
        let intro = generated?.intro.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        var seen = Set<String>()
        let suggestions = (generated?.replies ?? []).compactMap { reply -> Suggestion? in
            let label = reply.label.trimmingCharacters(in: .whitespacesAndNewlines.union(.punctuationCharacters))
            guard !label.isEmpty, label.count <= 28, seen.insert(label.lowercased()).inserted else { return nil }
            return Suggestion(label: label, keywords: reply.keywords)
        }
        return Reply(intro: intro.isEmpty ? Librarian.greeting : intro, picks: picks, suggestions: suggestions)
    }

    /// A genre the candidate shares with a book played, or that it is a change of author.
    static func statedReason(_ candidate: Candidate, history: [AudiobookModel]) -> String {
        for book in history {
            let genres = book.hardcover?.genres ?? []
            if let genre = candidate.genres.first(where: { genre in genres.contains { $0.caseInsensitiveCompare(genre) == .orderedSame } }) {
                return Librarian.sharedGenre(genre, with: book.title ?? AudiobookModel.unknownTitle)
            }
        }
        return Librarian.changeOfAuthor
    }

    /// The books the listener could start: unstarted, not turned down, a series entered only at
    /// its first volume and never one already listened to. With what ranking them needs.
    struct Pool {
        let candidates: [Candidate]
        let authors: Set<String>
        let genres: Set<String>

        func shared(_ candidate: Candidate) -> Int {
            candidate.genres.filter { genres.contains($0.lowercased()) }.count
        }

        func byHistoryAuthor(_ candidate: Candidate) -> Bool {
            authors.contains(candidate.author?.lowercased() ?? "")
        }
    }

    static func pool(
        books: [AudiobookModel],
        collections: [CollectionModel],
        server: [AudiobookShelfAPI.Item],
        excluding excluded: Set<String>
    ) -> Pool {
        let history = history(books)
        let started = books.filter(isStarted)
        let titles = Set(started.compactMap { $0.title.map(normalizedTitle) })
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
        return Pool(
            candidates: unstarted,
            authors: Set(history.compactMap { $0.author?.lowercased() }),
            genres: Set(history.flatMap { $0.hardcover?.genres ?? [] }.map { $0.lowercased() })
        )
    }

    /// Best first, loosely: a large library has hundreds of books sharing a genre with the
    /// history, so each gets a random nudge as big as two shared genres, and a book already
    /// suggested this week falls behind. Asking again gives other books.
    static func ranked(_ candidates: [Candidate], score: (Candidate) -> Double, shown: Set<String>) -> [Candidate] {
        let scores = Dictionary(candidates.map { candidate in
            (candidate.id, score(candidate) + Double.random(in: 0..<2) - (shown.contains(candidate.id) ? 3 : 0))
        }) { first, _ in first }
        return candidates.sorted { scores[$0.id] ?? 0 > scores[$1.id] ?? 0 }
    }

    /// Unstarted books by none of the history's authors, those sharing its genres first. Fewer
    /// than `atLeast` and the history's authors are let back in, after the others.
    static func differentShortlist(
        books: [AudiobookModel],
        collections: [CollectionModel],
        server: [AudiobookShelfAPI.Item],
        excluding excluded: Set<String>,
        shown: Set<String> = [],
        atLeast: Int = 0,
        limit: Int = shortlistSize
    ) -> [Candidate] {
        let pool = pool(books: books, collections: collections, server: server, excluding: excluded)
        let score = { (candidate: Candidate) in Double(pool.shared(candidate)) }
        let byOthers = pool.candidates.filter { !pool.byHistoryAuthor($0) }
        let shortlist = byOthers.count >= atLeast
            ? ranked(byOthers, score: score, shown: shown)
            : ranked(byOthers, score: score, shown: shown)
                + ranked(pool.candidates.filter(pool.byHistoryAuthor), score: score, shown: shown)
        return Array(shortlist.prefix(limit))
    }
}
