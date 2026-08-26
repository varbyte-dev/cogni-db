import Foundation
import SwiftData

/// Persists saved connections using SwiftData, and their passwords via Keychain.
///
/// Replaces Sequeler's `Settings` CRUD over the GSettings `saved-connections`
/// array. Connection metadata goes to SwiftData; secrets go to Keychain.
@MainActor
public final class ConnectionStore {
    private let context: ModelContext
    private let keychain: KeychainService

    public init(context: ModelContext, keychain: KeychainService = KeychainService()) {
        self.context = context
        self.keychain = keychain
    }

    /// Build the SwiftData schema for the app. The app target passes this to its
    /// `ModelContainer`.
    public static var schema: Schema {
        Schema([ConnectionConfig.self])
    }

    // MARK: Queries

    /// Fetch all saved connections ordered by their sidebar sort order.
    public func allConnections() throws -> [ConnectionConfig] {
        let descriptor = FetchDescriptor<ConnectionConfig>(
            sortBy: [SortDescriptor(\.sortOrder), SortDescriptor(\.createdAt)]
        )
        return try context.fetch(descriptor)
    }

    // MARK: Mutations

    /// Add a new connection, optionally storing its password in Keychain.
    public func add(_ config: ConnectionConfig, password: String? = nil, sshPassword: String? = nil) throws {
        config.sortOrder = (try? allConnections().count) ?? 0
        context.insert(config)
        try context.save()
        try persistSecrets(for: config, password: password, sshPassword: sshPassword)
    }

    /// Persist edits to an existing connection.
    public func update(_ config: ConnectionConfig, password: String? = nil, sshPassword: String? = nil) throws {
        try context.save()
        try persistSecrets(for: config, password: password, sshPassword: sshPassword)
    }

    /// Delete a connection and its secrets.
    public func delete(_ config: ConnectionConfig) throws {
        let id = config.id.uuidString
        context.delete(config)
        try context.save()
        try? keychain.deletePasswords(for: id)
    }

    /// Delete every saved connection and all secrets.
    public func deleteAll() throws {
        let all = try allConnections()
        for config in all {
            let id = config.id.uuidString
            context.delete(config)
            try? keychain.deletePasswords(for: id)
        }
        try context.save()
    }

    /// Duplicate a connection, appending "(copy)" to its title.
    public func duplicate(_ config: ConnectionConfig) throws {
        let copy = ConnectionConfig(
            title: "\(config.title) (copy)",
            kind: config.kind,
            color: config.color,
            host: config.host,
            port: config.port,
            databaseName: config.databaseName,
            username: config.username,
            useSSL: config.useSSL,
            filePath: config.filePath,
            hasSSH: config.hasSSH,
            sshHost: config.sshHost,
            sshUsername: config.sshUsername,
            sshPort: config.sshPort,
            sshIdentityFile: config.sshIdentityFile,
            sshPublicKeyFile: config.sshPublicKeyFile
        )
        let original = config.id.uuidString
        let password = try? keychain.password(for: original)
        let sshPassword = try? keychain.sshPassword(for: original)
        try add(copy, password: password ?? nil, sshPassword: sshPassword ?? nil)
    }

    /// Reorder connections after a drag & drop in the library.
    public func reorder(_ configs: [ConnectionConfig]) throws {
        for (index, config) in configs.enumerated() {
            config.sortOrder = index
        }
        try context.save()
    }

    // MARK: Secret helpers

    private func persistSecrets(for config: ConnectionConfig, password: String?, sshPassword: String?) throws {
        guard !config.kind.isFileBased else { return } // SQLite has no password
        let id = config.id.uuidString
        if let password { try keychain.setPassword(password, for: id) }
        if let sshPassword { try keychain.setSSHPassword(sshPassword, for: id) }
    }

    /// Retrieve the stored password for a connection.
    public func password(for config: ConnectionConfig) -> String? {
        try? keychain.password(for: config.id.uuidString) ?? nil
    }

    /// Retrieve the stored SSH password for a connection.
    public func sshPassword(for config: ConnectionConfig) -> String? {
        try? keychain.sshPassword(for: config.id.uuidString) ?? nil
    }
}
