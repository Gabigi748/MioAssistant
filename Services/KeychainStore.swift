import Foundation
import Security

/// Thin wrapper around the iOS Keychain for small secrets (login token / password).
struct KeychainStore {
    static let shared = KeychainStore()

    /// Service identifier scoping our keychain items.
    private let service = "com.fish.mioassistant"

    /// Well-known keys.
    enum Key: String {
        case loginToken   // marker that the user has authenticated locally
        case password     // stored login password (260214) after first success
    }

    // MARK: - Public API

    @discardableResult
    func set(_ value: String, for key: Key) -> Bool {
        guard let data = value.data(using: .utf8) else { return false }
        // Remove any existing item first for a clean upsert.
        delete(key)
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: key.rawValue,
            kSecValueData as String: data,
            kSecAttrAccessible as String: kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
        ]
        return SecItemAdd(query as CFDictionary, nil) == errSecSuccess
    }

    func get(_ key: Key) -> String? {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: key.rawValue,
            kSecReturnData as String: true,
            kSecMatchLimit as String: kSecMatchLimitOne
        ]
        var result: AnyObject?
        let status = SecItemCopyMatching(query as CFDictionary, &result)
        guard status == errSecSuccess,
              let data = result as? Data,
              let string = String(data: data, encoding: .utf8) else {
            return nil
        }
        return string
    }

    @discardableResult
    func delete(_ key: Key) -> Bool {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: key.rawValue
        ]
        let status = SecItemDelete(query as CFDictionary)
        return status == errSecSuccess || status == errSecItemNotFound
    }

    // MARK: - Convenience

    /// True if a login marker has been stored (user previously authenticated).
    /// `self.` disambiguates the `get(_:)` method from the `get` accessor keyword.
    var isLoggedIn: Bool { self.get(.loginToken) != nil }

    /// Mark the user as authenticated and remember the password for FaceID unlock.
    func persistLogin(password: String) {
        set(password, for: .password)
        set("authenticated", for: .loginToken)
    }

    /// Clear all stored auth state (logout).
    func clearLogin() {
        delete(.loginToken)
        delete(.password)
    }
}
