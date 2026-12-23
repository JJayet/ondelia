import Foundation
import NetworkSupport
import Synchronization

/// Extra HTTP headers the listener set for a server, for a reverse proxy that lets nobody in
/// without them (Cloudflare Access, for one).
///
/// Looked up by the server's address when a request is built, so nothing that talks to a server
/// has to carry them. They are secrets as often as not: kept in the keychain, never in defaults.
public enum AudiobookShelfHeaders {
    private static let byServer = Mutex<[String: [String: String]]>([:])
    /// Headers to use instead of the kept ones, while a sign-in is tried with them.
    @TaskLocal public static var trial: [String: String]?

    public static func set(_ headers: [String: String], for server: URL) {
        byServer.withLock { $0[origin(of: server)] = headers.isEmpty ? nil : headers }
    }

    public static func headers(for url: URL) -> [String: String] {
        trial ?? byServer.withLock { $0[origin(of: url)] ?? [:] }
    }

    public static func apply(to request: inout URLRequest) {
        guard let url = request.url else { return }
        for (name, value) in headers(for: url) { request.setValue(value, forHTTPHeaderField: name) }
    }

    private static func origin(of url: URL) -> String {
        "\(url.scheme?.lowercased() ?? "")://\(url.host()?.lowercased() ?? ""):\(url.port.map(String.init) ?? "")"
    }

    // MARK: - What the listener typed

    /// The app's own: a header set over one of these would break every request.
    private static let reserved: Set<String> = [
        "authorization", "accept", "connection", "content-length", "content-type", "cookie", "host", "range",
        "x-refresh-token", "x-return-tokens"
    ]

    /// Whether a request can carry a header of this name (RFC 9110 §5.6.2) without losing one of
    /// the app's own.
    public static func isUsable(name: String) -> Bool {
        let allowed = CharacterSet(charactersIn: "!#$%&'*+-.^_`|~").union(.init(charactersIn: "a"..."z"))
            .union(.init(charactersIn: "A"..."Z")).union(.init(charactersIn: "0"..."9"))
        return !name.isEmpty && name.unicodeScalars.allSatisfy(allowed.contains) && !reserved.contains(name.lowercased())
    }

    /// The pairs worth sending: trimmed, without the half-filled and the unusable.
    public static func usable(_ pairs: [(name: String, value: String)]) -> [String: String] {
        let trimmed = pairs.map {
            (name: $0.name.trimmingCharacters(in: .whitespacesAndNewlines),
             value: $0.value.trimmingCharacters(in: .whitespacesAndNewlines))
        }
        return Dictionary(
            trimmed.filter { isUsable(name: $0.name) && !$0.value.isEmpty && !$0.value.contains(where: \.isNewline) }
                .map { ($0.name, $0.value) },
            uniquingKeysWith: { $1 }
        )
    }

    // MARK: - Keychain

    public static func stored(under key: String) -> [String: String] {
        Keychain.get(key).flatMap { try? JSONDecoder().decode([String: String].self, from: Data($0.utf8)) } ?? [:]
    }

    public static func store(_ headers: [String: String], under key: String, synchronizable: Bool = false) {
        let encoded = headers.isEmpty ? nil : (try? JSONEncoder().encode(headers)).flatMap { String(data: $0, encoding: .utf8) }
        Keychain.set(encoded, for: key, synchronizable: synchronizable)
    }
}
