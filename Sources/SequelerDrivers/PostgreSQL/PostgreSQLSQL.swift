import Foundation
import SequelerCore

/// Pure SQL generation for PostgreSQL, ported from Sequeler's `PostgreSQL.vala`.
/// Identifiers are double-quoted (Postgres standard) with inner quotes doubled.
public struct PostgreSQLSQL: Sendable {
    public init() {}

    public func quotedIdentifier(_ name: String) -> String {
        "\"" + name.replacingOccurrences(of: "\"", with: "\"\"") + "\""
    }

    public func quotedLiteral(_ value: String) -> String {
        "'" + value.replacingOccurrences(of: "'", with: "''") + "'"
    }

    /// Original: `SELECT schema_name FROM information_schema.schemata`
    public func showSchemaSQL() -> String {
        "SELECT schema_name FROM information_schema.schemata"
    }

    /// Original: lists user tables from pg_class, excluding system schemas.
    /// The original ignored the schema parameter, so we do too (public tables).
    public func tableListSQL() -> String {
        "SELECT relname, reltuples FROM pg_class C LEFT JOIN pg_namespace N ON (N.oid = C.relnamespace) WHERE nspname NOT IN ('pg_catalog', 'information_schema') AND relkind='r' ORDER BY relname ASC;"
    }

    /// Column metadata for a table. The original used `SELECT *` which returns
    /// ~40 information_schema columns; we select only the useful ones so the
    /// Structure tab shows real fields, not Postgres internals.
    public func tableStructureSQL(table: String, orderBy: String?, sort: SortDirection) -> String {
        var sql = """
        SELECT column_name AS "Name", data_type AS "Type", is_nullable AS "Nullable", \
        column_default AS "Default", character_maximum_length AS "Length", ordinal_position AS "Position" \
        FROM information_schema.COLUMNS WHERE table_name=\(quotedLiteral(table)) \
        ORDER BY ordinal_position
        """
        if let orderBy {
            sql = """
            SELECT column_name AS "Name", data_type AS "Type", is_nullable AS "Nullable", \
            column_default AS "Default", character_maximum_length AS "Length", ordinal_position AS "Position" \
            FROM information_schema.COLUMNS WHERE table_name=\(quotedLiteral(table)) \
            ORDER BY \(quotedIdentifier(orderBy)) \(sort.rawValue)
            """
        }
        return sql
    }

    /// Original: `SELECT * FROM  "%s"` with optional ORDER BY and LIMIT/OFFSET.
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
    ///
    /// Note: in PostgreSQL, user tables live in a schema (usually `public`), NOT
    /// in the database name. The `schema` param passed by the app is the database
    /// name, which would match nothing — so we filter by excluding system schemas
    /// instead, which reliably finds FKs regardless of the schema's name.
    public func tableRelationsSQL(table: String, schema: String, orderBy: String?, sort: SortDirection) -> String {
        var sql = """
        SELECT kcu.column_name AS "Column", ccu.table_name AS "References Table", \
        ccu.column_name AS "References Column", tc.constraint_name AS "Constraint" \
        FROM information_schema.table_constraints tc \
        JOIN information_schema.key_column_usage kcu ON tc.constraint_name = kcu.constraint_name \
        AND tc.table_schema = kcu.table_schema \
        JOIN information_schema.constraint_column_usage ccu ON ccu.constraint_name = tc.constraint_name \
        WHERE tc.constraint_type = 'FOREIGN KEY' AND tc.table_name=\(quotedLiteral(table)) \
        AND tc.table_schema NOT IN ('pg_catalog', 'information_schema')
        """
        if let orderBy {
            sql += " ORDER BY \(quotedIdentifier(orderBy)) \(sort.rawValue)"
        }
        return sql
    }

    /// Original: `ALTER TABLE "%s" RENAME TO "%s"`
    public func editTableNameSQL(from oldName: String, to newName: String) -> String {
        "ALTER TABLE \(quotedIdentifier(oldName)) RENAME TO \(quotedIdentifier(newName))"
    }

    /// PostgreSQL: original left these empty (not supported from client).
    public func createDatabaseSQL(name: String) -> String { "" }
    public func deleteDatabaseSQL(name: String) -> String { "" }

    /// ALL foreign keys in the schema (for the ERD): source_table, source_column,
    /// target_table, target_column. Excludes system schemas.
    public func allRelationsSQL(schema: String) -> String {
        """
        SELECT tc.table_name AS "source_table", kcu.column_name AS "source_column", \
        ccu.table_name AS "target_table", ccu.column_name AS "target_column" \
        FROM information_schema.table_constraints tc \
        JOIN information_schema.key_column_usage kcu ON tc.constraint_name = kcu.constraint_name \
        AND tc.table_schema = kcu.table_schema \
        JOIN information_schema.constraint_column_usage ccu ON ccu.constraint_name = tc.constraint_name \
        WHERE tc.constraint_type = 'FOREIGN KEY' \
        AND tc.table_schema NOT IN ('pg_catalog', 'information_schema')
        """
    }

}
