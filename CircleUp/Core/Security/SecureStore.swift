import Foundation
import Security

protocol SecureStore: Sendable {
    func set(_ value: String, for key: String) throws
    func get(_ key: String) -> String?
    func remove(_ key: String)
}

/// Keychain-backed store (tokens/session markers must never go to UserDefaults).
struct KeychainStore: SecureStore {
    var service = Bundle.main.bundleIdentifier ?? "CircleUp"

    func set(_ value: String, for key: String) throws {
        remove(key)
        let attrs: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: key,
            kSecValueData as String: Data(value.utf8),
            kSecAttrAccessible as String: kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly,
        ]
        guard SecItemAdd(attrs as CFDictionary, nil) == errSecSuccess else { throw AppError.unknown }
    }

    func get(_ key: String) -> String? {
        let q: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: service,
            kSecAttrAccount as String: key, kSecReturnData as String: true, kSecMatchLimit as String: kSecMatchLimitOne,
        ]
        var out: AnyObject?
        guard SecItemCopyMatching(q as CFDictionary, &out) == errSecSuccess, let d = out as? Data else { return nil }
        return String(data: d, encoding: .utf8)
    }

    func remove(_ key: String) {
        SecItemDelete([kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: service, kSecAttrAccount as String: key] as CFDictionary)
    }
}

final class InMemorySecureStore: SecureStore, @unchecked Sendable {
    private let lock = NSLock()
    private var items: [String: String] = [:]
    func set(_ value: String, for key: String) throws { lock.withLock { items[key] = value } }
    func get(_ key: String) -> String? { lock.withLock { items[key] } }
    func remove(_ key: String) { lock.withLock { items[key] = nil } }
}
