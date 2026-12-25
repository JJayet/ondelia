import Foundation

/// An audiobook, as looked up: only its names leave the device, never whose it is or how far they are.
struct TidbitQuery: Equatable, Sendable {
    /// What it is called here, and on Hardcover.
    var titles: [String]
    var authors: [String]
    var narrators: [String]
    /// The listener's other audiobooks by its author. They are compared on this device, and not sent.
    var others: [String] = []
    /// The language of the screen: "fr".
    var language: String
}

/// Finds an audiobook on Wikidata, then what Wikipedia says of it and of the people around it.
///
/// It goes through the author: a title alone names many things, a title among what one person wrote names
/// one. When that is not sure, there are no tidbits.
struct TidbitFinder: Sendable {
    let query: TidbitQuery
    /// Without one, only what needs no reading is found.
    var mind: TidbitMind?

    private var languages: [String] { query.language == "en" ? ["en"] : [query.language, "en"] }

    /// `report` is given what is there so far: names first, then the lines as they are written.
    @concurrent
    func find(_ report: @escaping @MainActor @Sendable (Tidbits) -> Void) async throws -> Tidbits {
        async let authorNames = people(query.authors)
        async let narratorNames = people(query.narrators.filter { !query.authors.contains($0) }, isExact: true)
        let (authors, narrators) = try await (authorNames, narratorNames)
        let catalogue = try await catalogue(of: authors)
        guard catalogue != nil || !narrators.isEmpty else { return Tidbits(isWritten: true) }

        let ids = [catalogue?.author, catalogue?.book?.id].compactMap { $0 } + narrators.flatMap(\.ids)
        let things = WikiThing.all(in: try await WikiAPI.facts(
            WikiQueries.things(ids.unique, charactersOf: catalogue?.book?.id, language: query.language)
        ))

        var tidbits = Tidbits()
        let author = things.first { $0.id == catalogue?.author }
        tidbits.author = author.map { person($0) }
        tidbits.works = catalogue.map(works) ?? []
        tidbits.characters = try await characters(among: things, of: catalogue)
        tidbits.narrators = narrators.compactMap { narrator in
            let found = things.filter { narrator.ids.contains($0.id) && Self.canNarrate($0) }
            // Two actors of that name: there is no telling which one it is.
            return found.count == 1 ? person(found[0], called: narrator.name) : nil
        }
        await report(tidbits)

        guard let mind else { return tidbits }
        try await write(&tidbits, with: mind, book: catalogue?.book, articles: things.first { $0.id == catalogue?.book?.id }, report)
        tidbits.isWritten = true
        return tidbits
    }

    // MARK: - Who

    private struct Candidates {
        let name: String
        let ids: [String]
    }

    /// Who the names may be. `isExact` leaves out those only a part of the name fits.
    private func people(_ names: [String], isExact: Bool = false) async throws -> [Candidates] {
        var found: [Candidates] = []
        for name in names.prefix(2) {
            let matches = try await WikiAPI.people(named: name, language: query.language)
            let ids = matches.filter { !isExact || Self.isSame($0.name, name) }.map(\.id).unique
            if !ids.isEmpty { found.append(Candidates(name: name, ids: ids)) }
        }
        return found
    }

    /// "J.R.R. Tolkien" and "J. R. R. Tolkien".
    static func isSame(_ lhs: String, _ rhs: String) -> Bool {
        TitleKey.words(in: lhs).joined() == TitleKey.words(in: rhs).joined()
    }

    /// Actors and voices, by their numbers on Wikidata: a namesake who plays football did not read the book.
    private static func canNarrate(_ thing: WikiThing) -> Bool {
        thing.has([WikiQueries.Kind.human]) && thing.has(WikiQueries.Kind.voices, as: "occupation")
    }

    /// `name` is the one the audiobook gives, when it is known to be them.
    private func person(_ thing: WikiThing, called name: String? = nil) -> Tidbits.Person {
        // "écrivain français (1828-1905)": the dates have a place of their own.
        let about = (thing.text("about", in: [query.language]) ?? "")
            .replacing(/\s*\([^)]*\d{3,}[^)]*\)/, with: "").trimmingCharacters(in: .whitespaces)
        return Tidbits.Person(
            id: thing.id, name: name ?? thing.text("label", in: languages) ?? query.authors.first ?? "",
            about: about.isEmpty ? nil : about.prefix(1).localizedUppercase + about.dropFirst(),
            born: thing.year("born"), died: thing.year("died"), article: thing.articles(in: languages).first
        )
    }

    // MARK: - What they wrote

    /// The author, everything they wrote, and which of it this is.
    struct Catalogue {
        let author: String
        let book: WikiThing?
        let works: [WikiThing]
    }

    private func catalogue(of authors: [Candidates]) async throws -> Catalogue? {
        guard !authors.isEmpty else { return nil }
        let rows = try await WikiAPI.facts(WikiQueries.works(of: authors.flatMap(\.ids).unique, language: query.language))
        return Self.catalogue(in: WikiThing.all(in: rows, of: "author"), titles: query.titles, others: query.others)
    }

    /// `works` are the best known first, so of two with the title the one everybody means is found.
    static func catalogue(in works: [WikiThing], titles: [String], others: [String]) -> Catalogue? {
        func isCalled(_ work: WikiThing, _ titles: [String]) -> Bool {
            titles.contains { title in work.names.contains { isSameTitle(title, $0) } }
        }
        let books = works.filter { !$0.has(WikiQueries.Kind.bookSeries) }
        if let book = books.first(where: { isCalled($0, titles) }) ?? half(of: titles, in: books) {
            return Catalogue(author: book.owner, book: book, works: works.filter { $0.owner == book.owner })
        }
        // The book is not known there. Who its author is takes another of theirs to be sure of.
        guard let other = books.first(where: { isCalled($0, others) }) else { return nil }
        return Catalogue(author: other.owner, book: nil, works: works.filter { $0.owner == other.owner })
    }

    /// "Mistborn - The Final Empire", or the other way round: the half that names one of `works`. When both
    /// do, as in "Red Rising - Golden Son", there is no telling which it is.
    private static func half(of titles: [String], in works: [WikiThing]) -> WikiThing? {
        for title in titles {
            let halves = title.split(separator: /\s[-–—]\s/).map(String.init)
            guard halves.count == 2 else { continue }
            let found = halves.compactMap { half in works.first { $0.names.contains { isSameTitle(half, $0) } } }
            if found.count == 1 { return found[0] }
        }
        return nil
    }

    /// Of one author, so the title is all there is to compare.
    static func isSameTitle(_ title: String, _ name: String) -> Bool {
        if BookLikeness(BookIdentity(title: title, author: "one"), BookIdentity(title: name, author: "one")) == .same { return true }
        // "Mistborn: The Final Empire": the series comes first in many files.
        let key = TitleKey(title)
        return !key.subtitle.isEmpty && TitleKey(key.subtitle.joined(separator: " ")).words == TitleKey(name).words
    }

    /// The author's other books, those everybody knows, by year.
    private func works(_ catalogue: Catalogue) -> [Tidbits.Work] {
        catalogue.works
            .filter { $0.id != catalogue.book?.id && !$0.has(WikiQueries.Kind.bookSeries.union(WikiQueries.Kind.shortWorks)) }
            .compactMap(work)
            .prefix(24)
            .sorted { ($0.year ?? .max, $0.title) < ($1.year ?? .max, $1.title) }
    }

    private func work(_ thing: WikiThing) -> Tidbits.Work? {
        guard let title = thing.text("label", in: languages) ?? thing.values("original").first else { return nil }
        return Tidbits.Work(id: thing.id, title: title, year: thing.year("date"), names: thing.names)
    }

    // MARK: - Characters

    /// The two best known with an article of their own, and what they are in besides this book. Real people
    /// a novel borrows have articles about something else.
    private func characters(among things: [WikiThing], of catalogue: Catalogue?) async throws -> [Tidbits.Character] {
        let known = things.filter { $0.isCharacter && !$0.has([WikiQueries.Kind.human]) && !$0.articles(in: languages).isEmpty }
            .sorted { $0.links > $1.links }
            .prefix(2)
        guard !known.isEmpty else { return [] }
        let roles = WikiThing.all(
            in: try await WikiAPI.facts(WikiQueries.roles(of: known.map(\.id), language: query.language)), of: "character"
        )
        return known.compactMap { thing in
            guard let article = thing.articles(in: languages).first, let name = thing.text("label", in: languages) else { return nil }
            var character = Tidbits.Character(id: thing.id, name: name, creator: thing.text("creator", in: languages), article: article)
            let onScreen = roles.filter { $0.owner == thing.id }
            character.onScreenSince = onScreen.compactMap { $0.year("date") }.min()
            character.roles = onScreen.compactMap(role).prefix(5).sorted { $0.year < $1.year }
            character.returns = catalogue.map { catalogue in
                catalogue.works
                    .filter { $0.id != catalogue.book?.id && $0.has([thing.id], as: "character") && !$0.has(WikiQueries.Kind.bookSeries) }
                    .compactMap(work)
                    .sorted { ($0.year ?? .max) < ($1.year ?? .max) }
            } ?? []
            return character
        }
    }

    private func role(_ thing: WikiThing) -> Tidbits.Character.Role? {
        guard let title = thing.text("label", in: languages), let year = thing.year("date") else { return nil }
        let kind: Tidbits.Character.Role.Kind = thing.has([WikiQueries.Kind.miniseries])
            ? .miniseries : thing.has(WikiQueries.Kind.shows) ? .series : .film
        return .init(id: thing.id, title: title, year: year, kind: kind, actor: thing.text("actor", in: languages))
    }

    // MARK: - What the articles say

    private func write(
        _ tidbits: inout Tidbits, with mind: TidbitMind, book: WikiThing?, articles: WikiThing?,
        _ report: @escaping @MainActor @Sendable (Tidbits) -> Void
    ) async throws {
        let title = query.titles.first ?? ""
        let known = query.titles + query.authors + [tidbits.author?.name].compactMap { $0 }
        func read(
            _ topic: TidbitTopic, in articles: [Tidbits.Article], enough: Int = 1, knowing names: [String] = [],
            _ sentences: (WikiArticle) -> [String]
        ) async throws -> [Tidbits.Line] {
            var lines: [Tidbits.Line] = []
            // The article in the listener's language, then the English one, which often says more.
            for article in articles where lines.count < enough {
                guard let text = try await WikiAPI.text(of: article) else { continue }
                let sentences = sentences(WikiArticle(text))
                guard !sentences.isEmpty else { continue }
                lines += try await mind.lines(on: topic, in: sentences, of: article, screen: query.language, known: known + names)
            }
            return Array(lines.prefix(topic.limit))
        }

        if let articles = articles?.articles(in: languages) {
            tidbits.lines = try await read(.book(title), in: articles, enough: 2) { $0.aroundTheBook }
            await report(tidbits)
        }
        for index in tidbits.characters.indices {
            let character = tidbits.characters[index]
            tidbits.characters[index].nameLines = try await read(
                .name(of: character.name), in: [character.article], knowing: [character.name]
            ) { $0.aboutTheName }
            let author = tidbits.author?.name ?? ""
            tidbits.characters[index].past = try await read(
                .past(of: character.name), in: [character.article], knowing: [character.name]
            ) { $0.aboutTheMaking(by: author) }
            await report(tidbits)
        }
        if let author = tidbits.author, let article = author.article, let book {
            tidbits.author?.lines = try await read(
                .writing(book: title, author: author.name), in: [article], knowing: book.names
            ) { $0.mentioning(book.names) }
            await report(tidbits)
        }
        for index in tidbits.narrators.indices {
            let narrator = tidbits.narrators[index]
            guard let article = narrator.article else { continue }
            tidbits.narrators[index].lines = try await read(
                .person(narrator.name), in: [article], knowing: [narrator.name]
            ) { $0.aboutThePerson }
            await report(tidbits)
        }
    }
}

private extension [String] {
    var unique: [String] { reduce(into: []) { if !$0.contains($1) { $0.append($1) } } }
}
