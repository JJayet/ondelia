import AudiobookShelfClient
import Foundation
import LibraryModels
import NetworkSupport
import SwiftData

// MARK: - Servers the listener signed in to
extension AudiobookShelfService {
    /// `[AudiobookShelfAccount]` as JSON. Synced by `SettingsSync`. Permanent tokens go through
    /// iCloud Keychain instead; sessions stay on the device that opened them, so on a server
    /// that only has sessions each device signs in by itself.
    static let accountsKey = "audiobookshelf.accounts"
    /// The single account's token before several servers; still written for the first server, so
    /// a device on an older version keeps working.
    static let legacyTokenKey = "audiobookshelf.token"

    /// Accounts and their tokens from defaults and the keychain. The first launch after several
    /// servers arrived turns the single account's keys into the first account.
    func reload() {
        let defaults = UserDefaults.standard
        let known = accounts
        if let data = defaults.data(forKey: Self.accountsKey),
           let decoded = try? JSONDecoder().decode([AudiobookShelfAccount].self, from: data) {
            accounts = decoded
        } else if let legacy = Self.legacyAccount(defaults: defaults), let token = Keychain.get(Self.legacyTokenKey) {
            accounts = [legacy]
            Keychain.set(token, for: legacy.tokenKey, synchronizable: syncsAccount)
            saveAccounts()
        } else {
            accounts = []
        }
        // The accounts can arrive from another device (`SettingsSync`) before this one moved its
        // own single-account sign-in over: that account's token is still under the old key.
        let legacyID = Self.legacyAccount(defaults: defaults)?.id
        legacyTokens = Dictionary(uniqueKeysWithValues: accounts.compactMap { account in
            if let token = Keychain.get(account.tokenKey) { return (account.id, token) }
            guard account.id == legacyID, let token = Keychain.get(Self.legacyTokenKey) else { return nil }
            Keychain.set(token, for: account.tokenKey, synchronizable: syncsAccount)
            return (account.id, token)
        })
        for account in accounts {
            AudiobookShelfHeaders.set(AudiobookShelfHeaders.stored(under: account.headersKey), for: account.server)
        }
        let authenticator = AudiobookShelfAuthenticator.shared
        // Signed out on another device: this one's session ends too.
        for gone in known where !accounts.contains(where: { $0.id == gone.id }) {
            endSession(of: gone)
            forgetHeaders(of: gone)
        }
        let previous = tokens
        tokens = Dictionary(uniqueKeysWithValues: accounts.compactMap { account in
            authenticator.register(account.id, server: account.server, legacyToken: legacyTokens[account.id])
                .map { (account.id, $0) }
        })
        // A token another device just signed in for has not been refused yet.
        refusedAccounts = refusedAccounts.filter { tokens[$0] == previous[$0] }
    }

    /// The authenticator renewed an account's token, or found that the server takes none.
    func tokenChanged(for accountID: String, _ change: AudiobookShelfAuthenticator.Change) {
        guard account(id: accountID) != nil else { return }
        switch change {
        case .renewed(let token):
            tokens[accountID] = token
            refusedAccounts.remove(accountID)
            WatchSyncService.shared.sendServerAccount()
        case .refused:
            Log.library.info("AudiobookShelf: a server asks to sign in again")
            refusedAccounts.insert(accountID)
        }
    }

    /// Whether the listener has to give the password again: the server refused what this device
    /// holds, or the account came from another device whose sign-in cannot be shared.
    func needsSignIn(_ account: AudiobookShelfAccount) -> Bool {
        tokens[account.id] == nil || refusedAccounts.contains(account.id)
    }

    /// Drops this device's session with a server and tells the server so.
    private func endSession(of account: AudiobookShelfAccount) {
        Keychain.set(nil, for: Self.watchSessionKey(account.id))
        refusedAccounts.remove(account.id)
        guard let session = AudiobookShelfAuthenticator.shared.forget(account.id) else { return }
        // Taken now: they are forgotten before the request is built.
        let headers = AudiobookShelfHeaders.headers(for: account.server)
        Task {
            try? await AudiobookShelfHeaders.$trial.withValue(headers) {
                try await AudiobookShelfAPI.end(session, server: account.server)
            }
        }
    }

    /// Call once the account is out of `accounts`.
    private func forgetHeaders(of account: AudiobookShelfAccount) {
        AudiobookShelfHeaders.store([:], under: account.headersKey)
        AudiobookShelfHeaders.set([:], for: account.server)
        // Another account on the same server still needs its own.
        for other in accounts {
            AudiobookShelfHeaders.set(AudiobookShelfHeaders.stored(under: other.headersKey), for: other.server)
        }
    }

    static func legacyAccount(defaults: UserDefaults) -> AudiobookShelfAccount? {
        guard let server = defaults.string(forKey: Defaults.server).flatMap(URL.init(string:)) else { return nil }
        return AudiobookShelfAccount(
            server: server,
            username: defaults.string(forKey: Defaults.username) ?? "",
            library: defaults.string(forKey: Defaults.library)
        )
    }

    /// The first server, which the screens built for one server still read.
    var primary: AudiobookShelfAccount? { accounts.first }
    private var legacyToken: String? { primary.flatMap { legacyTokens[$0.id] } }
    /// Signed in to some server.
    var isSignedIn: Bool { !tokens.isEmpty }

    func token(for account: AudiobookShelfAccount) -> String? { tokens[account.id] }

    func setLibrary(_ library: String?, for accountID: String) {
        guard let index = accounts.firstIndex(where: { $0.id == accountID }), accounts[index].library != library else { return }
        accounts[index].library = library
        saveAccounts()
        WatchSyncService.shared.sendServerAccount()
    }

    func setShowsInLibrary(_ shows: Bool, for accountID: String) {
        guard let index = accounts.firstIndex(where: { $0.id == accountID }) else { return }
        accounts[index].showsInLibrary = shows
        saveAccounts()
    }

    func account(id: String?) -> AudiobookShelfAccount? {
        id.flatMap { id in accounts.first { $0.id == id } }
    }

    /// The server the browser shows.
    var browsingAccount: AudiobookShelfAccount? { account(id: browsingAccountID) ?? primary }

    /// The server an item lives on: the catalogue knows the shown ones, the records the linked
    /// ones, and the browser the one it shows; the first server otherwise.
    func account(forItem itemID: String) -> AudiobookShelfAccount? {
        account(id: AudiobookShelfCatalog.shared.serverID(forItem: itemID) ?? itemServers[itemID]) ?? browsingAccount
    }

    /// The server a series or collection lives on, the same way.
    func account(forGroup groupID: String) -> AudiobookShelfAccount? {
        account(id: AudiobookShelfCatalog.shared.serverID(forGroup: groupID)) ?? browsingAccount
    }

    /// Where to ask about an item, and with what token.
    func session(forItem itemID: String) -> (server: URL, token: String)? {
        account(forItem: itemID).flatMap { account in token(for: account).map { (account.server, $0) } }
    }

    func session(for account: AudiobookShelfAccount?) -> (server: URL, token: String)? {
        account.flatMap { account in token(for: account).map { (account.server, $0) } }
    }

    /// The session a screen cannot do without. Throws what to tell the listener when it is gone,
    /// rather than leaving the screen loading for ever.
    func requiredSession(for account: AudiobookShelfAccount?) throws -> (server: URL, token: String) {
        guard let session = session(for: account) else { throw AudiobookShelfAPI.Failure.http(401) }
        return session
    }

    /// Signs in, adding the server or refreshing its token when it is already known. `headers`
    /// are for a reverse proxy, and kept once the server accepted the sign-in.
    func signIn(to server: URL, username: String, password: String, headers: [String: String]) async throws {
        let signIn = try await AudiobookShelfHeaders.$trial.withValue(headers) {
            try await AudiobookShelfAPI.signIn(server: server, username: username, password: password)
        }
        let account = keep(signIn, server: server, username: username, headers: headers)
        if signIn.session != nil {
            await openWatchSession(for: account, password: password)
        }
        WatchSyncService.shared.sendServerAccount()
    }

    /// The same, with what the listener brought back from the identity provider. No session for
    /// the watch: only going through the provider again would open a second one.
    func signIn(
        with sso: AudiobookShelfAPI.SSORequest,
        callback: URL,
        headers: [String: String]
    ) async throws {
        let signIn = try await AudiobookShelfHeaders.$trial.withValue(headers) {
            try await AudiobookShelfAPI.finishSSO(sso, callback: callback)
        }
        guard let username = signIn.username else { throw AudiobookShelfAPI.Failure.unexpectedResponse }
        keep(signIn, server: sso.server, username: username, headers: headers)
        WatchSyncService.shared.sendServerAccount()
    }

    /// The extra headers of an account's requests, for a server the listener already signed in to.
    func setHeaders(_ headers: [String: String], for account: AudiobookShelfAccount) {
        AudiobookShelfHeaders.store(headers, under: account.headersKey, synchronizable: syncsAccount)
        AudiobookShelfHeaders.set(headers, for: account.server)
        WatchSyncService.shared.sendServerAccount()
    }

    @discardableResult
    private func keep(
        _ signIn: AudiobookShelfAPI.SignIn,
        server: URL,
        username: String,
        headers: [String: String]
    ) -> AudiobookShelfAccount {
        let account = AudiobookShelfAccount(server: server, username: username)
        AudiobookShelfHeaders.store(headers, under: account.headersKey, synchronizable: syncsAccount)
        AudiobookShelfHeaders.set(headers, for: server)
        // Nil from 3.0 on, and then also what the other devices hold is of no use any more.
        Keychain.set(signIn.legacyToken, for: account.tokenKey, synchronizable: syncsAccount)
        if !accounts.contains(where: { $0.id == account.id }) { accounts.append(account) }
        if signIn.legacyToken == nil, account.id == primary?.id { Keychain.set(nil, for: Self.legacyTokenKey) }
        endSession(of: account)
        legacyTokens[account.id] = signIn.legacyToken
        tokens[account.id] = AudiobookShelfAuthenticator.shared.adopt(
            signIn.session, for: account.id, server: server, legacyToken: signIn.legacyToken
        )
        saveAccounts()
        return account
    }

    static func watchSessionKey(_ accountID: String) -> String { "audiobookshelf.watchSession.\(accountID)" }

    /// A session of its own for the watch, which streams without the phone: opened now, while
    /// the password is at hand. Without one the watch makes do with the phone's token, good for
    /// about an hour at a time.
    private func openWatchSession(for account: AudiobookShelfAccount, password: String) async {
        guard WatchSyncService.shared.isPaired,
              let session = try? await AudiobookShelfAPI.signIn(
                  server: account.server, username: account.username, password: password
              ).session,
              let encoded = try? JSONEncoder().encode(session) else { return }
        Keychain.set(String(data: encoded, encoding: .utf8), for: Self.watchSessionKey(account.id))
    }

    /// The session opened for the watch. The watch renews it from then on, so this copy only
    /// serves until it arrives there.
    func watchSession(for account: AudiobookShelfAccount) -> AudiobookShelfSession? {
        Keychain.get(Self.watchSessionKey(account.id))
            .flatMap { try? JSONDecoder().decode(AudiobookShelfSession.self, from: Data($0.utf8)) }
    }

    /// Forgets a server, the first one by default, on every device when synced. Each device ends
    /// its own session. A permanent token stays valid on the server: it is the user's, not one
    /// this app created.
    func signOut(_ account: AudiobookShelfAccount? = nil) {
        guard let account = account ?? primary else { return }
        Keychain.set(nil, for: account.tokenKey)
        // A device on an older version reads the first server's token there.
        if account.id == primary?.id { Keychain.set(nil, for: Self.legacyTokenKey) }
        endSession(of: account)
        accounts.removeAll { $0.id == account.id }
        forgetHeaders(of: account)
        tokens[account.id] = nil
        legacyTokens[account.id] = nil
        saveAccounts()
        if browsingAccountID == account.id { browsingAccountID = nil }
        WatchSyncService.shared.sendServerAccount()
        AudiobookShelfCatalog.shared.forget(account.id)
        // Covers are cached by item, not by server: keep them while another server is in.
        if accounts.isEmpty { AudiobookShelfImages.forget() }
    }

    /// Writes the accounts, and mirrors the first into the single-account keys for devices on an
    /// older version. The address and username stay after a sign-out, to fill the form again.
    func saveAccounts() {
        let defaults = UserDefaults.standard
        defaults.set(try? JSONEncoder().encode(accounts), forKey: Self.accountsKey)
        if let primary {
            defaults.set(primary.server.absoluteString, forKey: Defaults.server)
            defaults.set(primary.username, forKey: Defaults.username)
            defaults.set(primary.library, forKey: Defaults.library)
        } else {
            defaults.removeObject(forKey: Defaults.library)
        }
        // Never cleared just because this device has no token for the first server yet: the
        // key may hold the only copy of it, and a delete reaches every device through iCloud.
        if let legacyToken {
            Keychain.set(legacyToken, for: Self.legacyTokenKey, synchronizable: syncsAccount)
        } else if accounts.isEmpty {
            Keychain.set(nil, for: Self.legacyTokenKey)
        }
    }
}

// MARK: - Which server an item lives on
extension AudiobookShelfService {
    /// Server ids by item, from the records. Memoised per `linksVersion`, like `libraryBooks`.
    var itemServers: [String: String] {
        let version = linksVersion
        if let cached = itemServersCache, cached.version == version { return cached.servers }
        guard SwiftDataController.shared.isLoaded else { return [:] }
        let records = (try? SwiftDataController.shared.context.fetch(FetchDescriptor<AudiobookShelfItemServerModel>())) ?? []
        let servers = Dictionary(records.map { ($0.itemID, $0.serverID) }) { first, _ in first }
        itemServersCache = (version, servers)
        return servers
    }

    /// Links a Library audiobook to a server item and records the item's server. Saving is the
    /// caller's.
    static func insertLink(audiobookID: UUID, itemID: String, serverID: String?, context: ModelContext) {
        context.insert(AudiobookShelfLinkModel(audiobookID: audiobookID, itemID: itemID))
        if let serverID { recordServer(serverID, of: itemID, context: context) }
    }

    static func recordServer(_ serverID: String, of itemID: String, context: ModelContext) {
        let known = FetchDescriptor<AudiobookShelfItemServerModel>(predicate: #Predicate { $0.itemID == itemID })
        guard (try? context.fetchCount(known)) == 0 else { return }
        context.insert(AudiobookShelfItemServerModel(itemID: itemID, serverID: serverID))
    }

    /// Links made before several servers, or by a device on an older version, belong to the
    /// first server: the only one there was. Two devices doing this write the same pairs.
    func backfillItemServers() {
        guard let primary, SwiftDataController.shared.isLoaded else { return }
        let context = SwiftDataController.shared.context
        let known = Set(((try? context.fetch(FetchDescriptor<AudiobookShelfItemServerModel>())) ?? []).map(\.itemID))
        let missing = Set(Self.links().map(\.itemID)).subtracting(known)
        guard !missing.isEmpty else { return }
        for item in missing {
            context.insert(AudiobookShelfItemServerModel(itemID: item, serverID: primary.id))
        }
        SwiftDataController.shared.save()
        linksDidChange()
    }
}
