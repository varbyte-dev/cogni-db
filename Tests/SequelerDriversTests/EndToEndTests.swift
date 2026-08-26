import Testing
import Foundation
import SequelerCore
@testable import SequelerDrivers

/// End-to-end integration: simulates what the UI does using AppState and
/// DriverFactory. Creates a real SQLite DB, "connects" through the factory,
/// lists tables, runs a query, and reads results.
@Suite("E2E: AppState + DriverFactory + SQLite")
struct EndToEndTests {

    private func makePath() -> String {
        FileManager.default.temporaryDirectory
            .appendingPathComponent("sequeler-e2e-\(UUID().uuidString).db").path
    }

    @Test("Full flow: create config → factory → connect → list tables → query → result")
    @MainActor
    func fullFlow() async throws {
        // 1. Seed a real database
        let path = makePath()
        defer { try? FileManager.default.removeItem(atPath: path) }

        let seeder = SQLiteConnection(filePath: path)
        try await seeder.connect()
        try await seeder.execute(statement: """
            CREATE TABLE products (id INTEGER PRIMARY KEY, name TEXT NOT NULL, price REAL);
            """)
        try await seeder.execute(statement: """
            CREATE TABLE orders (id INTEGER PRIMARY KEY, product_id INTEGER,
                FOREIGN KEY (product_id) REFERENCES products(id));
            """)
        try await seeder.execute(statement: "INSERT INTO products (name, price) VALUES ('Widget', 9.99)")
        try await seeder.execute(statement: "INSERT INTO products (name, price) VALUES ('Gadget', 19.99)")
        try await seeder.execute(statement: "INSERT INTO orders (product_id) VALUES (1)")
        try await seeder.disconnect()

        // 2. Create an AppState with the real factory (as the app does)
        let appState = AppState(connectionFactory: { config, password in
            try DriverFactory.makeConnection(for: config, password: password)
        })

        // 3. Create a ConnectionConfig (as the user would via the sheet)
        let config = ConnectionConfig(
            title: "E2E Test DB",
            kind: .sqlite,
            filePath: path
        )

        // 4. Connect via AppState (as the UI would)
        let success = await appState.connect(using: config)
        #expect(success)
        #expect(appState.isConnected)
        #expect(appState.headerTitle == "Connected to E2E Test DB")

        // 5. List tables (as SchemaView would)
        guard let connection = appState.activeConnection else {
            Issue.record("No active connection")
            return
        }
        let tables = try await connection.listTables(in: "main")
        #expect(tables.count == 2)
        let names = Set(tables.map(\.name))
        #expect(names.contains("products"))
        #expect(names.contains("orders"))

        // Verify row count badge
        let products = tables.first(where: { $0.name == "products" })
        #expect(products?.rowCount == 2)

        // 6. Run a query (as QueryView would)
        let result = try await connection.fetchRows(query: "SELECT name, price FROM products ORDER BY price")
        #expect(result.columnCount == 2)
        #expect(result.rowCount == 2)
        #expect(result.columns[0].name == "name")
        #expect(result.rows[0][0] == .text("Widget"))
        #expect(result.rows[0][1] == .real(9.99))
        #expect(result.rows[1][0] == .text("Gadget"))
        #expect(result.rows[1][1] == .real(19.99))

        // 7. Use SQL builder methods (as TableDataView would)
        guard let sqlDB = connection as? any SQLDatabase else {
            Issue.record("Active connection is not an SQL database")
            return
        }
        let structSQL = sqlDB.tableStructureSQL(table: "products", orderBy: nil, sort: .ascending)
        let structResult = try await connection.fetchRows(query: structSQL)
        #expect(structResult.rowCount == 3) // id, name, price

        let relSQL = sqlDB.tableRelationsSQL(table: "orders", schema: "main", orderBy: nil, sort: .ascending)
        let relResult = try await connection.fetchRows(query: relSQL)
        #expect(relResult.rowCount == 1) // one FK

        // 8. Pagination (as Content would)
        let contentSQL = sqlDB.tableContentSQL(table: "products", orderBy: "price", sort: .descending, page: 1, limit: 1)
        let pageResult = try await connection.fetchRows(query: contentSQL)
        #expect(pageResult.rowCount == 1)
        #expect(pageResult.rows[0][0] == .integer(2)) // Gadget has id=2, higher price

        // 9. Logout (as RootView would)
        await appState.logout()
        #expect(!appState.isConnected)
    }
}
