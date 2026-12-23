import Foundation
import NetworkSupport
import Testing
@testable import AudiobookShelfClient

@Suite("AudiobookShelf single sign-on and custom headers", .keychainStandIn)
struct AudiobookShelfSSOTests {
    // MARK: - What a server accepts

    @Test("A server says how it lets people in; one that does not say takes passwords")
    func options() async throws {
        func options(_ body: String) async throws -> AudiobookShelfAPI.SignInOptions {
            let stub = StubServer { _ in .init(body: body) }
            return try await stub.run { try await AudiobookShelfAPI.signInOptions(server: stub.url) }
        }
        #expect(try await options(#"{"authMethods":["local"],"authFormData":{}}"#) == .init())
        #expect(try await options(#"{"app":"audiobookshelf"}"#) == .init())
        #expect(
            try await options(#"{"authMethods":["openid"],"authFormData":{"authOpenIDButtonText":"Log in at home"}}"#)
                == .init(takesPassword: false, takesSSO: true, ssoTitle: "Log in at home")
        )
    }

    // MARK: - Single sign-on

    @Test("The attempt opens the provider's page, and the answer brings a session")
    func signsIn() async throws {
        let stub = StubServer { request in
            if request.url?.path() == "/auth/openid" {
                return .init(status: 302, headers: [
                    "Location": "https://id.example/authorize?client=abs", "Set-Cookie": "connect.sid=s1; Path=/; HttpOnly"
                ])
            }
            return .init(body: #"{"user":{"username":"jo","accessToken":"a1","refreshToken":"r1"}}"#)
        }
        let (sso, signIn) = try await stub.run {
            let sso = try await AudiobookShelfAPI.beginSSO(server: stub.url)
            let callback = try #require(URL(string: "ondelia://oauth/audiobookshelf?code=c1&state=\(sso.state)"))
            return (sso, try await AudiobookShelfAPI.finishSSO(sso, callback: callback))
        }

        #expect(sso.page.absoluteString == "https://id.example/authorize?client=abs")
        #expect(signIn.username == "jo")
        #expect(signIn.session?.refreshToken == "r1")
        let asked = try #require(stub.requests.first?.url).queryValues
        #expect(asked["redirect_uri"] == AudiobookShelfAPI.ssoRedirectURI)
        #expect(asked["code_challenge"] == PKCE.challenge(for: sso.verifier))
        let finish = try #require(stub.requests.last)
        #expect(finish.url?.queryValues == ["state": sso.state, "code": "c1", "code_verifier": sso.verifier])
        #expect(finish.value(forHTTPHeaderField: "Cookie") == "connect.sid=s1")
    }

    @Test("A server that does not know the app's address is told apart from one that is down")
    func addressNotAllowed() async {
        let strict = StubServer { _ in .init(status: 400, body: "Invalid redirect_uri") }
        await #expect(throws: AudiobookShelfAPI.Failure.ssoAddressNotAllowed) {
            try await strict.run { try await AudiobookShelfAPI.beginSSO(server: strict.url) }
        }
        let broken = StubServer { _ in .init(status: 500, body: "redirect_uri") }
        await #expect(throws: AudiobookShelfAPI.Failure.http(500)) {
            try await broken.run { try await AudiobookShelfAPI.beginSSO(server: broken.url) }
        }
        let odd = StubServer { _ in .init(status: 302, headers: ["Location": "ondelia://open"]) }
        await #expect(throws: AudiobookShelfAPI.Failure.unexpectedResponse) {
            try await odd.run { try await AudiobookShelfAPI.beginSSO(server: odd.url) }
        }
    }

    @Test("An answer to another attempt, one without a code and a refusal bring no session", arguments: [
        "code=c1&state=other", "state=s1", "code=undefined&state=s1", "code=c1&state=s1"
    ])
    func refusals(query: String) async throws {
        // Browsers are sent back to the login page.
        let stub = StubServer { _ in .init(status: 302, headers: ["Location": "/login?error=Unauthorized"]) }
        let sso = AudiobookShelfAPI.SSORequest(
            server: stub.url, page: stub.url, verifier: "v", state: "s1", cookies: [:]
        )
        let callback = try #require(URL(string: "ondelia://oauth/audiobookshelf?\(query)"))
        await #expect(throws: AudiobookShelfAPI.Failure.ssoRefused) {
            try await stub.run { try await AudiobookShelfAPI.finishSSO(sso, callback: callback) }
        }
        #expect(stub.requests.count == (query == "code=c1&state=s1" ? 1 : 0))
    }

    // MARK: - Custom headers

    @Test("A server's headers go with every request to it, streamed audio included, and to no other")
    func headersFollowTheServer() async throws {
        let stub = StubServer { request in
            request.url?.path() == "/login"
                ? .init(body: #"{"user":{"token":"old"}}"#)
                : .init(body: #"{"id":"i","media":{"tracks":[{"index":1,"startOffset":0,"duration":9,"contentUrl":"/f.mp3"}],"metadata":{}}}"#)
        }
        let other = StubServer { _ in .init(body: #"{"libraries":[]}"#) }
        AudiobookShelfHeaders.set(["CF-Access-Client-Id": "me"], for: stub.url)
        defer { AudiobookShelfHeaders.set([:], for: stub.url) }

        let tracks = try await stub.run {
            _ = try await AudiobookShelfAPI.signIn(server: stub.url, username: "jo", password: "pw")
            return try await AudiobookShelfAPI.streamTracks(server: stub.url, token: "old", item: "i")
        }
        _ = try await other.run { try await AudiobookShelfAPI.libraries(server: other.url, token: "t") }

        #expect(stub.requests.count == 2)
        #expect(stub.requests.allSatisfy { $0.value(forHTTPHeaderField: "CF-Access-Client-Id") == "me" })
        #expect(tracks.first?.httpHeaders == ["CF-Access-Client-Id": "me", "Authorization": "Bearer old"])
        #expect(other.requests.first?.value(forHTTPHeaderField: "CF-Access-Client-Id") == nil)
    }

    @Test("Headers being tried replace the kept ones until the sign-in is over")
    func trialHeaders() throws {
        let server = try #require(URL(string: "https://trial-\(UUID().uuidString).test"))
        AudiobookShelfHeaders.set(["X-Key": "kept"], for: server)
        defer { AudiobookShelfHeaders.set([:], for: server) }
        AudiobookShelfHeaders.$trial.withValue(["X-Key": "tried"]) {
            #expect(AudiobookShelfHeaders.headers(for: server.appending(path: "api")) == ["X-Key": "tried"])
        }
        #expect(AudiobookShelfHeaders.headers(for: server) == ["X-Key": "kept"])
    }

    @Test("Only headers a request can carry, and none of the app's own, are kept")
    func usableHeaders() {
        let typed = [
            (name: " X-Key ", value: " v "), (name: "Authorization", value: "Basic x"), (name: "Two Words", value: "v"),
            (name: "", value: "v"), (name: "X-Empty", value: " "), (name: "X-Split", value: "a\nb")
        ]
        #expect(AudiobookShelfHeaders.usable(typed) == ["X-Key": "v"])
    }
}

private extension URL {
    var queryValues: [String: String] {
        let items = URLComponents(url: self, resolvingAgainstBaseURL: false)?.queryItems ?? []
        return Dictionary(items.map { ($0.name, $0.value ?? "") }) { first, _ in first }
    }
}
