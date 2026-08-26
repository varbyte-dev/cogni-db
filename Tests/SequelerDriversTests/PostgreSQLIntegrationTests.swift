import Testing
import Foundation
import SequelerCore
@testable import SequelerDrivers

/// Live PostgreSQL integration. Disabled unless `SEQUELER_PG_TEST` is set, so it
/// doesn't fail on machines without a Postgres server.
///
/// To run locally:
///   docker run -d --rm --name pg -e POSTGRES_PASSWORD=testpass \
///     -e POSTGRES_DB=testdb -p 55432:5432 postgres:16-alpine
///   SEQUELER_PG_TEST=1 swift test --filter PostgreSQLIntegration
@Suite("PostgreSQL integration (live server)", .enabled(if: ProcessInfo.processInfo.environment["SEQUELER_PG_TEST"] != nil))
struct PostgreSQLIntegrationTests {

    private func makeConnection() -> PostgreSQLConnection {
        PostgreSQLConnection(
            host: ProcessInfo.processInfo.environment["SEQUELER_PG_HOST"] ?? "127.0.0.1",
            port: Int(ProcessInfo.processInfo.environment["SEQUELER_PG_PORT"] ?? "55432") ?? 55432,
            username: "postgres",
            password: "testpass",
            database: "testdb",
            useTLS: false
        )
    }

    @Test("connect, list tables, and query a real Postgres server")
    func liveFlow() async throws {
        let conn = makeConnection()
        try await conn.test()
        try await conn.connect()

        let tables = try await conn.listTables(in: "public")
        #expect(tables.contains(where: { $0.name == "employees" }))

        let result = try await conn.fetchRows(query: "SELECT name, salary FROM employees ORDER BY salary DESC")
        #expect(result.columnCount == 2)
        #expect(result.rowCount == 2)
        #expect(result.columns.map(\.name) == ["name", "salary"])
        // Highest salary first
        if case .text(let name) = result.rows[0][0] {
            #expect(name == "Grace")
        } else {
            Issue.record("Expected text value for name")
        }

        try await conn.disconnect()
        let connected = await conn.isConnected
        #expect(!connected)
    }

    @Test("date and timestamp columns render as readable strings, not garbled")
    func dateRendering() async throws {
        let conn = makeConnection()
        try await conn.connect()
        defer { Task { try? await conn.disconnect() } }

        // Requires a table `eventos` seeded by the test harness.
        let result = try await conn.fetchRows(
            query: "SELECT fecha, creado FROM eventos ORDER BY id LIMIT 1"
        )
        #expect(result.rowCount >= 1)
        // fecha (DATE) → "YYYY-MM-DD"
        if case .text(let fecha) = result.rows[0][0] {
            #expect(fecha.contains("2026-08-25"))
            #expect(!fecha.isEmpty)
        } else {
            Issue.record("DATE column did not map to a text value: \(result.rows[0][0])")
        }
        // creado (TIMESTAMP) → "YYYY-MM-DD HH:mm:ss"
        if case .text(let creado) = result.rows[0][1] {
            #expect(creado.contains("2026-08-25"))
            #expect(creado.contains(":"))
        } else {
            Issue.record("TIMESTAMP column did not map to a text value: \(result.rows[0][1])")
        }
    }

    @Test("parameterized query translates ? to $1")
    func parameterized() async throws {
        let conn = makeConnection()
        try await conn.connect()
        let result = try await conn.fetchRows(
            query: "SELECT name FROM employees WHERE name = ?",
            parameters: [.text("Dennis")]
        )
        #expect(result.rowCount == 1)
        try await conn.disconnect()
    }
}
