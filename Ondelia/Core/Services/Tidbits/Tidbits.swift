import Foundation

/// What was found around an audiobook: true things from Wikipedia and from the pages the listener's ChatGPT
/// opened, and the people it names. Kept on this device only.
struct Tidbits: Codable, Equatable, Sendable {
    /// The article a line comes from.
    struct Article: Codable, Hashable, Sendable {
        let language: String
        let title: String

        var url: URL? {
            var components = URLComponents()
            components.scheme = "https"
            components.host = "\(language).wikipedia.org"
            components.path = "/wiki/" + title.replacing(" ", with: "_")
            return components.url
        }
    }

    enum Writer: String, Codable, Sendable { case device, chatGPT }

    /// Where a line can be checked. Nothing is told without one.
    enum Source: Codable, Hashable, Sendable {
        case article(Article)
        /// A page of the web, found by the listener's ChatGPT.
        case page(URL)

        var url: URL? {
            switch self {
            case .article(let article): article.url
            case .page(let url): url
            }
        }
    }

    /// One true thing, short enough to be read at a glance.
    struct Line: Codable, Hashable, Sendable {
        let text: String
        let source: Source
        /// Who put it in the listener's language; nil when the article already was.
        var translator: Writer?

        var isFromWikipedia: Bool { if case .article = source { true } else { false } }
    }

    /// A book of the author's, or one the narrator reads.
    struct Work: Codable, Hashable, Identifiable, Sendable {
        let id: String
        let title: String
        /// Who wrote it, when that goes without saying for nobody: under a narrator.
        var author: String?
        var year: Int?
        /// Its other names, and in other languages: how the listener's audiobooks are recognised.
        var names: [String] = []
    }

    struct Person: Codable, Equatable, Identifiable, Sendable {
        let id: String
        let name: String
        /// "French writer"
        var about: String?
        var born: Int?
        var died: Int?
        var article: Article?
        var lines: [Line] = []
        /// What else a narrator reads, and the page that says so.
        var works: [Work] = []
        var page: URL?
    }

    struct Character: Codable, Equatable, Identifiable, Sendable {
        /// A film or a series the character is in.
        struct Role: Codable, Hashable, Identifiable, Sendable {
            enum Kind: String, Codable, Sendable { case film, series, miniseries }

            let id: String
            let title: String
            let year: Int
            var kind = Kind.film
            var actor: String?
        }

        let id: String
        let name: String
        /// Who made the character up, which is not always the author of this book.
        var creator: String?
        let article: Article
        /// Where they are on screen, the oldest first.
        var roles: [Role] = []
        /// The year they were first on screen, whether or not that one is among `roles`.
        var onScreenSince: Int?
        /// Where the name comes from.
        var nameLines: [Line] = []
        /// Who they really are, or were meant to be. It gives the story away.
        var past: [Line] = []
        /// The author's other books they are in. Their titles alone can give something away.
        var returns: [Work] = []

        /// Whether something is kept for the end of the book.
        var hasSecrets: Bool { !past.isEmpty || !returns.isEmpty }
    }

    /// About the book, shown one at a time.
    var lines: [Line] = []
    var author: Person?
    /// The author's other books, by year.
    var works: [Work] = []
    var characters: [Character] = []
    var narrators: [Person] = []
    /// Every article was read by someone who could write. Without, only what needs no writing is here.
    var isWritten = false
    /// The listener's ChatGPT looked on the web.
    var isSearched = false

    var isEmpty: Bool { lines.isEmpty && author == nil && characters.isEmpty && narrators.isEmpty }
}
