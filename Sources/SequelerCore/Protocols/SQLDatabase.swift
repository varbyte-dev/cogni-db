import Foundation

/// Sort direction for table content / structure queries.
public enum SortDirection: String, Sendable {
    case ascending = "ASC"
    case descending = "DESC"
}

/// Contract for relational (SQL-speaking) engines. Adds SQL-generation methods
/// on top of `DatabaseConnection`.
///
/// The SQL strings produced here are ported almost verbatim from Sequeler's
/// `Services/Types/*.vala`, with one deliberate improvement: identifiers are
/// passed through `quotedIdentifier(_:)` instead of raw `printf` interpolation,
/// closing the SQL-injection hole present in the original.
public protocol SQLDatabase: DatabaseConnection {
    // MARK: Schema / table discovery
    nonisolated func showSchemaSQL() -> String
    nonisolated func tableListSQL(schema: String) -> String
    nonisolated func tableStructureSQL(table: String, orderBy: String?, sort: SortDirection) -> String
    nonisolated func tableContentSQL(table: String, orderBy: String?, sort: SortDirection, page: Int, limit: Int) -> String
    nonisolated func tableRelationsSQL(table: String, schema: String, orderBy: String?, sort: SortDirection) -> String

    // MARK: Mutations
    nonisolated func editTableNameSQL(from oldName: String, to newName: String) -> String
    nonisolated func createDatabaseSQL(name: String) -> String
    nonisolated func deleteDatabaseSQL(name: String) -> String

    /// SQL that returns ALL foreign keys in the schema at once, for the ERD.
    /// Result columns (in order): source_table, source_column, target_table, target_column.
    nonisolated func allRelationsSQL(schema: String) -> String

    /// Quote/escape an identifier (table or column name) for safe interpolation.
    /// Identifiers cannot be bound as parameters, so each engine quotes them
    /// according to its own rules (backticks, double quotes, etc.).
    nonisolated func quotedIdentifier(_ name: String) -> String

    /// Quote/escape a string literal for safe interpolation where binding is not
    /// possible (e.g. inside information_schema filters on some engines).
    nonisolated func quotedLiteral(_ value: String) -> String
}

public extension SQLDatabase {
    /// Default literal quoting: single-quote with doubled inner quotes.
    nonisolated func quotedLiteral(_ value: String) -> String {
        "'" + value.replacingOccurrences(of: "'", with: "''") + "'"
    }
}
