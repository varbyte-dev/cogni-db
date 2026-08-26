import Testing
import SequelerCore
@testable import SequelerDrivers

@Suite("SQLiteSQL generation")
struct SQLiteSQLTests {
    let sql = SQLiteSQL()

    @Test("Schema query lists tables")
    func schema() {
        #expect(sql.showSchemaSQL() == "SELECT name FROM sqlite_master WHERE type='table' ORDER BY name;")
    }

    @Test("Table structure uses PRAGMA table_info")
    func structure() {
        #expect(sql.tableStructureSQL(table: "users") == "PRAGMA table_info('users')")
    }

    @Test("Relations use pragma_foreign_key_list with readable aliases")
    func relations() {
        let out = sql.tableRelationsSQL(table: "orders")
        #expect(out.contains("pragma_foreign_key_list('orders')"))
        #expect(out.contains("\"Column\""))
        #expect(out.contains("\"References Table\""))
        #expect(out.contains("\"References Column\""))
    }

    @Test("Content query without ordering or pagination")
    func contentPlain() {
        let out = sql.tableContentSQL(table: "users", orderBy: nil, sort: .ascending, page: 1, limit: 0)
        #expect(out == "SELECT * FROM \"users\"")
    }

    @Test("Content query with pagination adds LIMIT and OFFSET")
    func contentPaginated() {
        let out = sql.tableContentSQL(table: "users", orderBy: "id", sort: .descending, page: 3, limit: 100)
        #expect(out == "SELECT * FROM \"users\" ORDER BY \"id\" DESC LIMIT 100 OFFSET 200")
    }

    @Test("First page does not add OFFSET")
    func contentFirstPage() {
        let out = sql.tableContentSQL(table: "t", orderBy: nil, sort: .ascending, page: 1, limit: 50)
        #expect(out == "SELECT * FROM \"t\" LIMIT 50")
    }

    @Test("Identifier quoting escapes embedded double quotes (injection safety)")
    func identifierEscaping() {
        #expect(sql.quotedIdentifier("weird\"name") == "\"weird\"\"name\"")
        // A malicious table name cannot break out of the quotes.
        let malicious = "users\"; DROP TABLE users;--"
        let quoted = sql.quotedIdentifier(malicious)
        #expect(quoted.hasPrefix("\"") && quoted.hasSuffix("\""))
    }

    @Test("Rename table quotes both identifiers")
    func rename() {
        #expect(sql.editTableNameSQL(from: "old", to: "new") == "ALTER TABLE \"old\" RENAME TO \"new\"")
    }
}
