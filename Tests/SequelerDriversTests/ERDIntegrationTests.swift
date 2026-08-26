import Testing
import Foundation
import SequelerCore
@testable import SequelerDrivers

@Suite("ERD integration (SQLite)")
struct ERDIntegrationTests {
    private func makeDB() async throws -> String {
        let path = FileManager.default.temporaryDirectory
            .appendingPathComponent("erd-\(UUID().uuidString).db").path
        let conn = SQLiteConnection(filePath: path)
        try await conn.connect()
        try await conn.execute(statement: "CREATE TABLE clientes (id INTEGER PRIMARY KEY, nombre TEXT)")
        try await conn.execute(statement: "CREATE TABLE pedidos (id INTEGER PRIMARY KEY, cliente_id INTEGER REFERENCES clientes(id), total REAL)")
        try await conn.execute(statement: "CREATE TABLE items (id INTEGER PRIMARY KEY, pedido_id INTEGER REFERENCES pedidos(id), producto_id INTEGER REFERENCES productos(id))")
        try await conn.execute(statement: "CREATE TABLE productos (id INTEGER PRIMARY KEY, nombre TEXT)")
        try await conn.disconnect()
        return path
    }

    @Test("allRelationsSQL returns every FK in the database")
    func allRelations() async throws {
        let path = try await makeDB()
        defer { try? FileManager.default.removeItem(atPath: path) }
        let conn = SQLiteConnection(filePath: path)
        try await conn.connect()

        let sql = conn.allRelationsSQL(schema: "main")
        let result = try await conn.fetchRows(query: sql)
        // 3 FKs: pedidos->clientes, items->pedidos, items->productos
        #expect(result.rowCount == 3)
        try await conn.disconnect()
    }

    @Test("Full ERD pipeline builds a laid-out graph")
    func pipeline() async throws {
        let path = try await makeDB()
        defer { try? FileManager.default.removeItem(atPath: path) }
        let conn = SQLiteConnection(filePath: path)
        try await conn.connect()

        // Tables + columns
        let tableInfos = try await conn.listTables(in: "main")
        var tables: [(name: String, columns: [(name: String, type: String?)])] = []
        for t in tableInfos {
            let structSQL = conn.tableStructureSQL(table: t.name, orderBy: nil, sort: .ascending)
            let cols = try await conn.fetchRows(query: structSQL).rows.compactMap { row -> (String, String?)? in
                guard let name = row.first?.displayString, !name.isEmpty else { return nil }
                let type = row.count > 1 ? row[1].displayString : nil
                return (name, type)
            }
            tables.append((t.name, cols))
        }

        // All FKs
        let fkResult = try await conn.fetchRows(query: conn.allRelationsSQL(schema: "main"))
        let fks: [(String, String, String, String)] = fkResult.rows.compactMap { row in
            guard row.count >= 4 else { return nil }
            return (row[0].displayString, row[1].displayString, row[2].displayString, row[3].displayString)
        }

        var graph = ERDGraph.build(tables: tables, fks: fks)
        graph = ERDLayout.apply(to: graph)

        #expect(graph.nodes.count == 4)          // clientes, pedidos, items, productos
        #expect(graph.edges.count == 3)
        // 'items' has two FKs → junction → many-to-many
        let itemEdges = graph.edges.filter { $0.sourceTable == "items" }
        #expect(itemEdges.count == 2)
        #expect(itemEdges.allSatisfy { $0.cardinality == .manyToMany })
        // Positions assigned (non-zero, distinct)
        let points = Set(graph.nodes.map { "\(Int($0.position.x)),\(Int($0.position.y))" })
        #expect(points.count == 4)

        try await conn.disconnect()
    }
}
