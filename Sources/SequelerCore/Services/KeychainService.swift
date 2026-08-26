import Foundation
import Security

/// Stores connection passwords in the macOS Keychain.
///
/// Replaces Sequeler's libsecret usage. The original keyed secrets by a numeric
/// `id`, and SSH passwords by `id + "9999"`. Here we key by the connection's
/// UUID string, and SSH passwords by `"<uuid>.ssh"`, using a per-app service.
public struct KeychainService: Sendable {
    /// The Keychain service name (namespaces all of this app's secrets).
    private let service: String

    public init(service: String = "io.varbyte.cognidb") {
        self.service = service
    }

    // MARK: Public API

    /// Store (or update) the password for a connection.
    public func setPassword(_ password: String, for account: String) throws {
        try set(password, account: account)
    }

    /// Store (or update) the SSH password for a connection.
    public func setSSHPassword(_ password: String, for connectionID: String) throws {
        try set(password, account: sshAccount(connectionID))
    }

    /// Retrieve the password for a connection. Returns nil if not found.
    public func password(for account: String) throws -> String? {
        try get(account: account)
    }

    /// Retrieve the SSH password for a connection. Returns nil if not found.
    public func sshPassword(for connectionID: String) throws -> String? {
        try get(account: sshAccount(connectionID))
    }

    /// Delete both the password and SSH password for a connection.
    public func deletePasswords(for connectionID: String) throws {
        try delete(account: connectionID)
        try delete(account: sshAccount(connectionID))
    }

    // MARK: AI API key

    /// Fixed account name for the AI provider API key (single key per app/user).
    private var aiAccount: String { "ai.api-key" }

    /// Store (or clear if empty) the AI provider API key.
    public func setAIKey(_ key: String) throws {
        if key.isEmpty {
            try delete(account: aiAccount)
        } else {
            try set(key, account: aiAccount)
        }
    }

    /// Retrieve the AI provider API key, or nil if not set.
    public func aiKey() throws -> String? {
        try get(account: aiAccount)
    }

    // MARK: Errors

    public enum KeychainError: Error, Sendable {
        case unexpectedStatus(OSStatus)
        case dataEncodingFailed
    }

    // MARK: Private helpers

    private func sshAccount(_ connectionID: String) -> String { "\(connectionID).ssh" }

    private func baseQuery(account: String) -> [String: Any] {
        [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account
        ]
    }

    private func set(_ password: String, account: String) throws {
        guard let data = password.data(using: .utf8) else {
            throw KeychainError.dataEncodingFailed
        }
        // Delete any existing item first, then add fresh (simplest upsert).
        try delete(account: account)

        var query = baseQuery(account: account)
        query[kSecValueData as String] = data
        let status = SecItemAdd(query as CFDictionary, nil)
        guard status == errSecSuccess else {
            throw KeychainError.unexpectedStatus(status)
        }
    }

    private func get(account: String) throws -> String? {
        var query = baseQuery(account: account)
        query[kSecReturnData as String] = true
        query[kSecMatchLimit as String] = kSecMatchLimitOne

        var item: CFTypeRef?
        let status = SecItemCopyMatching(query as CFDictionary, &item)
        if status == errSecItemNotFound { return nil }
        guard status == errSecSuccess else {
            throw KeychainError.unexpectedStatus(status)
        }
        guard let data = item as? Data, let string = String(data: data, encoding: .utf8) else {
            return nil
        }
        return string
    }

    private func delete(account: String) throws {
        let status = SecItemDelete(baseQuery(account: account) as CFDictionary)
        guard status == errSecSuccess || status == errSecItemNotFound else {
            throw KeychainError.unexpectedStatus(status)
        }
    }
}
