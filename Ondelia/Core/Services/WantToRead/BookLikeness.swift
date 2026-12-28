import Foundation
import Synchronization

/// A book by what names it, whatever holds it: a wanted book, an audiobook, a server's.
struct BookIdentity: Equatable {
    var title: String
    var author: String?
    /// In seconds; 0 when unknown.
    var duration: TimeInterval = 0
    var hardcoverID: Int?

    /// "Title, author".
    var line: String { [title, author].compactMap { $0 }.joined(separator: ", ") }
}

/// How surely two names stand for one book.
///
/// Titles come from file tags, servers and Hardcover, which agree on neither subtitles, volume
/// numbers nor language. Being sure takes the same title and the same author; whatever is merely alike
/// is for the listener to say.
enum BookLikeness: Equatable {
    case same
    case maybe(Hint)
    case different

    /// What makes a doubt worth asking about.
    enum Hint: Equatable { case title, length }

    init(_ wanted: BookIdentity, _ found: BookIdentity) {
        if let one = wanted.hardcoverID, one == found.hardcoverID {
            self = .same
            return
        }
        let (left, right) = (TitleKey.of(wanted.title), TitleKey.of(found.title))
        guard !left.words.isEmpty, !right.words.isEmpty else {
            self = .different
            return
        }
        // Volume 2 is never volume 3. A number on one side only is a doubt, unless it is the first.
        if let one = left.volume, let other = right.volume, one != other {
            self = .different
            return
        }
        let sameVolume = (left.volume ?? 1) == (right.volume ?? 1)
        let sameLength = Self.areClose(wanted.duration, found.duration)
        // "Red Rising: Golden Son" is not "Red Rising".
        let sameSubtitle = left.subtitle == right.subtitle || sameLength

        switch (Self.sameAuthor(wanted.author, found.author), left.words == right.words) {
        case (false?, _): self = .different
        case (true?, true): self = sameVolume && sameSubtitle ? .same : .maybe(.title)
        case (nil, true): self = .maybe(.title)
        case (nil, false): self = .different
        case (true?, false):
            if left.isAlike(right) {
                self = .maybe(.title)
            } else if sameLength {
                // A translation shares nothing but its author and about its length.
                self = .maybe(.length)
            } else {
                self = .different
            }
        }
    }

    /// Nil when either is unknown. By last names: "J. R. R. Tolkien" and "Tolkien, J.R.R." are one.
    static func sameAuthor(_ lhs: String?, _ rhs: String?) -> Bool? {
        let (left, right) = (lastNames(lhs), lastNames(rhs))
        guard !left.isEmpty, !right.isEmpty else { return nil }
        return !left.isDisjoint(with: right)
    }

    fileprivate static func lastNames(_ authors: String?) -> Set<String> {
        guard let authors else { return [] }
        return knownNames.value(for: authors) {
            let names = authors.split { ",;&/".contains($0) }
                .flatMap { $0.split(whereSeparator: \.isWhitespace).split { $0 == "and" || $0 == "et" } }
            return Set(names.compactMap { TitleKey.words(in: $0.joined(separator: " ")).last { $0.count > 1 } })
        }
    }

    private static let knownNames = Known<Set<String>>()

    private static func areClose(_ lhs: TimeInterval, _ rhs: TimeInterval) -> Bool {
        lhs > 0 && rhs > 0 && abs(lhs - rhs) <= 0.15 * max(lhs, rhs)
    }
}

/// Books to look among without comparing each of them: a book is only ever like another that shares its
/// Hardcover id, its title or an author with it. A thousand wanted books and ten thousand of a server's would
/// make ten million comparisons, on the main thread.
struct BookIndex<Element> {
    private var elements: [Element] = []
    private var byID: [Int: [Int]] = [:]
    private var byTitle: [[String]: [Int]] = [:]
    private var byAuthor: [String: [Int]] = [:]

    init() {}

    init(_ elements: [Element], by identity: (Element) -> BookIdentity) {
        for element in elements { insert(element, as: identity(element)) }
    }

    mutating func insert(_ element: Element, as identity: BookIdentity) {
        let place = elements.count
        elements.append(element)
        if let id = identity.hardcoverID { byID[id, default: []].append(place) }
        byTitle[TitleKey.of(identity.title).words, default: []].append(place)
        for author in BookLikeness.lastNames(identity.author) { byAuthor[author, default: []].append(place) }
    }

    /// Those that may be like `book`, in the order they came in. None of the others is.
    func near(_ book: BookIdentity) -> [Element] {
        var places = Set(byTitle[TitleKey.of(book.title).words] ?? [])
        if let id = book.hardcoverID { places.formUnion(byID[id] ?? []) }
        for author in BookLikeness.lastNames(book.author) { places.formUnion(byAuthor[author] ?? []) }
        return places.sorted().map { elements[$0] }
    }
}

extension BookIndex: Sendable where Element: Sendable {}

/// What a text comes down to, worked out once: the titles and the authors of a library are compared over and
/// over, and folding one costs more than everything done with it.
private final class Known<Value: Sendable>: Sendable {
    private let values = Mutex<[String: Value]>([:])
    /// More than a large library and its servers hold. Past it, everything is worked out again.
    private static var limit: Int { 50_000 }

    func value(for text: String, make: () -> Value) -> Value {
        if let known = values.withLock({ $0[text] }) { return known }
        let value = make()
        values.withLock {
            if $0.count >= Self.limit { $0 = [:] }
            $0[text] = value
        }
        return value
    }
}

/// A title down to what tells it from another: no brackets, no leading article, and its volume number
/// and its subtitle apart.
struct TitleKey: Equatable, Sendable {
    let words: [String]
    /// Empty when it only names the series or the kind of book: "Mistborn, Book 1", "A Novel".
    let subtitle: [String]
    let volume: Int?

    private static let known = Known<TitleKey>()

    /// The same as `init`, kept for the next time.
    static func of(_ title: String) -> TitleKey { known.value(for: title) { TitleKey(title) } }

    init(_ title: String) {
        let folded = Self.folded(title)
        // Most titles have none of what the expressions look for, and those are most of the work.
        let hasNumber = folded.contains(where: \.isNumber)
        // Read before the brackets go: "Dungeon Crawler Carl (Tome 2)".
        volume = hasNumber ? folded.firstMatch(of: Self.numbered).flatMap { Int($0.output.number) } : nil
        let text = folded.contains { "([".contains($0) } ? folded.replacing(Self.brackets, with: " ") : folded
        let separator = text.contains { ":–—…".contains($0) } ? text.firstRange(of: Self.separator) : nil
        let start = String(text[..<(separator?.lowerBound ?? text.endIndex)])
        let head = Self.split(hasNumber ? start.replacing(Self.numbered, with: " ") : start)
        let tail = separator.map { String(text[$0.upperBound...]) } ?? ""
        let rest = hasNumber && tail.contains(Self.numbered) ? [] : Self.split(tail)

        // "Season 2" is all the title there is, and so is what follows a leading separator.
        var words = head.isEmpty ? Self.split(rest.isEmpty ? folded : tail) : head
        subtitle = head.isEmpty || [["a", "novel"], ["roman"], ["unabridged"]].contains(rest) ? [] : rest
        if words.count > 1, ["the", "a", "an", "le", "la", "les", "l", "un", "une"].contains(words[0]) { words.removeFirst() }
        self.words = words
    }

    // Made once: that costs a hundred times what looking does. `Regex` is not `Sendable` for the code some carry;
    // a literal carries none.
    nonisolated(unsafe) private static let numbered =
        /\b(?:season|saison|tome|livre|book|volume|vol\.?|part|partie|episode)\s*(?:n[o°]\s*)?(?<number>\d+)/
    nonisolated(unsafe) private static let brackets = /[(\[][^)\]]*[)\]]/
    nonisolated(unsafe) private static let separator = /\s?[:–—…]\s/

    /// One title is the start of the other, or most of their words are the same.
    func isAlike(_ other: TitleKey) -> Bool {
        let (short, long) = words.count <= other.words.count ? (words, other.words) : (other.words, words)
        if long.starts(with: short) { return true }
        let shared = Set(short).intersection(long).count
        return Double(shared) >= 0.6 * Double(Set(short).union(long).count)
    }

    static func words(in text: String) -> [String] { split(folded(text)) }

    private static func split(_ folded: String) -> [String] {
        folded.split { !$0.isLetter && !$0.isNumber }.map(String.init)
    }

    private static func folded(_ text: String) -> String {
        text.folding(options: [.caseInsensitive, .diacriticInsensitive, .widthInsensitive], locale: nil).lowercased()
    }
}
