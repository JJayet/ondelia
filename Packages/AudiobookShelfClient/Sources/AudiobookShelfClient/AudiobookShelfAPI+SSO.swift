import Foundation
import NetworkSupport

/// Signing in through the server's identity provider (OpenID Connect).
///
/// The provider's page opens in the system's sign-in sheet. Its answer goes to the server, which
/// sends the listener back here with a code, and trades that code for a session of its own when
/// this app proves it is the one that asked (PKCE, and the cookies of the first request).
extension AudiobookShelfAPI {
    public static let ssoCallbackScheme = "ondelia"

    /// The ways a server lets people in.
    public struct SignInOptions: Equatable, Sendable {
        public var takesPassword = true
        public var takesSSO = false
        /// What the server calls its provider's button, when it says.
        public var ssoTitle: String?

        public init() {}

        init(takesPassword: Bool, takesSSO: Bool, ssoTitle: String?) {
            self.takesPassword = takesPassword
            self.takesSSO = takesSSO
            self.ssoTitle = ssoTitle
        }
    }

    public static func signInOptions(server: URL) async throws -> SignInOptions {
        struct Status: Decodable {
            struct Form: Decodable { let authOpenIDButtonText: String? }
            let authMethods: [String]?
            let authFormData: Form?
        }
        var request = URLRequest(url: server.appending(path: "status"))
        request.timeoutInterval = 10
        AudiobookShelfHeaders.apply(to: &request)
        let status = try await send(request, as: Status.self)
        // A server too old to say takes passwords.
        guard let methods = status.authMethods, !methods.isEmpty else { return SignInOptions() }
        let title = status.authFormData?.authOpenIDButtonText
        return SignInOptions(
            takesPassword: methods.contains("local"),
            takesSSO: methods.contains("openid"),
            ssoTitle: title?.isEmpty == false ? title : nil
        )
    }

    /// One attempt: the page to show, and what ties the answer to it.
    public struct SSORequest: Sendable {
        public let server: URL
        public let page: URL
        public let verifier: String
        public let state: String
        /// The server keeps its half of the attempt in a session, found by these.
        public let cookies: [String: String]
    }

    public static func beginSSO(server: URL) async throws -> SSORequest {
        let verifier = PKCE.randomToken()
        let state = PKCE.randomToken()
        let url = server.appending(path: "auth/openid").appending(queryItems: [
            URLQueryItem(name: "response_type", value: "code"),
            URLQueryItem(name: "client_id", value: "Ondelia"),
            URLQueryItem(name: "redirect_uri", value: ssoRedirectURI),
            URLQueryItem(name: "state", value: state),
            URLQueryItem(name: "code_challenge", value: PKCE.challenge(for: verifier)),
            URLQueryItem(name: "code_challenge_method", value: "S256")
        ])
        let (data, response) = try await dataWithoutRedirect(for: ssoRequest(url))
        if response.statusCode == 400, String(decoding: data, as: UTF8.self).contains("redirect_uri") {
            throw Failure.ssoAddressNotAllowed
        }
        guard (300...399).contains(response.statusCode) else {
            try check(response)
            throw Failure.unexpectedResponse
        }
        // Resolved against the server for a proxy that rewrites the address; anything but a web
        // page has no business in the sign-in sheet.
        guard let page = response.value(forHTTPHeaderField: "Location").flatMap({ URL(string: $0, relativeTo: url) })?.absoluteURL,
              page.scheme == "https" || page.scheme == "http" else { throw Failure.unexpectedResponse }
        let fields = Dictionary(
            response.allHeaderFields.compactMap { name, value in (name as? String).map { ($0, "\(value)") } },
            uniquingKeysWith: { first, _ in first }
        )
        let cookies = HTTPCookie.cookies(withResponseHeaderFields: fields, for: url)
        return SSORequest(
            server: server, page: page, verifier: verifier, state: state,
            cookies: HTTPCookie.requestHeaderFields(with: cookies)
        )
    }

    /// Trades the code the listener came back with for a sign-in.
    public static func finishSSO(_ sso: SSORequest, callback: URL) async throws -> SignIn {
        let query = URLComponents(url: callback, resolvingAgainstBaseURL: false)?.queryItems ?? []
        func value(_ name: String) -> String? { query.first { $0.name == name }?.value }
        // The server passes a missing code on as the word JavaScript has for it.
        guard value("state") == sso.state, let code = value("code"), !code.isEmpty, code != "undefined" else {
            throw Failure.ssoRefused
        }
        var request = ssoRequest(sso.server.appending(path: "auth/openid/callback").appending(queryItems: [
            URLQueryItem(name: "state", value: sso.state),
            URLQueryItem(name: "code", value: code),
            URLQueryItem(name: "code_verifier", value: sso.verifier)
        ]))
        for (name, value) in sso.cookies { request.setValue(value, forHTTPHeaderField: name) }
        let (data, response) = try await dataWithoutRedirect(for: request)
        // A refusal sends browsers back to the login page.
        guard !(300...499).contains(response.statusCode) else { throw Failure.ssoRefused }
        try check(response)
        return try signIn(from: data)
    }

    private static func ssoRequest(_ url: URL) -> URLRequest {
        var request = URLRequest(url: url)
        request.timeoutInterval = 20
        AudiobookShelfHeaders.apply(to: &request)
        return request
    }

    /// The answer itself rather than what it points to: the provider's page is for the sheet.
    private static func dataWithoutRedirect(for request: URLRequest) async throws -> (Data, HTTPURLResponse) {
        let (data, response) = try await HTTPSession.current.data(for: request, delegate: RedirectRefuser())
        guard let http = response as? HTTPURLResponse else { throw Failure.unexpectedResponse }
        return (data, http)
    }

    private final class RedirectRefuser: NSObject, URLSessionTaskDelegate, Sendable {
        func urlSession(
            _ session: URLSession,
            task: URLSessionTask,
            willPerformHTTPRedirection response: HTTPURLResponse,
            newRequest request: URLRequest,
            completionHandler: @escaping @Sendable (URLRequest?) -> Void
        ) {
            completionHandler(nil)
        }
    }
}
