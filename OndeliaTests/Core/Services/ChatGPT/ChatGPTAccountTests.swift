import Foundation
@testable import Isora
import Network
import Synchronization
import Testing

/// One at a time: the app only ever speaks to OpenAI's own hosts, so they all share them.
@Suite("ChatGPT: the account", .serialized)
@MainActor
struct ChatGPTAccountTests {
    /// OpenAI, as far as the app speaks to it.
    private final class OpenAI: Sendable {
        struct State: Sendable {
            var issued = 0
            var validToken = ""
            var nonce = ""
            var scope = ChatGPTAuth.scopes
            var isRevoked = false
            /// Turns down whatever is out of the ordinary in a request.
            var isPlain = false
            var refusesSearch = false
            var refusal: StubServer.Answer?
            /// Done before the plan's models are given, off the main thread.
            var beforeModels: (@Sendable () -> Void)?
            var paths: [String] = []
        }

        private let state = Mutex(State())
        private let hosts = Mutex<[StubServer]>([])

        init() {
            hosts.withLock {
                $0 = ["auth.openai.com", "api.openai.com"].map { host in
                    StubServer(host: host) { [weak self] in self?.answer($0) ?? .init(error: .cannotFindHost) }
                }
            }
        }

        func change(_ change: (inout State) -> Void) { state.withLock { change(&$0) } }
        var paths: [String] { state.withLock { $0.paths } }
        var stub: StubServer? { hosts.withLock { $0.first } }

        private func answer(_ request: URLRequest) -> StubServer.Answer {
            let body = Self.body(of: request)
            let path = request.url?.path() ?? ""
            if path == "/v1/models" { state.withLock { $0.beforeModels }?() }
            return state.withLock { state in
                state.paths.append(path)
                switch path {
                case "/api/accounts/oauth/token":
                    if body.contains("grant_type=refresh_token"), state.isRevoked {
                        return .init(status: 400, body: #"{"error": "invalid_grant"}"#)
                    }
                    state.issued += 1
                    state.validToken = "access-\(state.issued)"
                    return .init(body: """
                        {"access_token": "\(state.validToken)", "refresh_token": "refresh-\(state.issued)", "expires_in": 3600,
                         "token_type": "Bearer", "scope": "\(state.scope)", "id_token": "\(idToken(nonce: state.nonce))"}
                        """)
                case "/.well-known/openid-configuration":
                    return .init(body: #"{"revocation_endpoint": "https://auth.openai.com/oauth/revoke"}"#)
                case "/oauth/revoke":
                    return .init()
                default:
                    break
                }
                guard request.value(forHTTPHeaderField: "Authorization") == "Bearer \(state.validToken)" else {
                    return .init(status: 401, body: #"{"error": {"code": "subscription_sharing_invalid_user"}}"#)
                }
                if path == "/v1/models" {
                    return .init(body: """
                        {"models": [{"slug": "internal", "visibility": "hide"}, {"slug": "best", "visibility": "list"}]}
                        """)
                }
                if let refusal = state.refusal { return refusal }
                if state.isPlain && body.contains("reasoning") || state.refusesSearch && body.contains("web_search") {
                    return .init(status: 400, body: #"{"error": {"code": "subscription_sharing_unsupported_capability"}}"#)
                }
                return .init(body: """
                    event: response.output_text.delta
                    data: {"type": "response.output_text.delta", "delta": "Hel"}

                    data: {"type": "response.output_text.delta", "delta": "lo"}

                    data: {"type": "response.completed"}

                    """)
            }
        }

        private static func body(of request: URLRequest) -> String {
            if let body = request.httpBody { return String(decoding: body, as: UTF8.self) }
            guard let stream = request.httpBodyStream else { return "" }
            stream.open()
            defer { stream.close() }
            var body = Data()
            var buffer = [UInt8](repeating: 0, count: 4096)
            while case let count = stream.read(&buffer, maxLength: buffer.count), count > 0 { body.append(contentsOf: buffer[..<count]) }
            return String(decoding: body, as: UTF8.self)
        }
    }

    private final class Drawer {
        var items: [String: String] = [:]
    }

    private let openAI = OpenAI()
    private let drawer = Drawer()
    private let defaults: UserDefaults
    private let question = ChatGPTAPI.Question(instructions: "Be brief.", messages: [.init(role: .user, text: "Hi")])

    init() throws {
        defaults = try #require(UserDefaults(suiteName: "chatgpt-\(UUID().uuidString)"))
    }

    private func account() -> ChatGPTAccount {
        ChatGPTAccount(
            safe: .init(get: { [drawer] in drawer.items[$0] }, set: { [drawer] in drawer.items[$1] = $0 }), defaults: defaults
        )
    }

    private func value(_ name: String, in url: URL) -> String? {
        URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems?.first { $0.name == name }?.value
    }

    /// The listener says yes on the page.
    private func signIn(_ account: ChatGPTAccount, clientID: String? = nil) async throws {
        try await account.signIn { page, scheme in
            openAI.change { [nonce = value("nonce", in: page) ?? ""] in $0.nonce = nonce }
            #expect(value("client_id", in: page) == clientID ?? "dynamic_agent_client")
            #expect((value("agent_name_hint", in: page) == "Ondelia") == (clientID == nil))
            #expect(value("redirect_uri", in: page)?.hasPrefix("http://127.0.0.1:") == true)
            let state = value("state", in: page) ?? ""
            return try #require(URL(string: "\(scheme)://oauth/chatgpt/callback?code=1&client_id=client&state=\(state)"))
        }
    }

    /// Signed in, with a yes for the Librarian.
    private func connect(_ account: ChatGPTAccount) async throws {
        try await signIn(account)
        account.setAnswers(true, for: .librarian)
    }

    @Test("Signing in keeps the session, and uses it for nothing before a yes")
    func signsIn() async throws {
        let account = account()
        try await #require(openAI.stub).run {
            await #expect(throws: ChatGPTFailure.signedOut) { try await account.answer(question, for: .librarian) }
            try await signIn(account)
            #expect(account.isConnected)
            #expect(!account.answers(for: .librarian))
            await #expect(throws: ChatGPTFailure.withdrawn) { try await account.answer(question, for: .librarian) }
            #expect(!openAI.paths.contains("/v1/responses"))

            account.setAnswers(true, for: .librarian)
            await #expect(throws: ChatGPTFailure.withdrawn) { try await account.answer(question, for: .recap) }
            #expect(account.answers(for: .librarian))
            #expect(!account.answers(for: .recap))
            #expect(try await account.answer(question, for: .librarian) == "Hello")

            // The app was closed and opened again.
            let relaunched = self.account()
            #expect(relaunched.answers(for: .librarian))
            #expect(try await relaunched.answer(question, for: .librarian) == "Hello")
        }
    }

    @Test("A token turned down is renewed once, whoever asks at the same time")
    func renewsOnce() async throws {
        let account = account()
        try await #require(openAI.stub).run {
            try await connect(account)
            openAI.change { $0.validToken = "another" }
            let question = question
            async let first = account.answer(question, for: .librarian)
            async let second = account.answer(question, for: .librarian)
            async let third = account.answer(question, for: .librarian)
            #expect(try await [first, second, third] == ["Hello", "Hello", "Hello"])
            #expect(openAI.paths.filter { $0 == "/api/accounts/oauth/token" }.count == 2)
        }
    }

    @Test("A yes taken back while the question is on its way is heard: nothing is sent")
    func withdrawn() async throws {
        let account = account()
        try await #require(openAI.stub).run {
            try await connect(account)
            // It asks for the plan's models first, which leaves time to change one's mind.
            openAI.change {
                $0.beforeModels = {
                    DispatchQueue.main.sync { MainActor.assumeIsolated { account.setAnswers(false, for: .librarian) } }
                }
            }
            await #expect(throws: ChatGPTFailure.withdrawn) { try await account.answer(question, for: .librarian) }
            #expect(openAI.paths.contains("/v1/models"))
            #expect(!openAI.paths.contains("/v1/responses"))
            #expect(account.isConnected)
        }
    }

    @Test("Access taken back at OpenAI's signs out here, and the next sign-in starts without a yes")
    func revoked() async throws {
        let account = account()
        try await #require(openAI.stub).run {
            try await connect(account)
            account.setAnswers(true, for: .recap)
            openAI.change {
                $0.validToken = "none"
                $0.isRevoked = true
            }
            await #expect(throws: ChatGPTFailure.signedOut) { try await account.answer(question, for: .librarian) }
            #expect(!account.isConnected)

            // The app was closed meanwhile.
            let relaunched = self.account()
            openAI.change { $0.isRevoked = false }
            try await signIn(relaunched, clientID: "client")
            #expect(!relaunched.answers(for: .librarian))
            #expect(!relaunched.answers(for: .recap))
        }
    }

    @Test("Signing out ends the session there, forgets it here, and takes every yes back")
    func signsOut() async throws {
        let account = account()
        try await #require(openAI.stub).run {
            try await signIn(account)
            account.setAnswers(true, for: .recap)
            #expect(await account.signOut())
            #expect(!account.isConnected)
            #expect(openAI.paths.last == "/oauth/revoke")
            #expect(!drawer.items.values.contains { $0.contains("refresh-1") })
            // The same installation, the next time.
            try await signIn(account, clientID: "client")
            #expect(!account.answers(for: .recap))
        }
    }

    @Test("A model that takes no extras is asked plainly")
    func fallsBack() async throws {
        let account = account()
        try await #require(openAI.stub).run {
            try await connect(account)
            openAI.change { $0.isPlain = true }
            #expect(try await account.answer(question, for: .librarian) == "Hello")
            let asked = openAI.paths.count
            #expect(try await account.answer(question, for: .librarian) == "Hello")
            #expect(openAI.paths.count == asked + 1)
        }
    }

    @Test("A plan that allows no search says so once, and still answers the rest")
    func search() async throws {
        let account = account()
        var search = question
        search.searches = true
        try await #require(openAI.stub).run {
            try await connect(account)
            // A model that takes no extras may search all the same.
            openAI.change { $0.isPlain = true }
            #expect(try await account.reply(to: search, for: .librarian).text == "Hello")

            openAI.change { $0.refusesSearch = true }
            await #expect(throws: ChatGPTFailure.unsupported) { try await account.reply(to: search, for: .librarian) }
            let asked = openAI.paths.count
            await #expect(throws: ChatGPTFailure.unsupported) { try await account.reply(to: search, for: .librarian) }
            #expect(openAI.paths.count == asked)
            #expect(try await account.answer(question, for: .librarian) == "Hello")
        }
    }

    @Test("The plan has nothing left")
    func limit() async throws {
        let account = account()
        try await #require(openAI.stub).run {
            try await connect(account)
            openAI.change {
                $0.refusal = .init(status: 429, body: #"{"error": {"code": "subscription_sharing_usage_limit_exceeded"}}"#)
            }
            await #expect(throws: ChatGPTFailure.limitReached) { try await account.answer(question, for: .librarian) }
            #expect(account.isConnected)
        }
    }

    @Test("The listener is told once that their plan is in use, whatever they sign into later")
    func welcome() async throws {
        let account = account()
        try await #require(openAI.stub).run {
            #expect(!account.takeWelcome())
            try await signIn(account)
            #expect(account.takeWelcome())
            #expect(!account.takeWelcome())
            #expect(await account.signOut())
            try await signIn(account, clientID: "client")
            #expect(!account.takeWelcome())
        }
    }

    @Test("Signed in without sharing the plan is not signed in")
    func withoutThePlan() async throws {
        let account = account()
        try await #require(openAI.stub).run {
            openAI.change { $0.scope = "openid profile" }
            await #expect(throws: ChatGPTAuth.Failure.planNotShared) { try await signIn(account) }
            #expect(!account.isConnected)
        }
    }

    @Test("The sign-in comes back through this device's own address, and on to the app")
    func loopback() async throws {
        let redirect = LoopbackRedirect()
        defer { redirect.close() }
        let port = try #require(NWEndpoint.Port(rawValue: try await redirect.open()))
        let connection = NWConnection(host: .ipv4(.loopback), port: port, using: .tcp)
        defer { connection.cancel() }
        connection.start(queue: .global())
        connection.send(content: Data("GET /auth/callback?code=1&state=2 HTTP/1.1\r\nHost: 127.0.0.1\r\n\r\n".utf8), completion: .idempotent)
        let reply = await withCheckedContinuation { continuation in
            connection.receive(minimumIncompleteLength: 1, maximumLength: 4096) { data, _, _, _ in
                continuation.resume(returning: String(decoding: data ?? Data(), as: UTF8.self))
            }
        }
        #expect(reply.hasPrefix("HTTP/1.1 302 "))
        #expect(reply.contains("Location: ondelia://oauth/chatgpt/callback?code=1&state=2\r\n"))
        #expect(LoopbackRedirect.reply(to: "GET /favicon.ico HTTP/1.1\r\n\r\n").hasPrefix("HTTP/1.1 404 "))
        #expect(LoopbackRedirect.reply(to: "").hasPrefix("HTTP/1.1 404 "))
    }
}

/// An ID token as OpenAI writes them, for `client`.
private func idToken(nonce: String) -> String {
    let claims = """
        {"iss": "https://auth.openai.com", "sub": "listener", "aud": ["client"], "exp": \(Date.now.timeIntervalSince1970 + 600), "nonce": "\(nonce)"}
        """
    let payload = Data(claims.utf8).base64EncodedString()
        .replacingOccurrences(of: "+", with: "-").replacingOccurrences(of: "/", with: "_").replacingOccurrences(of: "=", with: "")
    return "e30.\(payload).c2ln"
}
