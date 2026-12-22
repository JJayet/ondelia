import Foundation

/// The slice of Hardcover's GraphQL API this app speaks: search for a book, put one on the
/// reader's shelf, take it off again.
///
/// No GraphQL client library and no `AnyCodable`: the three requests below only ever send
/// strings and ints, so `JSONSerialization` builds the body in one line.
enum HardcoverAPI {
    static let endpoint = URL(string: "https://api.hardcover.app/v1/graphql")!

    enum Failure: LocalizedError {
        case http(Int)
        case graphQL(String)
        case noData
        /// `search.results` came back null with no error attached: Hardcover's search backend
        /// is down, which has happened; nothing the reader can fix.
        case searchUnavailable

        var errorDescription: String? {
            switch self {
            case .http(401), .http(403):
                return NSLocalizedString(
                    "Hardcover rejected the sign-in. Sign in again in Settings.",
                    comment: "Hardcover authentication failure"
                )
            case .http(let code):
                return String(
                    format: NSLocalizedString(
                        "Hardcover returned an error (%d).",
                        comment: "Hardcover HTTP failure, %d is the status code"
                    ),
                    code
                )
            case .graphQL(let message):
                return message
            case .noData:
                return NSLocalizedString(
                    "Hardcover returned no results.",
                    comment: "Hardcover empty response"
                )
            case .searchUnavailable:
                return NSLocalizedString(
                    "Hardcover search is unavailable right now. Try again later.",
                    comment: "Hardcover search backend down"
                )
            }
        }
    }

    static func execute<T: Decodable>(
        query: String,
        variables: [String: Any],
        token: String,
        as type: T.Type
    ) async throws -> T {
        var request = URLRequest(url: endpoint)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        // Tokens are handed out as a bare JWT on the Hardcover site, but the header wants the
        // scheme, so accept either spelling rather than making the reader get it right.
        request.setValue(
            token.lowercased().hasPrefix("bearer ") ? token : "Bearer \(token)",
            forHTTPHeaderField: "Authorization"
        )
        request.httpBody = try JSONSerialization.data(
            withJSONObject: ["query": query, "variables": variables]
        )

        let (data, response) = try await HTTPSession.current.data(for: request)
        if let http = response as? HTTPURLResponse, !(200...299).contains(http.statusCode) {
            Log.hardcover.error("GraphQL returned \(http.statusCode, privacy: .public): \(String(decoding: data.prefix(500), as: UTF8.self), privacy: .public)")
            // A 401/403 body says why — an expired token, or the scope the query is missing —
            // which is worth more on screen than the bare status code.
            if let rejection = try? JSONDecoder().decode(Rejection.self, from: data),
               let reason = rejection.errorDescription ?? rejection.error {
                let scope = rejection.scope.map { " (\($0))" } ?? ""
                throw Failure.graphQL(reason + scope)
            }
            throw Failure.http(http.statusCode)
        }

        let envelope: Envelope<T>
        do {
            envelope = try JSONDecoder().decode(Envelope<T>.self, from: data)
        } catch {
            // Catalogue data, not the reader's: the body is safe to log, and it is the only way
            // to see which key Hardcover renamed.
            Log.hardcover.error("Could not decode \(String(describing: T.self), privacy: .public): \(String(describing: error), privacy: .public)\nBody: \(String(decoding: data.prefix(1500), as: UTF8.self), privacy: .public)")
            throw error
        }
        if let message = envelope.errors?.first?.message {
            throw Failure.graphQL(message)
        }
        guard let payload = envelope.data else { throw Failure.noData }
        return payload
    }

    /// `{ error, error_description, scope }` — what Hardcover sends with a 401 or 403.
    private struct Rejection: Decodable {
        let error: String?
        let errorDescription: String?
        let scope: String?

        enum CodingKeys: String, CodingKey {
            case error, scope
            case errorDescription = "error_description"
        }
    }

    private struct Envelope<T: Decodable>: Decodable {
        let data: T?
        let errors: [GraphQLError]?

        struct GraphQLError: Decodable {
            let message: String
        }
    }
}

// MARK: - Requests

extension HardcoverAPI {
    static func search(_ query: String, perPage: Int, token: String) async throws -> [SearchHit] {
        let document = searchBooksQuery
        let response = try await execute(
            query: document,
            variables: ["query": query, "per_page": perPage],
            token: token,
            as: SearchResponse.self
        )
        guard let results = response.search.results else {
            Log.hardcover.error("Search returned results=null with no errors")
            throw Failure.searchUnavailable
        }
        return results.hits.map(\.document)
    }

    /// Adds the book to the reader's shelf at `status`, returning the shelf row's id.
    static func setStatus(bookID: Int, status: HardcoverLink.Status, token: String) async throws -> Int {
        let document = insertUserBookMutation
        let response = try await execute(
            query: document,
            variables: ["book_id": bookID, "status_id": status.rawValue],
            token: token,
            as: InsertUserBookResponse.self
        )
        return response.insertUserBook.id
    }

    /// Every series a book belongs to — empty when Hardcover has it as a standalone. A book can
    /// sit in several (a shared universe, an omnibus); the one Hardcover features comes first,
    /// compilations last.
    ///
    /// Search does not carry series, so this is a second request — made once per link, not per
    /// library read: the answer is stored on the link.
    static func seriesOptions(bookID: Int, token: String) async throws -> [SeriesRef] {
        let document = bookSeriesQuery
        let response = try await execute(
            query: document,
            variables: ["id": bookID],
            token: token,
            as: BookSeriesResponse.self
        )
        return (response.books.first?.bookSeries ?? []).map {
            SeriesRef(id: $0.series.id, name: $0.series.name, position: $0.position)
        }
    }

    /// What Hardcover knows about one book: its description, and the tags readers have put on
    /// it — genres, moods, content warnings.
    static func details(bookID: Int, token: String) async throws -> BookDetails? {
        let document = bookDetailsQuery
        let response = try await execute(
            query: document,
            variables: ["id": bookID],
            token: token,
            as: BookDetailsResponse.self
        )
        guard let book = response.books.first else { return nil }
        return BookDetails(
            summary: book.description?.trimmingCharacters(in: .whitespacesAndNewlines),
            genres: book.tags(in: "Genre"),
            moods: book.tags(in: "Mood"),
            contentWarnings: book.tags(in: "Content Warning"),
            releaseDate: book.releaseDate.flatMap(releaseDate(from:))
        )
    }

    /// Hardcover's "YYYY-MM-DD", read as a UTC calendar day so it is the same day everywhere.
    static func releaseDate(from text: String) -> Date? {
        let parts = text.split(separator: "-").compactMap { Int($0) }
        guard parts.count == 3 else { return nil }
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC")!
        return calendar.date(from: DateComponents(year: parts[0], month: parts[1], day: parts[2]))
    }

    /// Every volume of a series, in reading order — including the ones the reader does not own,
    /// which is the whole point: a series card can only say what is missing if it knows the
    /// full list.
    static func seriesVolumes(seriesID: Int, token: String) async throws -> [SeriesVolume] {
        let document = seriesVolumesQuery
        let response = try await execute(
            query: document,
            variables: ["id": seriesID],
            token: token,
            as: SeriesVolumesResponse.self
        )
        return (response.series.first?.bookSeries ?? []).map {
            SeriesVolume(
                bookID: $0.book.id,
                title: $0.book.title,
                position: $0.position,
                artworkURL: $0.book.image?.url.flatMap(URL.init(string:))
            )
        }
    }

    static func removeFromShelf(userBookID: Int, token: String) async throws {
        let document = deleteUserBookMutation
        _ = try await execute(
            query: document,
            variables: ["id": userBookID],
            token: token,
            as: DeleteUserBookResponse.self
        )
    }
}

extension HardcoverLink {
    /// Lives here rather than beside `HardcoverLink`, which the widget target also builds and
    /// which must not drag the networking layer in with it.
    init(_ hit: HardcoverAPI.SearchHit, status: Status = .local) {
        self.init(
            id: hit.id,
            title: hit.title,
            author: hit.author,
            artworkURL: hit.artworkURL,
            status: status
        )
    }
}
