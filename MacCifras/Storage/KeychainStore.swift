import Foundation
import Security

public enum KeychainStoreError: LocalizedError, Sendable {
    case unexpectedStatus(OSStatus)

    public var errorDescription: String? {
        switch self {
        case .unexpectedStatus(let status):
            return "Keychain status \(status)."
        }
    }
}

/// Minimal Keychain wrapper for Spotify tokens (sandboxed Mac app).
///
/// Uses the data-protection keychain so the app does not trigger the legacy
/// "wants to use your confidential information" login-keychain prompts.
public struct KeychainStore: Sendable {
    private let service: String

    public init(service: String = "br.com.maccifras.spotify") {
        self.service = service
    }

    public func set(_ value: String, forKey key: String) throws {
        let data = Data(value.utf8)
        var query = baseQuery(account: key)
        query[kSecUseDataProtectionKeychain as String] = true

        let update: [String: Any] = [kSecValueData as String: data]
        let updateStatus = SecItemUpdate(query as CFDictionary, update as CFDictionary)
        if updateStatus == errSecSuccess { return }
        if updateStatus != errSecItemNotFound {
            throw KeychainStoreError.unexpectedStatus(updateStatus)
        }

        var add = query
        add[kSecValueData as String] = data
        add[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlock
        let addStatus = SecItemAdd(add as CFDictionary, nil)
        guard addStatus == errSecSuccess else {
            throw KeychainStoreError.unexpectedStatus(addStatus)
        }
    }

    public func string(forKey key: String) throws -> String? {
        if let value = try copyString(forKey: key, dataProtection: true) {
            return value
        }
        // Legacy items written before data-protection migration.
        guard let legacy = try copyString(forKey: key, dataProtection: false) else {
            return nil
        }
        try? set(legacy, forKey: key)
        removeLegacy(forKey: key)
        return legacy
    }

    public func remove(forKey key: String) {
        var protected = baseQuery(account: key)
        protected[kSecUseDataProtectionKeychain as String] = true
        SecItemDelete(protected as CFDictionary)
        removeLegacy(forKey: key)
    }

    public func removeAll(keys: [String]) {
        for key in keys {
            remove(forKey: key)
        }
    }

    // MARK: - Private

    private func baseQuery(account: String) -> [String: Any] {
        [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
        ]
    }

    private func copyString(forKey key: String, dataProtection: Bool) throws -> String? {
        var query = baseQuery(account: key)
        query[kSecReturnData as String] = true
        query[kSecMatchLimit as String] = kSecMatchLimitOne
        if dataProtection {
            query[kSecUseDataProtectionKeychain as String] = true
        }
        var item: CFTypeRef?
        let status = SecItemCopyMatching(query as CFDictionary, &item)
        if status == errSecItemNotFound { return nil }
        guard status == errSecSuccess, let data = item as? Data else {
            throw KeychainStoreError.unexpectedStatus(status)
        }
        return String(data: data, encoding: .utf8)
    }

    private func removeLegacy(forKey key: String) {
        SecItemDelete(baseQuery(account: key) as CFDictionary)
    }
}
