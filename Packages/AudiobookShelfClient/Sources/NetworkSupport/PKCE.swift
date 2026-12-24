import CryptoKit
import Foundation

/// The secrets of an OAuth sign-in without a client secret (RFC 7636): only whoever started it
/// can finish it.
public enum PKCE {
    /// `BASE64URL(SHA256(ASCII(verifier)))`, §4.2.
    public static func challenge(for verifier: String) -> String {
        base64URL(Data(SHA256.hash(data: Data(verifier.utf8))))
    }

    /// 32 bytes from the system's secure generator.
    public static func randomToken() -> String {
        base64URL(Data((0..<32).map { _ in UInt8.random(in: .min ... .max) }))
    }

    private static func base64URL(_ data: Data) -> String {
        data.base64EncodedString()
            .replacingOccurrences(of: "+", with: "-")
            .replacingOccurrences(of: "/", with: "_")
            .replacingOccurrences(of: "=", with: "")
    }
}
