import Testing
import Foundation
import SequelerCore
@testable import SequelerDrivers

@Suite("SQLiteConnection integration")
struct SQLiteConnectionTests {

    /// Creates a temporary SQLite file with a seeded `users` table.
    private func makeFixture() async throws -> String {
        let dir = FileManager.default.temporaryDirectory
        let path = dir.appendingPathComponent("sequeler-test-\(UUID().uuidString).db").path
        let conn = SQLiteConnection(filePath: path)
        try await conn.connect()
        try await conn.execute(statement: """
            CREATE TABLE users (id INTEGER PRIMARY KEY, name TEXT, score REAL, note TEXT);
            """)
        try await conn.execute(statement: "INSERT INTO users (name, score, note) VALUES ('Ada', 9.5, NULL)")
        try await conn.execute(statement: "INSERT INTO users (name, score, note) VALUES ('Alan', 8.0, 'hi')")
        try await conn.disconnect()
        return path
    }

    @Test("connect and test succeed on a real database")
    func connectAndTest() async throws {
        let path = try await makeFixture()
        defer { try? FileManager.default.removeItem(atPath: path) }

        let conn = SQLiteConnection(filePath: path)
        try await conn.test()
        try await conn.connect()
        let connected = await conn.isConnected
        #expect(connected)
        try await conn.disconnect()
    }

    @Test("listTables returns seeded table with row count")
    func listTables() async throws {
        let path = try await makeFixture()
        defer { try? FileManager.default.removeItem(atPath: path) }

        let conn = SQLiteConnection(filePath: path)
        try await conn.connect()
        let tables = try await conn.listTables(in: "main")
        #expect(tables.count == 1)
        #expect(tables.first?.name == "users")
        #expect(tables.first?.rowCount == 2)
        try await conn.disconnect()
    }

    @Test("fetchRows returns columns, rows and sanitizes NULL")
    func fetchRows() async throws {
        let path = try await makeFixture()
        defer { try? FileManager.default.removeItem(atPath: path) }

        let conn = SQLiteConnection(filePath: path)
        try await conn.connect()
        let result = try await conn.fetchRows(query: "SELECT id, name, score, note FROM users ORDER BY id")
        #expect(result.columnCount == 4)
        #expect(result.rowCount == 2)
        #expect(result.columns.map(\.name) == ["id", "name", "score", "note"])
        // First row: Ada, score 9.5, note NULL
        #expect(result.rows[0][1] == .text("Ada"))
        #expect(result.rows[0][2] == .real(9.5))
        #expect(result.rows[0][3] == .null)
        try await conn.disconnect()
    }

    @Test("parameterized query binds values safely")
    func parameterizedQuery() async throws {
        let path = try await makeFixture()
        defer { try? FileManager.default.removeItem(atPath: path) }

        let conn = SQLiteConnection(filePath: path)
        try await conn.connect()
        let result = try await conn.fetchRows(
            query: "SELECT name FROM users WHERE name = ?",
            parameters: [.text("Alan")]
        )
        #expect(result.rowCount == 1)
        #expect(result.rows[0][0] == .text("Alan"))
        try await conn.disconnect()
    }

    @Test("execute reports affected rows")
    func affectedRows() async throws {
        let path = try await makeFixture()
        defer { try? FileManager.default.removeItem(atPath: path) }

        let conn = SQLiteConnection(filePath: path)
        try await conn.connect()
        let affected = try await conn.execute(statement: "UPDATE users SET score = 10.0")
        #expect(affected == 2)
        try await conn.disconnect()
    }

    @Test("querying without connecting throws notConnected")
    func notConnected() async throws {
        let conn = SQLiteConnection(filePath: "/tmp/does-not-matter.db")
        await #expect(throws: SequelerCore.DatabaseError.self) {
            _ = try await conn.fetchRows(query: "SELECT 1")
        }
    }
}
