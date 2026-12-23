import Foundation
import NetworkSupport
import Synchronization

/// An AudiobookShelf session: an access token good for about an hour, and the refresh token
/// that trades for the next pair.
///
/// One per device, never shared. The server replaces the refresh token on every renewal and
/// refuses the previous one minutes later, so two devices holding the same session would sign
/// each other out.
public struct AudiobookShelfSession: Codable, Equatable, Sendable {
    public let accessToken: String
    public let refreshToken: String
    /// On this device's clock, which need not agree with the server's.
    public var receivedAt = Date()

    public init(accessToken: String, refreshToken: String, receivedAt: Date = Date()) {
        self.accessToken = accessToken
        self.refreshToken = refreshToken
        self.receivedAt = receivedAt
    }

    /// When to renew rather than send the access token once more. Nil when the token does not
    /// say how long it lasts: the server's refusal is then what triggers a renewal.
    var renewalDate: Date? {
        Self.lifetime(of: accessToken).map { receivedAt.addingTimeInterval($0 - min(30, $0 / 4)) }
    }

    /// How long a JWT is good for, from its own claims. The difference between the two dates,
    /// not the expiry itself, so a device whose clock is off still renews at the right time.
    static func lifetime(of token: String) -> TimeInterval? {
        struct Claims: Decodable {
            let iat: Double?
            let exp: Double?
        }
        let parts = token.split(separator: ".")
        guard parts.count == 3 else { return nil }
        var payload = parts[1].replacingOccurrences(of: "-", with: "+").replacingOccurrences(of: "_", with: "/")
        payload += String(repeating: "=", count: (4 - payload.count % 4) % 4)
        guard let data = Data(base64Encoded: payload),
              let claims = try? JSONDecoder().decode(Claims.self, from: data),
              let issued = claims.iat, let expires = claims.exp, expires > issued else { return nil }
        return expires - issued
    }
}

/// Keeps every signed-in server's token usable.
///
/// Callers go on passing the token they hold. When the server no longer takes it, the request
/// is sent again with a renewed one (see `AudiobookShelfAPI.data(for:)`), and whoever shows the
/// account is told. Renewals are one at a time per account: the refresh token changes with each.
///
/// Servers from 2.26 hand out sessions; older ones a permanent token, which 3.0 removed. Both
/// are kept while a server offers both, the session first.
public final class AudiobookShelfAuthenticator: Sendable {
    public static let shared = AudiobookShelfAuthenticator()

    public enum Change: Equatable, Sendable {
        case renewed(token: String)
        /// The server takes nothing this device holds: the listener has to sign in again.
        case refused
    }

    public typealias Observer = @MainActor @Sendable (_ accountID: String, _ change: Change) -> Void

    private struct Account {
        let server: URL
        /// On the watch, whatever token the phone last handed over.
        var legacyToken: String?
        var session: AudiobookShelfSession?

        var token: String? { session?.accessToken ?? legacyToken }
    }

    private struct State {
        var accounts: [String: Account] = [:]
        /// Accounts by every token they had, so a request built with a replaced one still finds
        /// its account.
        var owners: [String: String] = [:]
        var renewals: [String: Task<String?, any Error>] = [:]
        var observer: Observer?
    }

    private enum Next {
        case token(String)
        case renewal(Task<String?, any Error>)
        case signIn(accountID: String)
        case unknown
    }

    private let state = Mutex(State())

    init() {}

    /// Whoever holds the accounts: the service on the phone, the account list on the watch.
    public func observe(_ observer: @escaping Observer) {
        state.withLock { $0.observer = observer }
    }

    // MARK: - Accounts

    /// Makes an account known, with the session this device keeps for it, and returns the token
    /// to use. Nil: this device has to sign in.
    @discardableResult
    public func register(_ accountID: String, server: URL, legacyToken: String?) -> String? {
        state.withLock { state in
            // What is in memory is at least as recent as the keychain.
            let known = state.accounts[accountID]
            let session = known != nil ? known?.session : Self.storedSession(for: accountID)
            return Self.set(Account(server: server, legacyToken: legacyToken, session: session), for: accountID, in: &state)
        }
    }

    /// A sign-in just answered: its session replaces the account's.
    @discardableResult
    public func adopt(
        _ session: AudiobookShelfSession?,
        for accountID: String,
        server: URL,
        legacyToken: String?
    ) -> String? {
        state.withLock { state in
            Self.store(session, for: accountID)
            return Self.set(Account(server: server, legacyToken: legacyToken, session: session), for: accountID, in: &state)
        }
    }

    /// Drops an account and returns its session, for the caller to end on the server.
    @discardableResult
    public func forget(_ accountID: String) -> AudiobookShelfSession? {
        state.withLock { state in
            Self.store(nil, for: accountID)
            let session = state.accounts.removeValue(forKey: accountID)?.session
            state.owners = state.owners.filter { $0.value != accountID }
            return session
        }
    }

    /// Whether `token` runs out, rather than being a permanent one.
    public func expires(_ token: String) -> Bool {
        guard AudiobookShelfSession.lifetime(of: token) == nil else { return true }
        return state.withLock { state in
            guard let id = state.owners[token] else { return false }
            return state.accounts[id]?.session != nil
        }
    }

    // MARK: - Tokens

    /// `token`, or its replacement when it is known to have run out. Never fails: when a
    /// renewal does, the request goes out as it is and reports what is wrong.
    public func usable(_ token: String, now: Date = Date()) async -> String {
        let isStale = state.withLock { state -> Bool in
            guard let id = state.owners[token], let account = state.accounts[id] else { return false }
            guard account.token == token else { return true }
            return account.session?.renewalDate.map { $0 <= now } ?? false
        }
        guard isStale else { return token }
        return (try? await replacement(for: token)) ?? token
    }

    /// The token to use now that the server refused `token`. Nil when only a new sign-in helps.
    /// Throws when the server cannot be asked, which says nothing about the sign-in.
    public func replacement(for token: String) async throws -> String? {
        let next = state.withLock { state -> Next in
            guard let id = state.owners[token], let account = state.accounts[id] else { return .unknown }
            // Another request renewed it while this one was on its way.
            if let current = account.token, current != token { return .token(current) }
            guard let session = account.session else { return .signIn(accountID: id) }
            if let running = state.renewals[id] { return .renewal(running) }
            let renewal = Task { try await self.renew(session, of: id, at: account.server) }
            state.renewals[id] = renewal
            return .renewal(renewal)
        }
        switch next {
        case .token(let token):
            return token
        case .renewal(let renewal):
            return try await renewal.value
        case .signIn(let accountID):
            let observer = state.withLock { $0.observer }
            await observer?(accountID, .refused)
            return nil
        case .unknown:
            return nil
        }
    }

    private func renew(_ session: AudiobookShelfSession, of accountID: String, at server: URL) async throws -> String? {
        let renewed: AudiobookShelfSession?
        do {
            renewed = try await AudiobookShelfAPI.renew(session, server: server)
        } catch AudiobookShelfAPI.Failure.http(401) {
            renewed = nil
        } catch {
            state.withLock { $0.renewals[accountID] = nil }
            throw error
        }
        let (token, observer) = state.withLock { state -> (String?, Observer?) in
            state.renewals[accountID] = nil
            // Signed out, or in again, meanwhile: the answer is about a session nobody holds.
            guard var account = state.accounts[accountID], account.session == session else {
                return (state.accounts[accountID]?.token, nil)
            }
            Self.store(renewed, for: accountID)
            account.session = renewed
            return (Self.set(account, for: accountID, in: &state), state.observer)
        }
        await observer?(accountID, token.map { Change.renewed(token: $0) } ?? Change.refused)
        return token
    }

    @discardableResult
    private static func set(_ account: Account, for accountID: String, in state: inout State) -> String? {
        state.accounts[accountID] = account
        guard let token = account.token else { return nil }
        state.owners[token] = accountID
        return token
    }

    // MARK: - Keychain

    /// Never synchronizable: see `AudiobookShelfSession`.
    private static func key(_ accountID: String) -> String { "audiobookshelf.session.\(accountID)" }

    private static func storedSession(for accountID: String) -> AudiobookShelfSession? {
        Keychain.get(key(accountID)).flatMap { try? JSONDecoder().decode(AudiobookShelfSession.self, from: Data($0.utf8)) }
    }

    private static func store(_ session: AudiobookShelfSession?, for accountID: String) {
        let encoded = session.flatMap { try? JSONEncoder().encode($0) }.flatMap { String(data: $0, encoding: .utf8) }
        Keychain.set(encoded, for: key(accountID))
    }
}
