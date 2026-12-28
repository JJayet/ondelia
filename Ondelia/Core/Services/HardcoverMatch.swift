import Foundation
import LibraryModels

/// A search result held against the audiobook it may be, and what the two have in common.
struct HardcoverMatch: Identifiable, Equatable {
    let hit: HardcoverAPI.SearchHit
    let sameTitle: Bool
    let sameAuthor: Bool
    let sameLength: Bool

    var id: Int { hit.id }

    /// `lengths`: the seconds of each audiobook edition Hardcover has of the book.
    init(_ hit: HardcoverAPI.SearchHit, title: String, author: String, duration: TimeInterval, lengths: [Int]) {
        self.hit = hit
        sameTitle = Self.folded(hit.title) == Self.folded(title)
        sameAuthor = hit.authorNames.contains { Self.folded($0) == Self.folded(author) }
        // Credits cut or added, and rounding, move a length by a minute or so.
        sameLength = duration > 0 && lengths.contains { abs(Double($0) - duration) <= max(60, duration * 0.01) }
    }

    /// "Same title, same author, same length", nil when nothing matches.
    var reason: String? {
        let parts = [
            sameTitle ? NSLocalizedString("same title", comment: "Hardcover match, in a list: why it was proposed") : nil,
            sameAuthor ? NSLocalizedString("same author", comment: "Hardcover match, in a list: why it was proposed") : nil,
            sameLength ? NSLocalizedString("same length", comment: "Hardcover match, in a list: why it was proposed") : nil
        ].compactMap { $0 }
        guard let first = parts.first else { return nil }
        return ([first.prefix(1).uppercased() + first.dropFirst()] + parts.dropFirst()).joined(separator: ", ")
    }

    /// Those of the audiobook's length first, otherwise in Hardcover's own order.
    static func ranked(_ matches: [HardcoverMatch]) -> [HardcoverMatch] {
        matches.filter(\.sameLength) + matches.filter { !$0.sameLength }
    }

    private static func folded(_ text: String) -> String {
        text.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: nil)
            .components(separatedBy: CharacterSet.alphanumerics.inverted)
            .filter { !$0.isEmpty }
            .joined(separator: " ")
    }
}

extension HardcoverAPI {
    private struct SlugResponse: Decodable {
        let books: [Book]

        struct Book: Decodable {
            let id: Int
            let title: String
            let image: SearchHit.Artwork?
            let contributions: [Contribution]?
        }
        struct Contribution: Decodable { let author: Author? }
        struct Author: Decodable { let name: String }
    }

    private struct LengthsResponse: Decodable {
        let editions: [Edition]

        struct Edition: Decodable {
            let bookID: Int
            let audioSeconds: Int

            enum CodingKeys: String, CodingKey {
                case bookID = "book_id"
                case audioSeconds = "audio_seconds"
            }
        }
    }

    /// "the-final-empire" out of "https://hardcover.app/books/the-final-empire?…".
    static func bookSlug(in text: String) -> String? {
        guard let url = URL(string: text.trimmingCharacters(in: .whitespacesAndNewlines)),
              let host = url.host()?.lowercased(), host == "hardcover.app" || host.hasSuffix(".hardcover.app"),
              let index = url.pathComponents.firstIndex(of: "books"),
              url.pathComponents.indices.contains(index + 1)
        else { return nil }
        return url.pathComponents[index + 1]
    }

    private struct PageResponse: Decodable {
        let books: [Book]
        struct Book: Decodable { let slug: String? }
    }

    /// The book's page on the web.
    static func page(bookID: Int, token: String) async throws -> URL? {
        let response = try await execute(
            query: bookPageQuery, variables: ["id": bookID], token: token, as: PageResponse.self
        )
        guard let slug = response.books.first?.slug else { return nil }
        return URL(string: "https://hardcover.app/books")?.appending(path: slug)
    }

    static func book(slug: String, token: String) async throws -> SearchHit? {
        let response = try await execute(
            query: bookBySlugQuery, variables: ["slug": slug], token: token, as: SlugResponse.self
        )
        return response.books.first.map {
            SearchHit(id: $0.id, title: $0.title, authorNames: ($0.contributions ?? []).compactMap(\.author?.name), image: $0.image)
        }
    }

    /// The lengths of the audiobook editions of each book, by book.
    static func audioLengths(bookIDs: [Int], token: String) async throws -> [Int: [Int]] {
        guard !bookIDs.isEmpty else { return [:] }
        let response = try await execute(
            query: audioLengthsQuery, variables: ["ids": bookIDs], token: token, as: LengthsResponse.self
        )
        return Dictionary(grouping: response.editions, by: \.bookID).mapValues { $0.map(\.audioSeconds) }
    }
}

extension HardcoverService {
    /// Nil when Hardcover has none or cannot be reached.
    func page(ofBook id: Int) async -> URL? {
        guard let token = await validToken() else { return nil }
        do {
            return try await HardcoverAPI.page(bookID: id, token: token)
        } catch {
            Log.hardcover.error("Failed to find a book's page: \(error.localizedDescription)")
            return nil
        }
    }

    /// A book somebody recommended, with its cover and its place on Hardcover. Nil without an account, or
    /// when none there is surely the same.
    static func onHardcover(_ book: WantedBook) async -> WantedBook? {
        guard shared.isLinked else { return nil }
        let hits = try? await shared.search([book.title, book.author].compactMap { $0 }.joined(separator: ", "))
        guard let hit = hits?.first(where: {
            BookLikeness(book.identity, BookIdentity(title: $0.title, author: $0.author)) == .same
        }) else { return nil }
        var book = book
        book.hardcoverID = hit.id
        book.coverURL = hit.artworkURL
        return book
    }

    /// The books `text` finds, those of `audiobook`'s own length first. A link to a book on
    /// Hardcover finds that one.
    func matches(for audiobook: AudiobookModel, searching text: String) async throws -> [HardcoverMatch] {
        guard let token = await validToken() else { throw HardcoverAPI.Failure.http(401) }
        let hits: [HardcoverAPI.SearchHit]
        if let slug = HardcoverAPI.bookSlug(in: text) {
            hits = [try await HardcoverAPI.book(slug: slug, token: token)].compactMap { $0 }
        } else {
            hits = try await search(text)
        }
        var lengths: [Int: [Int]] = [:]
        do {
            lengths = try await HardcoverAPI.audioLengths(bookIDs: hits.map(\.id), token: token)
        } catch {
            // The results are still worth showing, in Hardcover's order.
            Log.hardcover.error("Failed to read audiobook lengths: \(error.localizedDescription)")
        }
        let title = searchTitle(for: audiobook)
        return HardcoverMatch.ranked(hits.map {
            HardcoverMatch(
                $0, title: title, author: audiobook.author ?? "", duration: audiobook.duration, lengths: lengths[$0.id] ?? []
            )
        })
    }
}

/// The audiobooks the listener said not to ask about again. They can still be linked from
/// their own page.
@MainActor
@Observable
final class HardcoverDeclined {
    static let shared = HardcoverDeclined()
    static let key = "hardcover.declinedBooks"

    private var ids: Set<String>
    private let defaults: UserDefaults

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        ids = Set(defaults.stringArray(forKey: Self.key) ?? [])
    }

    func contains(_ audiobook: AudiobookModel) -> Bool { ids.contains(audiobook.id.uuidString) }

    func add(_ audiobook: AudiobookModel) {
        // Read again: another device's may have arrived since.
        ids.formUnion(defaults.stringArray(forKey: Self.key) ?? [])
        ids.insert(audiobook.id.uuidString)
        defaults.set(ids.sorted(), forKey: Self.key)
    }
}
