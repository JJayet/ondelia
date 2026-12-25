import Foundation

/// What was found around an audiobook: true things from Wikipedia, and the people it names. Kept on this
/// device only.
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

    /// One true thing, short enough to be read at a glance.
    struct Line: Codable, Hashable, Sendable {
        let text: String
        let article: Article
        /// Who put it in the listener's language; nil when the article already was.
        var translator: Writer?
    }

    /// A book of the author's.
    struct Work: Codable, Hashable, Identifiable, Sendable {
        let id: String
        let title: String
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

    var isEmpty: Bool { lines.isEmpty && author == nil && characters.isEmpty && narrators.isEmpty }
}
