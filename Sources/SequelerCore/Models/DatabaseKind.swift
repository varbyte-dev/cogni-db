import Foundation

/// Supported database engines.
public enum DatabaseKind: String, Codable, CaseIterable, Sendable {
    case mysql = "MySQL"
    case mariadb = "MariaDB"
    case postgresql = "PostgreSQL"
    case sqlite = "SQLite"

    /// Default connection port for network-based engines.
    public var defaultPort: Int? {
        switch self {
        case .mysql, .mariadb: return 3306
        case .postgresql: return 5432
        case .sqlite: return nil
        }
    }

    /// Whether this engine supports CREATE/DROP DATABASE from the client.
    public var supportsDatabaseManagement: Bool {
        switch self {
        case .mysql, .mariadb: return true
        case .postgresql, .sqlite: return false
        }
    }

    /// Whether this engine requires a file path instead of host/port.
    public var isFileBased: Bool {
        self == .sqlite
    }
}
