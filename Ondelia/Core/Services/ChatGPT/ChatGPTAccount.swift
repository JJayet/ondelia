import Foundation
import NetworkSupport
import Observation

/// The listener's own ChatGPT: signed in on this device only, and used for what they said yes to, one thing
/// at a time.
@MainActor
@Observable
final class ChatGPTAccount {
    static let shared = ChatGPTAccount()

    /// What ChatGPT can do here. Each sends something else to OpenAI, so each has its own yes.
    enum Use: String, CaseIterable {
        case librarian, recap, credits

        var key: String { "chatgpt.\(rawValue)" }
    }

    /// Where the session is kept: the keychain, or what a test puts in its place.
    struct Safe {
        var get: @MainActor (String) -> String? = { Keychain.get($0) }
        var set: @MainActor (String?, String) -> Void = { Keychain.set($0, for: $1) }
    }

    nonisolated static let callbackScheme = "ondelia"
    /// Where the listener sees what their plan has left, and shares more or less of it.
    nonisolated static let usageURL = URL(string: "https://chatgpt.com/settings/usage")

    private static let sessionKey = "chatgpt.session"
    private static let registrationKey = "chatgpt.registration"
    private static let welcomedKey = "chatgpt.wasWelcomed"

    private var session: ChatGPTAuth.Session?
    private var uses: Set<Use>
    @ObservationIgnored private var renewing: Task<ChatGPTAuth.Session, any Error>?
    /// The model that answers: the first of the plan's.
    @ObservationIgnored private var model: String?
    /// Cleared once OpenAI turned down the shape of a request: not every model takes one.
    @ObservationIgnored private var takesShape = true
    /// Cleared once OpenAI turned down a search: the plan, or who runs it, may not allow any.
    @ObservationIgnored private var canSearch = true
    @ObservationIgnored private let safe: Safe
    @ObservationIgnored private let defaults: UserDefaults

    init(safe: Safe = Safe(), defaults: UserDefaults = .standard) {
        self.safe = safe
        self.defaults = defaults
        session = Self.read(safe.get(Self.sessionKey))
        uses = Set(Use.allCases.filter { defaults.bool(forKey: $0.key) })
    }

    var isConnected: Bool { session != nil }

    /// Whether ChatGPT is the one who does it.
    func answers(for use: Use) -> Bool { isConnected && uses.contains(use) }

    func setAnswers(_ isOn: Bool, for use: Use) {
        if isOn { uses.insert(use) } else { uses.remove(use) }
        defaults.set(isOn, forKey: use.key)
    }

    /// True once on this device: OpenAI asks that the listener be told, the first time, that their plan is in use.
    func takeWelcome() -> Bool {
        guard isConnected, !defaults.bool(forKey: Self.welcomedKey) else { return false }
        defaults.set(true, forKey: Self.welcomedKey)
        return true
    }

    #if DEBUG
    /// For UI tests: as if the listener had just signed in, and said yes to nothing yet.
    func pretendSignedIn() {
        session = ChatGPTAuth.Session(clientID: "", accessToken: "", refreshToken: "", expiresAt: .distantFuture)
        for use in Use.allCases { setAnswers(false, for: use) }
        defaults.removeObject(forKey: Self.welcomedKey)
    }
    #endif

    // MARK: - Signing in and out

    /// `sheet` shows a page and comes back with where it was sent, on the scheme given.
    func signIn(showing sheet: @MainActor (URL, String) async throws -> URL) async throws {
        var registration: ChatGPTAuth.Registration = Self.read(safe.get(Self.registrationKey)) ?? .init()
        keep(registration, as: Self.registrationKey)

        let redirect = LoopbackRedirect()
        defer { redirect.close() }
        let request = ChatGPTAuth.makeRequest(for: registration, port: try await redirect.open())
        do {
            let session = try await ChatGPTAuth.exchange(callback: try await sheet(request.url, Self.callbackScheme), for: request)
            // It may be another account, and the session may have ended by itself: whatever was said yes to before
            // is asked again.
            for use in Use.allCases { setAnswers(false, for: use) }
            registration.clientID = session.clientID
            keep(registration, as: Self.registrationKey)
            keep(session)
            model = nil
            takesShape = true
            canSearch = true
        } catch {
            // It may be that OpenAI forgot this installation, which its page would say and the app not hear:
            // the next try registers it again.
            registration.clientID = nil
            keep(registration, as: Self.registrationKey)
            throw error
        }
    }

    /// Forgets the session, and takes back every yes. False when OpenAI did not confirm the end of it.
    func signOut() async -> Bool {
        guard let session else { return true }
        for use in Use.allCases { setAnswers(false, for: use) }
        forget()
        return await ChatGPTAuth.revoke(session)
    }

    private func forget() {
        session = nil
        safe.set(nil, Self.sessionKey)
    }

    private func keep(_ session: ChatGPTAuth.Session) {
        self.session = session
        keep(session, as: Self.sessionKey)
    }

    private func keep(_ value: some Encodable, as key: String) {
        guard let data = try? JSONEncoder().encode(value) else { return }
        safe.set(String(decoding: data, as: UTF8.self), key)
    }

    private static func read<Value: Decodable>(_ text: String?) -> Value? {
        text.flatMap { try? JSONDecoder().decode(Value.self, from: Data($0.utf8)) }
    }

    // MARK: - Asking

    /// What ChatGPT answers, or a `ChatGPTFailure`. `use`: what the listener said yes to for this to be sent.
    /// `soFar` gets all there is each time more is written.
    func answer(_ question: ChatGPTAPI.Question, for use: Use, soFar: RecapMind.SoFar? = nil) async throws -> String {
        try await reply(to: question, for: use, soFar: soFar).text
    }

    /// The same, with the pages it found when it was to search.
    func reply(
        to question: ChatGPTAPI.Question, for use: Use, soFar: RecapMind.SoFar? = nil
    ) async throws -> ChatGPTAPI.Reply {
        try checkYes(to: use)
        guard canSearch || !question.searches else { throw ChatGPTFailure.unsupported }
        do {
            return try await withToken { token in
                var question = question
                question.isShaped = takesShape
                do {
                    return try await send(question, for: use, token: token, soFar: soFar)
                } catch ChatGPTFailure.unsupported {
                    // The model may be gone, or not know what was asked of it: once more, with the plan's
                    // current one, and nothing out of the ordinary.
                    model = nil
                    question.isShaped = false
                    do {
                        let reply = try await send(question, for: use, token: token, soFar: soFar)
                        takesShape = false
                        return reply
                    } catch ChatGPTFailure.unsupported where question.searches {
                        // Then it is the search. Without one there is nothing to ask: what it remembers is not wanted.
                        canSearch = false
                        throw ChatGPTFailure.unsupported
                    }
                }
            }
        } catch let failure as ChatGPTFailure {
            throw failure
        } catch let error as URLError {
            if error.code == .cancelled { throw CancellationError() }
            throw ChatGPTFailure.offline
        }
    }

    /// The only place anything is sent from. The yes is read here, each time, and not when the work began: a chapter
    /// was heard, an article read or a token renewed since, and the listener may have changed their mind.
    private func send(
        _ question: ChatGPTAPI.Question, for use: Use, token: String, soFar: RecapMind.SoFar?
    ) async throws -> ChatGPTAPI.Reply {
        let model = try await model(token)
        try checkYes(to: use)
        return try await ChatGPTAPI.reply(to: question, model: model, token: token, soFar: soFar)
    }

    private func checkYes(to use: Use) throws {
        guard isConnected else { throw ChatGPTFailure.signedOut }
        guard uses.contains(use) else { throw ChatGPTFailure.withdrawn }
    }

    private func model(_ token: String) async throws -> String {
        if let model { return model }
        guard let first = try await ChatGPTAPI.models(token: token).first else { throw ChatGPTFailure.notEligible }
        model = first
        return first
    }

    /// Runs `ask` with a token that should work, and once more with a new one if it did not.
    private func withToken<Answer: Sendable>(_ ask: @MainActor (String) async throws -> Answer) async throws -> Answer {
        let token = try await token()
        do {
            return try await ask(token)
        } catch ChatGPTFailure.signedOut {
            let renewed = try await self.token(refused: token)
            do {
                return try await ask(renewed)
            } catch ChatGPTFailure.signedOut {
                // Taken back on ChatGPT's side.
                if session?.accessToken == renewed { forget() }
                throw ChatGPTFailure.signedOut
            }
        }
    }

    /// `refused`: a token OpenAI just turned down, whatever its date says.
    private func token(refused: String? = nil) async throws -> String {
        guard let session else { throw ChatGPTFailure.signedOut }
        if session.accessToken != refused, session.expiresAt.timeIntervalSinceNow > 60 { return session.accessToken }
        // A refresh token works once, so everyone waits for the same renewal. It is nobody's to cancel.
        let task = renewing ?? Task {
            defer { renewing = nil }
            return try await renew(session)
        }
        renewing = task
        return try await task.value.accessToken
    }

    private func renew(_ old: ChatGPTAuth.Session) async throws -> ChatGPTAuth.Session {
        do {
            let new = try await ChatGPTAuth.refresh(old)
            // Signed out in the meantime.
            guard session == old else {
                _ = await ChatGPTAuth.revoke(new)
                throw ChatGPTFailure.signedOut
            }
            keep(new)
            return new
        } catch let failure as ChatGPTAuth.Failure {
            guard failure == .expired || failure == .planNotShared else { throw ChatGPTFailure.busy }
            if session == old { forget() }
            throw ChatGPTFailure.signedOut
        }
    }
}
