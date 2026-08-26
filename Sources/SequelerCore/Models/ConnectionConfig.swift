import Foundation
import SwiftData

/// Persistent configuration for a saved database connection.
/// Passwords are NOT stored here — they live in Keychain, keyed by `id`.
@Model
public final class ConnectionConfig {
    /// Unique identifier (used as Keychain key for passwords).
    @Attribute(.unique) public var id: UUID
    /// Human-readable name shown in the library.
    public var title: String
    /// Engine type.
    public var kind: DatabaseKind
    /// Hex color string for the library indicator (e.g. "#FF5733").
    public var color: String
    /// Host address (ignored for SQLite).
    public var host: String
    /// Port number (ignored for SQLite).
    public var port: Int
    /// Database name (ignored for SQLite).
    public var databaseName: String
    /// Username (ignored for SQLite).
    public var username: String
    /// Whether to use SSL/TLS for the connection.
    public var useSSL: Bool
    /// File path for SQLite databases.
    public var filePath: String?
    /// Order in the library sidebar (for drag & drop reordering).
    public var sortOrder: Int

    // MARK: SSH Tunnel
    /// Whether this connection uses an SSH tunnel.
    public var hasSSH: Bool
    /// SSH host address.
    public var sshHost: String?
    /// SSH username.
    public var sshUsername: String?
    /// SSH port (default 22).
    public var sshPort: Int?
    /// Path to SSH identity file (private key).
    public var sshIdentityFile: String?
    /// Path to SSH public key file.
    public var sshPublicKeyFile: String?

    /// Creation date for ordering.
    public var createdAt: Date

    public init(
        id: UUID = UUID(),
        title: String = "New Connection",
        kind: DatabaseKind = .postgresql,
        color: String = "#3689E6",
        host: String = "127.0.0.1",
        port: Int = 5432,
        databaseName: String = "",
        username: String = "",
        useSSL: Bool = false,
        filePath: String? = nil,
        sortOrder: Int = 0,
        hasSSH: Bool = false,
        sshHost: String? = nil,
        sshUsername: String? = nil,
        sshPort: Int? = nil,
        sshIdentityFile: String? = nil,
        sshPublicKeyFile: String? = nil,
        createdAt: Date = Date()
    ) {
        self.id = id
        self.title = title
        self.kind = kind
        self.color = color
        self.host = host
        self.port = port
        self.databaseName = databaseName
        self.username = username
        self.useSSL = useSSL
        self.filePath = filePath
        self.sortOrder = sortOrder
        self.hasSSH = hasSSH
        self.sshHost = sshHost
        self.sshUsername = sshUsername
        self.sshPort = sshPort
        self.sshIdentityFile = sshIdentityFile
        self.sshPublicKeyFile = sshPublicKeyFile
        self.createdAt = createdAt
    }
}
