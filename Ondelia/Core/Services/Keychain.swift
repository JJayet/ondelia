import Foundation
import os
import Security

/// Minimal string store for credentials.
///
/// Not `UserDefaults`: that is a plain plist in the app container and it lands in every
/// unencrypted backup. An API token belongs in the keychain.
enum Keychain {
    private static func query(_ key: String) -> [String: Any] {
        [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: "io.jayet.Isora",
            kSecAttrAccount as String: key,
            // Reads and deletes match either kind, so a key can move between the two.
            kSecAttrSynchronizable as String: kSecAttrSynchronizableAny
        ]
    }

    static func get(_ key: String) -> String? {
        var query = query(key)
        query[kSecReturnData as String] = true
        query[kSecMatchLimit as String] = kSecMatchLimitOne

        var result: CFTypeRef?
        guard SecItemCopyMatching(query as CFDictionary, &result) == errSecSuccess,
              let data = result as? Data else { return nil }
        return String(data: data, encoding: .utf8)
    }

    /// Writes `value`, or removes the item when it is nil or empty.
    ///
    /// `synchronizable` puts it in iCloud Keychain, so the user's other devices get it too, and
    /// removing it there removes it everywhere.
    ///
    /// Written over what is there rather than after deleting it: a write that failed used to
    /// lose the credential it was replacing.
    static func set(_ value: String?, for key: String, synchronizable: Bool = false) {
        guard let value, !value.isEmpty, let data = value.data(using: .utf8) else {
            SecItemDelete(query(key) as CFDictionary)
            return
        }

        let attributes: [String: Any] = [
            kSecValueData as String: data,
            // Background syncs run with the device locked, so `WhenUnlocked` would fail there.
            kSecAttrAccessible as String: kSecAttrAccessibleAfterFirstUnlock
        ]
        // Only an item of the same kind: the two kinds are separate items to the keychain.
        var item = query(key)
        item[kSecAttrSynchronizable as String] = synchronizable
        var status = SecItemUpdate(item as CFDictionary, attributes as CFDictionary)
        if status == errSecItemNotFound {
            status = SecItemAdd(item.merging(attributes) { $1 } as CFDictionary, nil)
        }
        guard status == errSecSuccess else {
            // Never the value: it is an API token.
            Log.hardcover.error("Keychain write failed for \(key, privacy: .public), OSStatus \(status, privacy: .public)")
            return
        }
        // The key moved between this device and iCloud Keychain: `get` must not find the old one.
        var other = query(key)
        other[kSecAttrSynchronizable as String] = !synchronizable
        SecItemDelete(other as CFDictionary)
    }
}
