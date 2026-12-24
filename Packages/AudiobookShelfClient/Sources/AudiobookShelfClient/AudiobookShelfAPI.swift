import Foundation
import NetworkSupport

/// The slice of the AudiobookShelf REST API this app speaks: sign in, list book libraries,
/// page their items, and download one to import. Series, authors and search are in
/// `+Browse`, the decoded types in `+Models`.
///
/// Every call takes the server and token explicitly, so this stays a set of pure requests and
/// `AudiobookShelfService` owns what is stored.
public enum AudiobookShelfAPI {
    /// Where a server sends the listener back to after single sign-on (`+SSO`). A server only
    /// accepts the addresses its administrator listed, which at first is the official app's alone.
    public static let ssoRedirectURI = "ondelia://oauth/audiobookshelf"

    public enum Failure: Error, Equatable {
        case invalidServer
        /// The login itself was refused. Any later 401 is a token the server no longer takes.
        case badCredentials
        /// Single sign-on: the server does not know this app's address.
        case ssoAddressNotAllowed
        /// Single sign-on: the provider or the server turned the listener away.
        case ssoRefused
        case http(Int)
        case unexpectedResponse

        /// The token was refused, renewal included: only signing in again helps.
        public var isUnauthorized: Bool {
            if case .http(401) = self { return true }
            return false
        }
    }

    public static let pageSize = 50

    /// What the reader typed, as a base URL: trimmed, `https://` when no scheme was given, no
    /// trailing slash. A path is kept, for servers behind a reverse proxy at `/audiobookshelf`.
    /// `port`, from the Port field, replaces any port typed in the address; out of range, the
    /// address is rejected.
    public static func serverURL(from input: String, port: Int? = nil) -> URL? {
        var text = input.trimmingCharacters(in: .whitespacesAndNewlines)
        while text.hasSuffix("/") { text.removeLast() }
        guard !text.isEmpty else { return nil }
        if !text.contains("://") { text = "https://" + text }
        guard var parts = URLComponents(string: text), let scheme = parts.scheme?.lowercased(),
              scheme == "http" || scheme == "https", parts.host?.isEmpty == false
        else { return nil }
        if let port {
            guard (1...65535).contains(port) else { return nil }
            parts.port = port
        }
        return parts.url
    }

    /// What a server hands out once it knows who is asking.
    public struct SignIn: Equatable, Sendable {
        /// The permanent token. Servers before 3.0 still send it; 3.0 neither sends nor takes it.
        public let legacyToken: String?
        /// From 2.26 on.
        public let session: AudiobookShelfSession?
        /// Who signed in: with single sign-on only the server knows.
        public var username: String?
    }

    /// Signs in with a username and password. Each call opens a new session on the server.
    public static func signIn(server: URL, username: String, password: String) async throws -> SignIn {
        var request = sessionRequest(server.appending(path: "login"))
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        // Without it the refresh token only comes as a cookie, for the web client.
        request.setValue("true", forHTTPHeaderField: "x-return-tokens")
        request.httpBody = try JSONEncoder().encode(["username": username, "password": password])
        do {
            let (data, response) = try await data(for: request)
            try check(response)
            return try signIn(from: data)
        } catch Failure.http(401) {
            throw Failure.badCredentials
        }
    }

    /// Reads the server's answer to a sign-in, whichever way it was made.
    static func signIn(from data: Data) throws -> SignIn {
        guard let user = try? JSONDecoder().decode(SignInResponse.self, from: data).user else {
            throw Failure.unexpectedResponse
        }
        let token = user.token?.isEmpty == false ? user.token : nil
        guard token != nil || user.session != nil else { throw Failure.unexpectedResponse }
        return SignIn(legacyToken: token, session: user.session, username: user.username)
    }

    /// Trades a session for the next one. Throws `http(401)` when the server ended it.
    static func renew(_ session: AudiobookShelfSession, server: URL) async throws -> AudiobookShelfSession {
        var request = sessionRequest(server.appending(path: "auth/refresh"))
        request.setValue(session.refreshToken, forHTTPHeaderField: "x-refresh-token")
        guard let renewed = try await send(request, as: SignInResponse.self).user.session else {
            throw Failure.unexpectedResponse
        }
        return renewed
    }

    /// Ends a session on the server, so a signed-out device leaves nothing usable behind.
    public static func end(_ session: AudiobookShelfSession, server: URL) async throws {
        var request = sessionRequest(server.appending(path: "logout"))
        request.setValue(session.refreshToken, forHTTPHeaderField: "x-refresh-token")
        let (_, response) = try await data(for: request)
        try check(response)
    }

    private static func sessionRequest(_ url: URL) -> URLRequest {
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.timeoutInterval = 20
        AudiobookShelfHeaders.apply(to: &request)
        return request
    }

    private struct SignInResponse: Decodable {
        struct User: Decodable {
            let username: String?
            let token: String?
            let accessToken: String?
            let refreshToken: String?

            var session: AudiobookShelfSession? {
                guard let accessToken, !accessToken.isEmpty, let refreshToken, !refreshToken.isEmpty else { return nil }
                return AudiobookShelfSession(accessToken: accessToken, refreshToken: refreshToken)
            }
        }
        let user: User
    }

    /// Book libraries only: podcast libraries hold episodes, which this app does not import.
    public static func libraries(server: URL, token: String) async throws -> [Library] {
        struct Response: Decodable { let libraries: [Library] }
        let request = authorized(server.appending(path: "api/libraries"), token: token)
        return try await send(request, as: Response.self).libraries.filter { $0.mediaType == "book" }
    }

    /// `collapseSeries` folds each series into one entry, carrying `collapsedSeries`, the way
    /// the AudiobookShelf web client shows a big library.
    static func itemsURL(
        server: URL,
        library: String,
        page: Int,
        collapseSeries: Bool = false,
        limit: Int = pageSize
    ) -> URL {
        var query = [
            URLQueryItem(name: "limit", value: String(limit)),
            URLQueryItem(name: "page", value: String(page)),
            URLQueryItem(name: "sort", value: "media.metadata.title"),
            URLQueryItem(name: "minified", value: "1")
        ]
        if collapseSeries { query.append(URLQueryItem(name: "collapseseries", value: "1")) }
        return server.appending(path: "api/libraries/\(library)/items").appending(queryItems: query)
    }

    /// One page of a library, sorted by title, plus the total number of entries.
    public static func items(
        server: URL,
        token: String,
        library: String,
        page: Int,
        collapseSeries: Bool = false,
        limit: Int = pageSize
    ) async throws -> (items: [Item], total: Int) {
        struct Response: Decodable {
            let results: [Item]
            let total: Int
        }
        let url = itemsURL(server: server, library: library, page: page, collapseSeries: collapseSeries, limit: limit)
        let response = try await send(authorized(url, token: token), as: Response.self)
        return (response.results, response.total)
    }

    /// Every book of a library, series unfolded, fetched a few hundred at a time.
    public static func allItems(server: URL, token: String, library: String) async throws -> [Item] {
        var all: [Item] = []
        var page = 0
        while true {
            let (items, total) = try await self.items(server: server, token: token, library: library, page: page, limit: 500)
            all += items
            guard !items.isEmpty, all.count < total else { return all }
            page += 1
        }
    }

    public static func coverRequest(server: URL, token: String, item: String, width: Int = 300) -> URLRequest {
        authorized(
            server.appending(path: "api/items/\(item)/cover")
                .appending(queryItems: [URLQueryItem(name: "width", value: String(width))]),
            token: token
        )
    }

    public static func downloadRequest(server: URL, token: String, item: String) -> URLRequest {
        var request = authorized(server.appending(path: "api/items/\(item)/download"), token: token)
        // A big book streams for longer than any single-request timeout; the background session
        // still gives up after its own resource timeout.
        request.timeoutInterval = 60
        return request
    }

    // MARK: - Plumbing

    static func authorized(_ url: URL, token: String) -> URLRequest {
        var request = URLRequest(url: url)
        // Header, not `?token=`: a token in the URL ends up in proxy and server access logs.
        setBearerToken(token, on: &request)
        request.timeoutInterval = 20
        AudiobookShelfHeaders.apply(to: &request)
        return request
    }

    public static func check(_ response: URLResponse) throws {
        guard let http = response as? HTTPURLResponse else { throw Failure.unexpectedResponse }
        guard (200...299).contains(http.statusCode) else { throw Failure.http(http.statusCode) }
    }

    /// Every request goes through here: a token that ran out is replaced, and a request the
    /// server refused for it is sent once more with the new one. A refused request was not
    /// carried out, so sending it again is safe whatever it does.
    public static func data(for request: URLRequest) async throws -> (Data, URLResponse) {
        let authenticator = AudiobookShelfAuthenticator.shared
        var request = request
        guard var token = bearerToken(of: request) else {
            return try await HTTPSession.current.data(for: request)
        }
        token = await authenticator.usable(token)
        setBearerToken(token, on: &request)
        let answer = try await HTTPSession.current.data(for: request)
        guard (answer.1 as? HTTPURLResponse)?.statusCode == 401,
              let renewed = try await authenticator.replacement(for: token) else { return answer }
        setBearerToken(renewed, on: &request)
        return try await HTTPSession.current.data(for: request)
    }

    private static func bearerToken(of request: URLRequest) -> String? {
        guard let value = request.value(forHTTPHeaderField: "Authorization"), value.hasPrefix("Bearer ") else { return nil }
        return String(value.dropFirst("Bearer ".count))
    }

    private static func setBearerToken(_ token: String, on request: inout URLRequest) {
        request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
    }

    /// Concurrent by name: a large library takes long enough to decode to freeze a screen.
    @concurrent
    static func send<T: Decodable & Sendable>(_ request: URLRequest, as type: T.Type) async throws -> T {
        let (data, response) = try await Self.data(for: request)
        try check(response)
        do {
            return try JSONDecoder().decode(T.self, from: data)
        } catch {
            throw Failure.unexpectedResponse
        }
    }
}
