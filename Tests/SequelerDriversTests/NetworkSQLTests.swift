import Testing
import SequelerCore
@testable import SequelerDrivers

@Suite("PostgreSQL SQL generation")
struct PostgreSQLSQLTests {
    let sql = PostgreSQLSQL()

    @Test("Schema query uses information_schema.schemata")
    func schema() {
        #expect(sql.showSchemaSQL() == "SELECT schema_name FROM information_schema.schemata")
    }

    @Test("Table list uses pg_class and excludes system schemas")
    func tableList() {
        let out = sql.tableListSQL()
        #expect(out.contains("pg_class"))
        #expect(out.contains("pg_catalog"))
        #expect(out.contains("relkind='r'"))
    }

    @Test("Content uses double-quoted identifiers")
    func content() {
        let out = sql.tableContentSQL(table: "users", orderBy: "id", sort: .descending, page: 2, limit: 50)
        #expect(out == "SELECT * FROM \"users\" ORDER BY \"id\" DESC LIMIT 50 OFFSET 50")
    }

    @Test("Structure selects useful columns only, not SELECT *")
    func structure() {
        let out = sql.tableStructureSQL(table: "users", orderBy: nil, sort: .ascending)
        #expect(out.contains("column_name"))
        #expect(out.contains("data_type"))
        #expect(out.contains("is_nullable"))
        #expect(out.contains("WHERE table_name='users'"))
        // Must NOT be a wildcard select (that returned ~40 metadata columns).
        #expect(!out.contains("SELECT *"))
    }

    @Test("Relations query finds foreign keys regardless of schema name")
    func relations() {
        let out = sql.tableRelationsSQL(table: "orders", schema: "mydb", orderBy: nil, sort: .ascending)
        #expect(out.contains("FOREIGN KEY"))
        #expect(out.contains("tc.table_name='orders'"))
        // Filters by excluding system schemas (not by the DB name, which would
        // match nothing since PG tables live in 'public').
        #expect(out.contains("NOT IN ('pg_catalog', 'information_schema')"))
        #expect(out.contains("\"Column\""))
        #expect(out.contains("\"References Table\""))
    }

    @Test("Literal quoting prevents injection")
    func literalEscaping() {
        #expect(sql.quotedLiteral("O'Brien") == "'O''Brien'")
    }
}

@Suite("MySQL SQL generation")
struct MySQLSQLTests {
    let sql = MySQLSQL()

    @Test("Schema query is SHOW SCHEMAS")
    func schema() {
        #expect(sql.showSchemaSQL() == "SHOW SCHEMAS")
    }

    @Test("Table list filters by schema literal")
    func tableList() {
        let out = sql.tableListSQL(schema: "mydb")
        #expect(out == "SELECT table_name, table_rows FROM information_schema.TABLES WHERE TABLE_SCHEMA = 'mydb' ORDER BY table_name ASC")
    }

    @Test("Content uses backtick identifiers")
    func content() {
        let out = sql.tableContentSQL(table: "users", orderBy: nil, sort: .ascending, page: 1, limit: 100)
        #expect(out == "SELECT * FROM `users` LIMIT 100")
    }

    @Test("Content with ordering and pagination")
    func contentOrdered() {
        let out = sql.tableContentSQL(table: "users", orderBy: "id", sort: .descending, page: 2, limit: 100)
        #expect(out == "SELECT * FROM `users` ORDER BY `id` DESC LIMIT 100 OFFSET 100")
    }

    @Test("Structure uses DATABASE() scope")
    func structure() {
        let out = sql.tableStructureSQL(table: "users", orderBy: nil, sort: .ascending)
        #expect(out.contains("table_schema = DATABASE()"))
        #expect(out.contains("COLUMN_TYPE"))
    }

    @Test("Database management SQL is supported")
    func databaseManagement() {
        #expect(sql.createDatabaseSQL(name: "newdb") == "CREATE DATABASE `newdb`")
        #expect(sql.deleteDatabaseSQL(name: "olddb") == "DROP DATABASE `olddb`")
    }

    @Test("Rename table uses RENAME TABLE with backticks")
    func rename() {
        #expect(sql.editTableNameSQL(from: "old", to: "new") == "RENAME TABLE `old` TO `new`")
    }

    @Test("Backtick escaping prevents injection")
    func identifierEscaping() {
        #expect(sql.quotedIdentifier("we`ird") == "`we``ird`")
    }
}
