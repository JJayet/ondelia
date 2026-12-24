import Foundation
import Testing
@testable import AudiobookShelfClient

@Suite("AudiobookShelf sign-in and tokens", .keychainStandIn)
struct AudiobookShelfAuthenticatorTests {
    // MARK: - Signing in

    @Test("A 3.x server answers with a session and no permanent token")
    func signInWithSession() async throws {
        let stub = StubServer { _ in .init(body: Self.user(access: "a1", refresh: "r1")) }
        let signIn = try await stub.run {
            try await AudiobookShelfAPI.signIn(server: stub.url, username: "jo", password: "pw")
        }
        #expect(signIn.legacyToken == nil)
        #expect(signIn.session?.accessToken == "a1")
        #expect(signIn.session?.refreshToken == "r1")
        #expect(stub.requests.first?.value(forHTTPHeaderField: "x-return-tokens") == "true")
    }

    @Test("A server from before sessions answers with the permanent token alone")
    func signInWithLegacyToken() async throws {
        let stub = StubServer { _ in .init(body: #"{"user":{"token":"old"}}"#) }
        let signIn = try await stub.run {
            try await AudiobookShelfAPI.signIn(server: stub.url, username: "jo", password: "pw")
        }
        #expect(signIn == .init(legacyToken: "old", session: nil))
    }

    @Test("A wrong password and an answer with no token are told apart")
    func signInFailures() async {
        let refusing = StubServer { _ in .init(status: 401) }
        await #expect(throws: AudiobookShelfAPI.Failure.badCredentials) {
            try await refusing.run {
                try await AudiobookShelfAPI.signIn(server: refusing.url, username: "jo", password: "no")
            }
        }
        let empty = StubServer { _ in .init(body: #"{"user":{"token":""}}"#) }
        await #expect(throws: AudiobookShelfAPI.Failure.unexpectedResponse) {
            try await empty.run {
                try await AudiobookShelfAPI.signIn(server: empty.url, username: "jo", password: "pw")
            }
        }
    }

    // MARK: - Lifetime

    @Test("A token's lifetime comes from its own claims, whatever this device's clock says")
    func lifetime() {
        #expect(AudiobookShelfSession.lifetime(of: Self.jwt(lasting: 3600)) == 3600)
        #expect(AudiobookShelfSession.lifetime(of: "a1") == nil)
        #expect(AudiobookShelfSession.lifetime(of: "a.b.c") == nil)
        let received = Date(timeIntervalSince1970: 1_000)
        let session = AudiobookShelfSession(accessToken: Self.jwt(lasting: 3600), refreshToken: "r", receivedAt: received)
        #expect(session.renewalDate == received.addingTimeInterval(3570))
    }

    // MARK: - Renewing

    @Test("A refused request is sent again with a renewed token")
    func renewsAndRetries() async throws {
        let stub = Self.server(accepting: "a2", renewingTo: ("a2", "r2"))
        let id = UUID().uuidString
        let authenticator = AudiobookShelfAuthenticator.shared
        defer { authenticator.forget(id) }
        authenticator.adopt(.init(accessToken: "a1-\(id)", refreshToken: "r1"), for: id, server: stub.url, legacyToken: nil)

        let libraries = try await stub.run {
            try await AudiobookShelfAPI.libraries(server: stub.url, token: "a1-\(id)")
        }
        #expect(libraries.map(\.id) == ["lib"])
        #expect(stub.paths == ["/api/libraries", "/auth/refresh", "/api/libraries"])
        #expect(authenticator.register(id, server: stub.url, legacyToken: nil) == "a2")
    }

    @Test("Requests refused together share one renewal")
    func renewsOnce() async throws {
        let stub = Self.server(accepting: "a2", renewingTo: ("a2", "r2"))
        let authenticator = AudiobookShelfAuthenticator()
        let id = UUID().uuidString
        defer { authenticator.forget(id) }
        authenticator.adopt(.init(accessToken: "a1", refreshToken: "r1"), for: id, server: stub.url, legacyToken: nil)

        let tokens = try await stub.run {
            try await withThrowingTaskGroup(of: String?.self) { group in
                for _ in 0..<8 { group.addTask { try await authenticator.replacement(for: "a1") } }
                return try await group.reduce(into: []) { $0.append($1) }
            }
        }
        #expect(tokens == Array(repeating: "a2", count: 8))
        #expect(stub.paths.filter { $0 == "/auth/refresh" }.count == 1)
    }

    @Test("A token about to run out is renewed before it is sent")
    func renewsAheadOfTime() async {
        let stub = Self.server(accepting: "a2", renewingTo: ("a2", "r2"))
        let authenticator = AudiobookShelfAuthenticator()
        let id = UUID().uuidString
        defer { authenticator.forget(id) }
        let token = Self.jwt(lasting: 3600)
        authenticator.adopt(.init(accessToken: token, refreshToken: "r1"), for: id, server: stub.url, legacyToken: nil)

        await stub.run {
            #expect(await authenticator.usable(token) == token)
            #expect(stub.paths.isEmpty)
            #expect(await authenticator.usable(token, now: Date().addingTimeInterval(3590)) == "a2")
            #expect(await authenticator.usable("someone else's") == "someone else's")
        }
    }

    @Test("A server that does not answer never signs anyone out")
    func keepsSessionWhenOffline() async {
        let stub = StubServer { _ in .init(error: .notConnectedToInternet) }
        let authenticator = AudiobookShelfAuthenticator()
        let id = UUID().uuidString
        defer { authenticator.forget(id) }
        authenticator.adopt(.init(accessToken: "a1", refreshToken: "r1"), for: id, server: stub.url, legacyToken: nil)

        await stub.run {
            await #expect(throws: URLError.self) { try await authenticator.replacement(for: "a1") }
        }
        #expect(authenticator.register(id, server: stub.url, legacyToken: nil) == "a1")
    }

    @Test("A session the server ended falls back on the permanent token, else asks to sign in")
    @MainActor
    func endedSession() async throws {
        let stub = StubServer { _ in .init(status: 401) }
        let authenticator = AudiobookShelfAuthenticator()
        let changes = Changes()
        authenticator.observe { changes.list.append(.init(account: $0, change: $1)) }
        let (old, new) = (UUID().uuidString, UUID().uuidString)
        defer { [old, new].forEach { authenticator.forget($0) } }
        authenticator.adopt(.init(accessToken: "a1", refreshToken: "r1"), for: old, server: stub.url, legacyToken: "legacy")
        authenticator.adopt(.init(accessToken: "b1", refreshToken: "s1"), for: new, server: stub.url, legacyToken: nil)

        // The permanent token last: 3.0 refuses it too.
        let tokens = try await stub.run {
            var tokens: [String?] = []
            for refused in ["a1", "b1", "legacy"] { tokens.append(try await authenticator.replacement(for: refused)) }
            return tokens
        }
        #expect(tokens == ["legacy", nil, nil])
        #expect(changes.list == [
            .init(account: old, change: .renewed(token: "legacy")),
            .init(account: new, change: .refused),
            .init(account: old, change: .refused)
        ])
    }

    @Test("A session outlives the app, and a sign-out hands it back to be ended")
    func persists() {
        let server = URL(string: "https://abs.example.com") ?? URL(filePath: "/")
        let id = UUID().uuidString
        let session = AudiobookShelfSession(accessToken: "a1", refreshToken: "r1", receivedAt: Date(timeIntervalSince1970: 5))
        AudiobookShelfAuthenticator().adopt(session, for: id, server: server, legacyToken: nil)

        let relaunched = AudiobookShelfAuthenticator()
        #expect(relaunched.register(id, server: server, legacyToken: "legacy") == "a1")
        #expect(relaunched.expires("a1"))
        #expect(relaunched.forget(id) == session)
        #expect(AudiobookShelfAuthenticator().register(id, server: server, legacyToken: "legacy") == "legacy")
        #expect(!AudiobookShelfAuthenticator().expires("legacy"))
    }

    // MARK: - Streaming

    @Test("With a session, tracks come from a playback session and carry no token")
    func streamsWithoutToken() async throws {
        let body = #"{"id":"s1","audioTracks":[{"index":1,"startOffset":0,"duration":60},{"index":2,"startOffset":60,"duration":30}]}"#
        let stub = StubServer { _ in .init(body: body) }
        let token = Self.jwt(lasting: 3600)
        let tracks = try await stub.run {
            try await AudiobookShelfAPI.streamTracks(server: stub.url, token: token, item: "book")
        }
        #expect(stub.paths == ["/api/items/book/play"])
        #expect(tracks.map { $0.url.path() } == ["/public/session/s1/track/1", "/public/session/s1/track/2"])
        #expect(tracks.map(\.start) == [0, 60])
        #expect(tracks.map(\.httpHeaders) == [[:], [:]])
    }

    @Test("With a permanent token, tracks are the files themselves and carry it")
    func streamsWithLegacyToken() async throws {
        let track = #"{"index":1,"startOffset":0,"duration":60,"contentUrl":"/api/items/book/file/1"}"#
        let stub = StubServer { _ in .init(body: #"{"id":"book","media":{"tracks":[\#(track)],"metadata":{}}}"#) }
        let tracks = try await stub.run {
            try await AudiobookShelfAPI.streamTracks(server: stub.url, token: "old", item: "book")
        }
        #expect(tracks.map { $0.url.path() } == ["/api/items/book/file/1"])
        #expect(tracks.first?.httpHeaders == ["Authorization": "Bearer old"])
    }

    // MARK: - Helpers

    @MainActor
    private final class Changes {
        struct Entry: Equatable {
            let account: String
            let change: AudiobookShelfAuthenticator.Change
        }
        var list: [Entry] = []
    }

    /// Takes one access token, and trades any refresh token for `pair`.
    private static func server(accepting token: String, renewingTo pair: (access: String, refresh: String)) -> StubServer {
        StubServer { request in
            if request.url?.path() == "/auth/refresh" { return .init(body: user(access: pair.access, refresh: pair.refresh)) }
            guard request.value(forHTTPHeaderField: "Authorization") == "Bearer \(token)" else { return .init(status: 401) }
            return .init(body: #"{"libraries":[{"id":"lib","name":"Books","mediaType":"book"}]}"#)
        }
    }

    private static func user(access: String, refresh: String) -> String {
        #"{"user":{"accessToken":"\#(access)","refreshToken":"\#(refresh)"}}"#
    }

    private static func jwt(lasting seconds: Int) -> String {
        let claims = Data(#"{"type":"access","iat":1700000000,"exp":\#(1_700_000_000 + seconds)}"#.utf8)
        let payload = claims.base64EncodedString()
            .replacingOccurrences(of: "+", with: "-").replacingOccurrences(of: "/", with: "_").replacingOccurrences(of: "=", with: "")
        return "header.\(payload).signature"
    }
}
