import Foundation
import SequelerCore

/// Pure SQL generation for MySQL/MariaDB, ported from Sequeler's `MySQL.vala`.
/// Identifiers are quoted with backticks (MySQL standard); inner backticks doubled.
public struct MySQLSQL: Sendable {
    public init() {}

    public func quotedIdentifier(_ name: String) -> String {
        "`" + name.replacingOccurrences(of: "`", with: "``") + "`"
    }

    public func quotedLiteral(_ value: String) -> String {
        "'" + value.replacingOccurrences(of: "'", with: "''") + "'"
    }

    /// Original: `SHOW SCHEMAS`
    public func showSchemaSQL() -> String {
        "SHOW SCHEMAS"
    }

    /// Original: `SELECT table_name, table_rows FROM information_schema.TABLES WHERE TABLE_SCHEMA = '%s' ORDER BY table_name ASC`
    public func tableListSQL(schema: String) -> String {
        "SELECT table_name, table_rows FROM information_schema.TABLES WHERE TABLE_SCHEMA = \(quotedLiteral(schema)) ORDER BY table_name ASC"
    }

    /// Original: full column metadata from information_schema.COLUMNS filtered by DATABASE().
    public func tableStructureSQL(table: String, orderBy: String?, sort: SortDirection) -> String {
        var sql = """
        SELECT COLUMN_NAME, ORDINAL_POSITION, COLUMN_DEFAULT, IS_NULLABLE, CHARACTER_SET_NAME, \
        COLLATION_NAME, COLUMN_TYPE, COLUMN_KEY, EXTRA, COLUMN_COMMENT \
        FROM information_schema.COLUMNS WHERE table_name = \(quotedLiteral(table)) AND table_schema = DATABASE()
        """
        if let orderBy {
            sql += " ORDER BY \(quotedIdentifier(orderBy)) \(sort.rawValue)"
        }
        return sql
    }

    /// Original: `SELECT * FROM %s` with optional ORDER BY and LIMIT/OFFSET.
    public func tableContentSQL(table: String, orderBy: String?, sort: SortDirection, page: Int, limit: Int) -> String {
        var sql = "SELECT * FROM \(quotedIdentifier(table))"
        if let orderBy {
            sql += " ORDER BY \(quotedIdentifier(orderBy)) \(sort.rawValue)"
        }
        if limit > 0 {
            sql += " LIMIT \(limit)"
            if page > 1 { sql += " OFFSET \(limit * (page - 1))" }
        }
        return sql
    }

    /// Foreign keys, with readable column names consistent across engines.
    public func tableRelationsSQL(table: String, schema: String, orderBy: String?, sort: SortDirection) -> String {
        var sql = """
        SELECT COLUMN_NAME AS `Column`, REFERENCED_TABLE_NAME AS `References Table`, \
        REFERENCED_COLUMN_NAME AS `References Column`, CONSTRAINT_NAME AS `Constraint` \
        FROM information_schema.KEY_COLUMN_USAGE \
        WHERE TABLE_NAME = \(quotedLiteral(table)) AND TABLE_SCHEMA = \(quotedLiteral(schema)) \
        AND REFERENCED_TABLE_NAME IS NOT NULL
        """
        if let orderBy {
            sql += " ORDER BY \(quotedIdentifier(orderBy)) \(sort.rawValue)"
        }
        return sql
    }

    /// Original: `RENAME TABLE %s TO %s`
    public func editTableNameSQL(from oldName: String, to newName: String) -> String {
        "RENAME TABLE \(quotedIdentifier(oldName)) TO \(quotedIdentifier(newName))"
    }

    /// Original: `CREATE DATABASE %s`
    public func createDatabaseSQL(name: String) -> String {
        "CREATE DATABASE \(quotedIdentifier(name))"
    }

    /// Original: `DROP DATABASE %s`
    public func deleteDatabaseSQL(name: String) -> String {
        "DROP DATABASE \(quotedIdentifier(name))"
    }

    /// ALL foreign keys in the schema (for the ERD): source_table, source_column,
    /// target_table, target_column.
    public func allRelationsSQL(schema: String) -> String {
        """
        SELECT TABLE_NAME AS `source_table`, COLUMN_NAME AS `source_column`, \
        REFERENCED_TABLE_NAME AS `target_table`, REFERENCED_COLUMN_NAME AS `target_column` \
        FROM information_schema.KEY_COLUMN_USAGE \
        WHERE TABLE_SCHEMA = \(quotedLiteral(schema)) AND REFERENCED_TABLE_NAME IS NOT NULL
        """
    }
}
