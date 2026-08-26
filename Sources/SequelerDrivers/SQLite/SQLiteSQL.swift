import Foundation
import SequelerCore

/// Pure SQL generation for SQLite, ported from Sequeler's `SQLite.vala`.
///
/// Kept as a standalone value type (no connection) so the SQL strings can be
/// unit-tested without a live database. `SQLiteConnection` delegates to this.
///
/// Security improvement over the original: identifiers go through
/// `quotedIdentifier(_:)` (double-quoted, inner quotes doubled) instead of raw
/// `printf` interpolation, which was injection-prone in Sequeler.
public struct SQLiteSQL: Sendable {
    public init() {}

    /// SQLite quotes identifiers with double quotes; embedded double quotes are doubled.
    public func quotedIdentifier(_ name: String) -> String {
        "\"" + name.replacingOccurrences(of: "\"", with: "\"\"") + "\""
    }

    public func quotedLiteral(_ value: String) -> String {
        "'" + value.replacingOccurrences(of: "'", with: "''") + "'"
    }

    /// In SQLite the "schema" is the set of tables. Original:
    /// `SELECT name FROM sqlite_master WHERE type='table' ORDER BY name;`
    public func showSchemaSQL() -> String {
        "SELECT name FROM sqlite_master WHERE type='table' ORDER BY name;"
    }

    /// List of tables. Original used `SELECT COUNT(*) FROM %s` per table for the
    /// badge; we list names from sqlite_master and fetch counts separately.
    public func tableListSQL() -> String {
        "SELECT name FROM sqlite_master WHERE type='table' AND name NOT LIKE 'sqlite_%' ORDER BY name ASC;"
    }

    /// Row count for a single table (badge). Original: `SELECT COUNT(*) FROM %s`.
    public func rowCountSQL(table: String) -> String {
        "SELECT COUNT(*) FROM \(quotedIdentifier(table))"
    }

    /// Table structure. Original: `PRAGMA table_info('%s')`.
    public func tableStructureSQL(table: String) -> String {
        "PRAGMA table_info(\(quotedLiteral(table)))"
    }

    /// Table content with optional ordering and pagination.
    /// Original: `SELECT * FROM %s` (+ ORDER BY `col` dir) (+ LIMIT/OFFSET).
    public func tableContentSQL(
        table: String,
        orderBy: String?,
        sort: SortDirection,
        page: Int,
        limit: Int
    ) -> String {
        var sql = "SELECT * FROM \(quotedIdentifier(table))"
        if let orderBy {
            sql += " ORDER BY \(quotedIdentifier(orderBy)) \(sort.rawValue)"
        }
        if limit > 0 {
            sql += " LIMIT \(limit)"
            if page > 1 {
                sql += " OFFSET \(limit * (page - 1))"
            }
        }
        return sql
    }

    /// Foreign keys, presented with readable, consistent column names.
    /// Original used `PRAGMA foreign_key_list('%s')` which returns cryptic
    /// columns (id, seq, table, from, to, …); we query it as a table function
    /// and rename to match the other engines.
    public func tableRelationsSQL(table: String) -> String {
        """
        SELECT "from" AS "Column", "table" AS "References Table", \
        "to" AS "References Column", on_update AS "On Update", on_delete AS "On Delete" \
        FROM pragma_foreign_key_list(\(quotedLiteral(table)))
        """
    }

    /// Rename a table. Original: `ALTER TABLE %s RENAME TO %s`.
    public func editTableNameSQL(from oldName: String, to newName: String) -> String {
        "ALTER TABLE \(quotedIdentifier(oldName)) RENAME TO \(quotedIdentifier(newName))"
    }

    /// ALL foreign keys in the database (for the ERD): source_table,
    /// source_column, target_table, target_column. Joins sqlite_master with the
    /// pragma_foreign_key_list table-valued function so we get every FK at once.
    public func allRelationsSQL() -> String {
        """
        SELECT m.name AS "source_table", fk."from" AS "source_column", \
        fk."table" AS "target_table", fk."to" AS "target_column" \
        FROM sqlite_master m JOIN pragma_foreign_key_list(m.name) fk \
        WHERE m.type='table' AND m.name NOT LIKE 'sqlite_%' ORDER BY m.name
        """
    }
}
