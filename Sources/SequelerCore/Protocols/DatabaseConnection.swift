import Foundation

/// Errors thrown by database connections.
public enum DatabaseError: Error, Sendable {
    case notConnected
    case connectionFailed(String)
    case queryFailed(String)
    case invalidConfiguration(String)
    case unsupportedOperation(String)
}

/// The base contract every database engine must fulfil, regardless of whether
/// it speaks SQL. Implementations are `actor`s so connection state is isolated
/// and safe under Swift 6 strict concurrency.
///
/// This is intentionally engine-agnostic: a future document store (e.g. MongoDB)
/// could conform to `DatabaseConnection` without inheriting any SQL behaviour.
/// Relational engines additionally conform to `SQLDatabase`.
public protocol DatabaseConnection: Actor {
    /// Whether the connection is currently open.
    var isConnected: Bool { get }

    /// Open the connection. Throws `DatabaseError.connectionFailed` on failure.
    func connect() async throws

    /// Close the connection. Safe to call when already disconnected.
    func disconnect() async throws

    /// Validate credentials by opening and immediately closing a connection.
    /// Mirrors Sequeler's `test()` behaviour.
    func test() async throws

    /// List available schemas / databases (populates the sidebar dropdown).
    func listSchemas() async throws -> [String]

    /// List tables in the given schema (populates the sidebar table list).
    func listTables(in schema: String) async throws -> [TableInfo]

    /// Execute a query that returns rows (SELECT/SHOW/PRAGMA/etc.).
    func fetchRows(query: String, parameters: [SQLValue]) async throws -> QueryResult

    /// Execute a statement that does not return rows (INSERT/UPDATE/DELETE/DDL).
    /// Returns the number of affected rows.
    @discardableResult
    func execute(statement: String, parameters: [SQLValue]) async throws -> Int
}

public extension DatabaseConnection {
    /// Convenience overload for parameter-less queries.
    func fetchRows(query: String) async throws -> QueryResult {
        try await fetchRows(query: query, parameters: [])
    }

    /// Convenience overload for parameter-less statements.
    @discardableResult
    func execute(statement: String) async throws -> Int {
        try await execute(statement: statement, parameters: [])
    }
}
