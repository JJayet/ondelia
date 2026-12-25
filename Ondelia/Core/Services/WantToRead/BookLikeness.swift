import Foundation

/// A book by what names it, whatever holds it: a wanted book, an audiobook, a server's.
struct BookIdentity: Equatable {
    var title: String
    var author: String?
    /// In seconds; 0 when unknown.
    var duration: TimeInterval = 0
    var hardcoverID: Int?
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
        let (left, right) = (TitleKey(wanted.title), TitleKey(found.title))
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

    private static func lastNames(_ authors: String?) -> Set<String> {
        guard let authors else { return [] }
        let names = authors.replacing(/\s(?:and|et)\s/, with: ",").split(whereSeparator: { ",;&/".contains($0) })
        return Set(names.compactMap { TitleKey.words(in: String($0)).last { $0.count > 1 } })
    }

    private static func areClose(_ lhs: TimeInterval, _ rhs: TimeInterval) -> Bool {
        lhs > 0 && rhs > 0 && abs(lhs - rhs) <= 0.15 * max(lhs, rhs)
    }
}

/// A title down to what tells it from another: no brackets, no leading article, and its volume number
/// and its subtitle apart.
struct TitleKey: Equatable {
    let words: [String]
    /// Empty when it only names the series or the kind of book: "Mistborn, Book 1", "A Novel".
    let subtitle: [String]
    let volume: Int?

    init(_ title: String) {
        let folded = Self.folded(title)
        let numbered =
            /\b(?:season|saison|tome|livre|book|volume|vol\.?|part|partie|episode)\s*(?:n[o°]\s*)?(?<number>\d+)/
        // Read before the brackets go: "Dungeon Crawler Carl (Tome 2)".
        volume = folded.firstMatch(of: numbered).flatMap { Int($0.output.number) }
        let text = folded.replacing(/[(\[][^)\]]*[)\]]/, with: " ")
        let separator = text.firstRange(of: /\s?[:–—…]\s/)
        let head = Self.words(in: String(text[..<(separator?.lowerBound ?? text.endIndex)]).replacing(numbered, with: " "))
        let tail = separator.map { String(text[$0.upperBound...]) } ?? ""
        let rest = tail.contains(numbered) ? [] : Self.words(in: tail)

        // "Season 2" is all the title there is, and so is what follows a leading separator.
        var words = head.isEmpty ? Self.words(in: rest.isEmpty ? folded : tail) : head
        subtitle = head.isEmpty || [["a", "novel"], ["roman"], ["unabridged"]].contains(rest) ? [] : rest
        if words.count > 1, ["the", "a", "an", "le", "la", "les", "l", "un", "une"].contains(words[0]) { words.removeFirst() }
        self.words = words
    }

    /// One title is the start of the other, or most of their words are the same.
    func isAlike(_ other: TitleKey) -> Bool {
        let (short, long) = words.count <= other.words.count ? (words, other.words) : (other.words, words)
        if long.starts(with: short) { return true }
        let shared = Set(short).intersection(long).count
        return Double(shared) >= 0.6 * Double(Set(short).union(long).count)
    }

    static func words(in text: String) -> [String] {
        folded(text).split { !$0.isLetter && !$0.isNumber }.map(String.init)
    }

    private static func folded(_ text: String) -> String {
        text.folding(options: [.caseInsensitive, .diacriticInsensitive, .widthInsensitive], locale: nil).lowercased()
    }
}
