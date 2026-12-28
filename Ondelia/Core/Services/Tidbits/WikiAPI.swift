import Foundation
import NetworkSupport

/// The slice of Wikipedia and Wikidata the tidbits need: who bears a name, statements about things, and the
/// text of an article. Nothing is sent but names, and the numbers Wikidata gives to things.
enum WikiAPI {
    enum Failure: Error, Equatable {
        case http(Int)
        case unreadable
    }

    /// Someone or something a name stands for.
    struct Match: Equatable, Sendable {
        /// "Q33977"
        let id: String
        /// The name it was found under: a label, or another name it goes by.
        let name: String
    }

    /// One thing known about another: `value` in `language`, when it is text.
    struct Fact: Equatable, Sendable {
        let row: [String: String]
        var language: String?

        subscript(_ name: String) -> String { row[name] ?? "" }
    }

    /// Who `name` may be.
    static func people(named name: String, language: String) async throws -> [Match] {
        struct Response: Decodable {
            struct Found: Decodable {
                struct Name: Decodable { let text: String? }
                let id: String
                let label: String?
                let match: Name?
            }
            let search: [Found]
        }
        let data = try await get("www.wikidata.org", "/w/api.php", [
            "action": "wbsearchentities", "format": "json", "type": "item", "limit": "7",
            "language": language, "uselang": language, "search": name
        ])
        guard let response = try? JSONDecoder().decode(Response.self, from: data) else { throw Failure.unreadable }
        return response.search.map { Match(id: $0.id, name: $0.match?.text ?? $0.label ?? "") }
    }

    /// The answer of Wikidata's query service, one row at a time. A row's things are down to their number.
    static func facts(_ query: String) async throws -> [Fact] {
        struct Response: Decodable {
            struct Value: Decodable {
                let value: String
                let language: String?

                enum CodingKeys: String, CodingKey {
                    case value, language = "xml:lang"
                }
            }
            struct Results: Decodable { let bindings: [[String: Value]] }
            let results: Results
        }
        let data = try await get("query.wikidata.org", "/sparql", ["format": "json", "query": query])
        guard let response = try? JSONDecoder().decode(Response.self, from: data) else { throw Failure.unreadable }
        return response.results.bindings.map { row in
            Fact(
                row: row.mapValues { $0.value.replacing("http://www.wikidata.org/entity/", with: "") },
                language: row["value"]?.language
            )
        }
    }

    /// The article as plain text, its headings as "== Heading ==". Nil when there is none.
    static func text(of article: Tidbits.Article) async throws -> String? {
        struct Response: Decodable {
            struct Page: Decodable { let extract: String? }
            struct Query: Decodable { let pages: [Page] }
            let query: Query?
        }
        let data = try await get("\(article.language).wikipedia.org", "/w/api.php", [
            "action": "query", "format": "json", "formatversion": "2", "prop": "extracts",
            "explaintext": "1", "redirects": "1", "titles": article.title
        ])
        guard let response = try? JSONDecoder().decode(Response.self, from: data) else { throw Failure.unreadable }
        return response.query?.pages.first?.extract
    }

    // MARK: - The request

    /// Wikimedia asks every app to say which one it is, and where to reach who makes it.
    static let agent: String = {
        let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String
        return "Ondelia/\(version ?? "0") (https://github.com/JJayet/ondelia)"
    }()

    private static func get(_ host: String, _ path: String, _ parameters: [String: String]) async throws -> Data {
        var components = URLComponents()
        components.scheme = "https"
        components.host = host
        components.path = path
        components.queryItems = parameters.sorted { $0.key < $1.key }.map { URLQueryItem(name: $0.key, value: $0.value) }
        // A plus is a space to a server, and is left as it is by `URLComponents`.
        components.percentEncodedQuery = components.percentEncodedQuery?.replacing("+", with: "%2B")
        guard let url = components.url else { throw Failure.unreadable }
        var request = URLRequest(url: url, timeoutInterval: 30)
        request.setValue(agent, forHTTPHeaderField: "User-Agent")
        let (data, response) = try await HTTPSession.current.data(for: request)
        guard let status = (response as? HTTPURLResponse)?.statusCode, status == 200 else {
            let status = (response as? HTTPURLResponse)?.statusCode ?? 0
            Log.tidbits.error("\(host, privacy: .public) answered \(status, privacy: .public)")
            throw Failure.http(status)
        }
        return data
    }
}
