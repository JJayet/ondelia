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

        let characters = try await characters(of: catalogue?.book)
        let ids = [catalogue?.author, catalogue?.book?.id].compactMap { $0 } + narrators.flatMap(\.ids) + characters
        let facts = try await facts(about: ids.unique) { WikiQueries.facts(ofThings: $0, language: query.language) }
        let things = ids.unique.map { id in WikiThing(id: id, facts: facts.filter { $0["item"] == id }) }

        var tidbits = Tidbits()
        let author = things.first { $0.id == catalogue?.author }
        tidbits.author = author.map { person($0) }
        tidbits.works = catalogue.map(works) ?? []
        tidbits.characters = try await self.characters(characters.compactMap { id in things.first { $0.id == id } }, of: catalogue)
        tidbits.narrators = narrators.compactMap { narrator in
            Self.narrator(among: things.filter { narrator.ids.contains($0.id) }).map { person($0, called: narrator.name) }
        }
        await report(tidbits)

        guard let mind else { return tidbits }
        try await write(&tidbits, with: mind, book: catalogue?.book, articles: things.first { $0.id == catalogue?.book?.id }, report)
        tidbits.isWritten = true
        return tidbits
    }

    /// What `query` asks about `ids`, in as many requests as it takes.
    private func facts(about ids: [String], _ query: ([String]) -> String) async throws -> [WikiAPI.Fact] {
        var facts: [WikiAPI.Fact] = []
        for start in stride(from: 0, to: ids.count, by: WikiQueries.atOnce) {
            facts += try await WikiAPI.facts(query(Array(ids[start..<min(start + WikiQueries.atOnce, ids.count)])))
        }
        return facts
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

    /// Who of those with the name read the book: the one narrator, else the one actor. A namesake who plays
    /// football did not, and of two actors there is no telling which.
    static func narrator(among namesakes: [WikiThing]) -> WikiThing? {
        let people = namesakes.filter { $0.has([WikiQueries.Kind.human]) }
        let narrators = people.filter { $0.has(WikiQueries.Kind.narrators, as: "occupation") }
        let found = narrators.isEmpty ? people.filter { $0.has(WikiQueries.Kind.voices, as: "occupation") } : narrators
        return found.count == 1 ? found[0] : nil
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
        let list = try await WikiAPI.facts(WikiQueries.works(of: authors.flatMap(\.ids).unique))
        let facts = try await facts(about: list.map { $0["item"] }.unique) {
            WikiQueries.facts(ofWorks: $0, language: query.language)
        }
        let works = WikiThing.all(on: list, of: "author", knowing: facts)
            .filter { !$0.has(WikiQueries.Kind.lists.union(WikiQueries.Kind.editions)) }
        return Self.catalogue(in: works, titles: query.titles, others: query.others)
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
    private func works(_ catalogue: Catalogue) -> [Tidbits.Work] { books(catalogue, limit: 24) { _ in true } }

    /// The best known of the author's other books that `isWanted`, by year. One of the same name is the same
    /// book, there twice.
    private func books(_ catalogue: Catalogue, limit: Int, _ isWanted: (WikiThing) -> Bool) -> [Tidbits.Work] {
        let others = WikiQueries.Kind.bookSeries.union(WikiQueries.Kind.shortWorks)
        var names = Set((catalogue.book?.names ?? []).map { TitleKey($0).words })
        return catalogue.works
            .filter { $0.id != catalogue.book?.id && $0.has(WikiQueries.Kind.books) && !$0.has(others) && isWanted($0) }
            .compactMap(work)
            .filter { names.insert(TitleKey($0.title).words).inserted }
            .prefix(limit)
            .sorted { ($0.year ?? .max, $0.title) < ($1.year ?? .max, $1.title) }
    }

    private func work(_ thing: WikiThing) -> Tidbits.Work? {
        // Known by nothing but its title in some other language, it is a translation, most often of a book
        // that is there already.
        guard let title = thing.text("label", in: languages) ?? thing.text("original", in: languages) else { return nil }
        return Tidbits.Work(id: thing.id, title: title, year: thing.year("date"), names: thing.names)
    }

    // MARK: - Characters

    /// The numbers of those in the book, the best known first.
    private func characters(of book: WikiThing?) async throws -> [String] {
        guard let book, !book.values("character").isEmpty else { return [] }
        return try await WikiAPI.facts(WikiQueries.characters(of: book.id)).map { $0["item"] }
    }

    /// The first two of `things` with an article of their own, and what they are in besides this book. Real
    /// people a novel borrows have articles about something else.
    private func characters(_ things: [WikiThing], of catalogue: Catalogue?) async throws -> [Tidbits.Character] {
        let known = things.filter { !$0.has([WikiQueries.Kind.human]) && !$0.articles(in: languages).isEmpty }.prefix(2)
        guard !known.isEmpty else { return [] }
        let list = try await WikiAPI.facts(WikiQueries.roles(of: known.map(\.id)))
        let facts = try await facts(about: list.map { $0["item"] }.unique) {
            WikiQueries.facts(ofRoles: $0, characters: known.map(\.id), language: query.language)
        }
        let roles = WikiThing.all(on: list, of: "character", knowing: facts).filter { !$0.has(WikiQueries.Kind.partsAndSets) }
        return known.compactMap { thing in
            guard let article = thing.articles(in: languages).first, let name = thing.text("label", in: languages) else { return nil }
            var character = Tidbits.Character(id: thing.id, name: name, creator: thing.text("creator", in: languages), article: article)
            let onScreen = roles.filter { $0.owner == thing.id }
            character.onScreenSince = onScreen.compactMap { $0.year("date") }.min()
            character.roles = onScreen.compactMap(role).prefix(5).sorted { $0.year < $1.year }
            character.returns = catalogue.map { books($0, limit: 12) { $0.has([thing.id], as: "character") } } ?? []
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
            _ topic: TidbitTopic, in articles: [Tidbits.Article], isCharacter: Bool = false, enough: Int = 1, knowing names: [String] = [],
            _ sentences: (WikiArticle) -> [String]
        ) async throws -> [Tidbits.Line] {
            var lines: [Tidbits.Line] = []
            // The article in the listener's language, then the English one, which often says more.
            for article in articles where lines.count < enough {
                guard let text = try await WikiAPI.text(of: article) else { continue }
                let sentences = sentences(WikiArticle(text, isCharacter: isCharacter))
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
                .name(of: character.name), in: [character.article], isCharacter: true, knowing: [character.name]
            ) { $0.aboutTheName }
            let author = tidbits.author?.name ?? ""
            tidbits.characters[index].past = try await read(
                .past(of: character.name), in: [character.article], isCharacter: true, knowing: [character.name]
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
