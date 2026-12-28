import Foundation
import NetworkSupport

/// "Sign in with ChatGPT", as OpenAI has it for open-source apps: OAuth with PKCE, and no client ID in the
/// source. Each installation registers itself the first time, and asks for one thing, the use of the
/// listener's own plan.
///
/// https://developers.openai.com/siwc/token-sharing-open-source/sign-in
enum ChatGPTAuth {
    static let issuer = "https://auth.openai.com"
    static let authorizeURL = URL(string: "https://auth.openai.com/api/accounts/authorize")!
    static let tokenURL = URL(string: "https://auth.openai.com/api/accounts/oauth/token")!
    static let discoveryURL = URL(string: "https://auth.openai.com/.well-known/openid-configuration")!
    /// What the tokens are good for.
    static let resource = "https://api.openai.com/v1"
    static let planScope = "chatgpt.tokens.use.direct"
    static let scopes = "openid profile email offline_access resource.invoke \(planScope)"
    /// Stands for the client ID until the first sign-in gives one.
    private static let newClient = "dynamic_agent_client"

    enum Failure: LocalizedError, Equatable {
        case stateMismatch
        case denied(String)
        /// Signed in, without the use of the plan.
        case planNotShared
        /// The refresh token will not work again.
        case expired
        case http(Int)

        var errorDescription: String? {
            switch self {
            case .stateMismatch:
                NSLocalizedString("The sign-in reply did not match this request. Try again.", comment: "Hardcover OAuth state mismatch")
            case .denied(let reason):
                reason
            case .planNotShared:
                NSLocalizedString(
                    "ChatGPT did not let Ondelia use your plan. Sign in again and allow it.",
                    comment: "ChatGPT sign-in failure: signed in, but without sharing the plan"
                )
            case .expired:
                ChatGPTFailure.signedOut.message
            case .http(let code):
                String(format: NSLocalizedString("ChatGPT returned an error (%d).", comment: "ChatGPT sign-in failure, %d is the status code"), code)
            }
        }
    }

    /// How OpenAI knows this installation. It outlives a sign-out, for the next one.
    struct Registration: Codable, Equatable, Sendable {
        var hostID = "urn:uuid:\(UUID().uuidString.lowercased())"
        var clientID: String?
    }

    struct Session: Codable, Equatable, Sendable {
        let clientID: String
        let accessToken: String
        let refreshToken: String
        let expiresAt: Date
    }

    /// One launch of the flow: the page to open, and the secrets that tie the reply to it.
    struct Request: Sendable {
        let url: URL
        let redirectURI: String
        let verifier: String
        let state: String
        let nonce: String
        /// Nil when this sign-in registers the installation.
        let clientID: String?
    }

    // MARK: - Signing in

    /// `port`: where `LoopbackRedirect` listens. OpenAI takes no other address than 127.0.0.1.
    static func makeRequest(for registration: Registration, port: UInt16) -> Request {
        let verifier = PKCE.randomToken()
        let state = PKCE.randomToken()
        let nonce = PKCE.randomToken()
        let redirectURI = "http://127.0.0.1:\(port)\(LoopbackRedirect.path)"
        var items = [
            URLQueryItem(name: "response_type", value: "code"),
            URLQueryItem(name: "client_id", value: registration.clientID ?? newClient),
            URLQueryItem(name: "ext_agent_host_id", value: registration.hostID),
            URLQueryItem(name: "redirect_uri", value: redirectURI),
            URLQueryItem(name: "scope", value: scopes),
            URLQueryItem(name: "resource", value: resource),
            URLQueryItem(name: "state", value: state),
            URLQueryItem(name: "nonce", value: nonce),
            URLQueryItem(name: "code_challenge", value: PKCE.challenge(for: verifier)),
            URLQueryItem(name: "code_challenge_method", value: "S256")
        ]
        // What the consent page and ChatGPT's settings call this app.
        if registration.clientID == nil { items.append(URLQueryItem(name: "agent_name_hint", value: "Ondelia")) }
        return Request(
            url: authorizeURL.appending(queryItems: items), redirectURI: redirectURI,
            verifier: verifier, state: state, nonce: nonce, clientID: registration.clientID
        )
    }

    /// Trades the code of the callback for a session, after checking that it answers `request`.
    static func exchange(callback: URL, for request: Request) async throws -> Session {
        let query = URLComponents(url: callback, resolvingAgainstBaseURL: false)?.queryItems ?? []
        func value(_ name: String) -> String? { query.first { $0.name == name }?.value }

        guard value("state") == request.state else { throw Failure.stateMismatch }
        if let error = value("error") {
            // The listener said no on OpenAI's page.
            if error == "access_denied" { throw CancellationError() }
            throw Failure.denied(value("error_description") ?? error)
        }
        guard let code = value("code") else { throw Failure.denied("missing code") }
        guard let clientID = value("client_id") ?? request.clientID else { throw Failure.denied("missing client_id") }

        let tokens = try await post([
            "grant_type": "authorization_code",
            "client_id": clientID,
            "code": code,
            "code_verifier": request.verifier,
            "redirect_uri": request.redirectURI
        ])
        guard let identity = tokens.idToken, answers(identity, clientID: clientID, nonce: request.nonce) else {
            throw Failure.stateMismatch
        }
        return try tokens.session(clientID: clientID)
    }

    /// Whether an ID token was made for this sign-in. Its signature is not looked at: it came straight from
    /// OpenAI over TLS, which the standard takes for proof (OpenID Connect Core, 3.1.3.7).
    static func answers(_ idToken: String, clientID: String, nonce: String, now: Date = .now) -> Bool {
        /// One name, or a list of them.
        struct Audience: Decodable {
            let names: [String]

            init(from decoder: any Decoder) throws {
                let container = try decoder.singleValueContainer()
                names = if let name = try? container.decode(String.self) { [name] } else { try container.decode([String].self) }
            }
        }
        struct Claims: Decodable {
            let iss: String
            let sub: String
            let aud: Audience
            let exp: Double
            let nonce: String?
        }
        let parts = idToken.split(separator: ".", omittingEmptySubsequences: false)
        guard parts.count == 3 else { return false }
        var payload = parts[1].replacingOccurrences(of: "-", with: "+").replacingOccurrences(of: "_", with: "/")
        payload += String(repeating: "=", count: (4 - payload.count % 4) % 4)
        guard let data = Data(base64Encoded: payload), let claims = try? JSONDecoder().decode(Claims.self, from: data) else {
            return false
        }
        return claims.iss == issuer && claims.aud.names.contains(clientID) && claims.nonce == nonce
            && !claims.sub.isEmpty && claims.exp > now.timeIntervalSince1970
    }

    // MARK: - Later

    /// Each refresh token works once: whoever calls keeps the new session before doing anything else.
    static func refresh(_ session: Session) async throws -> Session {
        try await post([
            "grant_type": "refresh_token",
            "client_id": session.clientID,
            "refresh_token": session.refreshToken
        ]).session(clientID: session.clientID)
    }

    /// Ends the session at OpenAI's. False when it did not say so.
    static func revoke(_ session: Session) async -> Bool {
        struct Configuration: Decodable {
            let revocationEndpoint: URL
            enum CodingKeys: String, CodingKey { case revocationEndpoint = "revocation_endpoint" }
        }
        do {
            let (data, _) = try await HTTPSession.current.data(from: discoveryURL)
            let endpoint = try JSONDecoder().decode(Configuration.self, from: data).revocationEndpoint
            // The token goes to nobody else.
            guard endpoint.scheme == "https", endpoint.host() == discoveryURL.host() else { return false }
            let (_, response) = try await HTTPSession.current.data(for: form([
                "token": session.refreshToken, "token_type_hint": "refresh_token", "client_id": session.clientID
            ], to: endpoint))
            return (response as? HTTPURLResponse)?.statusCode == 200
        } catch {
            Log.chatGPT.error("Sign-out not confirmed: \(error.localizedDescription)")
            return false
        }
    }

    // MARK: - Transport

    private struct Tokens: Decodable {
        let accessToken: String
        let refreshToken: String
        let expiresIn: TimeInterval
        /// What was granted, which may be less than what was asked for.
        let scope: String?
        let idToken: String?

        enum CodingKeys: String, CodingKey {
            case accessToken = "access_token"
            case refreshToken = "refresh_token"
            case expiresIn = "expires_in"
            case scope
            case idToken = "id_token"
        }

        func session(clientID: String) throws -> Session {
            if let scope, !scope.split(separator: " ").contains(Substring(planScope)) { throw Failure.planNotShared }
            return Session(
                clientID: clientID, accessToken: accessToken, refreshToken: refreshToken,
                expiresAt: .now.addingTimeInterval(expiresIn)
            )
        }
    }

    /// The answers after which a refresh token is of no more use.
    private static let lost: Set<String> = [
        "invalid_grant", "invalid_refresh_token", "token_expired",
        "refresh_token_expired", "refresh_token_invalidated", "refresh_token_reused"
    ]

    private static func post(_ fields: [String: String]) async throws -> Tokens {
        let (data, response) = try await HTTPSession.current.data(
            for: form(fields.merging(["resource": resource]) { $1 }, to: tokenURL)
        )
        if let status = (response as? HTTPURLResponse)?.statusCode, status != 200 {
            let code = ChatGPTAPI.errorCode(in: data)
            Log.chatGPT.error("Token endpoint returned \(status, privacy: .public): \(code ?? "no code", privacy: .public)")
            throw code.map(lost.contains) == true ? Failure.expired : Failure.http(status)
        }
        return try JSONDecoder().decode(Tokens.self, from: data)
    }

    private static func form(_ fields: [String: String], to url: URL) -> URLRequest {
        var request = URLRequest(url: url, timeoutInterval: 30)
        request.httpMethod = "POST"
        request.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        var components = URLComponents()
        components.queryItems = fields.map { URLQueryItem(name: $0.key, value: $0.value) }
        // `+` is itself in a query and a space in a form.
        request.httpBody = Data((components.percentEncodedQuery ?? "").replacingOccurrences(of: "+", with: "%2B").utf8)
        return request
    }
}
