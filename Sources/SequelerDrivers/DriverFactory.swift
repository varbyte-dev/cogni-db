import Foundation
import SequelerCore

/// Creates the appropriate `DatabaseConnection` for a given connection config.
///
/// Phase 1: SQLite. Phase 2: PostgreSQL, MySQL/MariaDB.
public enum DriverFactory {
    /// Build a connection. `password` is resolved from Keychain by the caller
    /// (network engines only; SQLite ignores it).
    public static func makeConnection(
        for config: ConnectionConfig,
        password: String? = nil
    ) throws -> any DatabaseConnection {
        switch config.kind {
        case .sqlite:
            guard let path = config.filePath, !path.isEmpty else {
                throw DatabaseError.invalidConfiguration("SQLite requires a file path")
            }
            return SQLiteConnection(filePath: path)

        case .postgresql:
            return PostgreSQLConnection(
                host: config.host,
                port: config.port,
                username: config.username,
                password: password,
                database: config.databaseName,
                useTLS: config.useSSL
            )

        case .mysql, .mariadb:
            return MySQLConnection(
                host: config.host,
                port: config.port,
                username: config.username,
                password: password,
                database: config.databaseName,
                useTLS: config.useSSL
            )
        }
    }
}
