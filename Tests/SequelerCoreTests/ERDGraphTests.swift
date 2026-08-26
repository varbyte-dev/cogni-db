import Testing
import CoreGraphics
@testable import SequelerCore

@Suite("ERDGraph")
struct ERDGraphTests {
    private func sampleGraph() -> ERDGraph {
        ERDGraph.build(
            tables: [
                ("clientes", [("id", "INTEGER"), ("nombre", "TEXT")]),
                ("pedidos", [("id", "INTEGER"), ("cliente_id", "INTEGER")]),
                ("items", [("id", "INTEGER"), ("pedido_id", "INTEGER"), ("producto_id", "INTEGER")])
            ],
            fks: [
                ("pedidos", "cliente_id", "clientes", "id"),
                ("items", "pedido_id", "pedidos", "id"),
                ("items", "producto_id", "productos", "id")
            ]
        )
    }

    @Test("Builds a node per table and an edge per FK")
    func build() {
        let g = sampleGraph()
        #expect(g.nodes.count == 3)
        #expect(g.edges.count == 3)
    }

    @Test("Marks FK columns")
    func fkColumns() {
        let g = sampleGraph()
        let pedidos = g.nodes.first { $0.id == "pedidos" }!
        let clienteId = pedidos.columns.first { $0.name == "cliente_id" }!
        #expect(clienteId.isForeignKey)
        let id = pedidos.columns.first { $0.name == "id" }!
        #expect(!id.isForeignKey)
        #expect(id.isPrimaryKey)
    }

    @Test("Detects junction table as many-to-many")
    func junction() {
        let g = sampleGraph()
        // 'items' has two FKs → its edges are many-to-many.
        let itemEdges = g.edges.filter { $0.sourceTable == "items" }
        #expect(itemEdges.allSatisfy { $0.cardinality == .manyToMany })
        // 'pedidos' has one FK → many-to-one.
        let pedidoEdge = g.edges.first { $0.sourceTable == "pedidos" }!
        #expect(pedidoEdge.cardinality == .manyToOne)
    }

    @Test("Node size grows with column count")
    func sizing() {
        let g = sampleGraph()
        let items = g.nodes.first { $0.id == "items" }!   // 3 columns
        let clientes = g.nodes.first { $0.id == "clientes" }! // 2 columns
        #expect(items.size.height > clientes.size.height)
    }
}

@Suite("ERDLayout")
struct ERDLayoutTests {
    private func graph() -> ERDGraph {
        ERDGraph.build(
            tables: [
                ("a", [("id", "INTEGER")]),
                ("b", [("id", "INTEGER"), ("a_id", "INTEGER")]),
                ("c", [("id", "INTEGER"), ("b_id", "INTEGER")])
            ],
            fks: [("b", "a_id", "a", "id"), ("c", "b_id", "b", "id")]
        )
    }

    @Test("Assigns distinct positions to all nodes")
    func positions() {
        let laid = ERDLayout.apply(to: graph())
        let points = laid.nodes.map { "\(Int($0.position.x)),\(Int($0.position.y))" }
        #expect(Set(points).count == laid.nodes.count) // no two nodes coincide
    }

    @Test("Positions are non-negative after normalization")
    func normalized() {
        let laid = ERDLayout.apply(to: graph())
        #expect(laid.nodes.allSatisfy { $0.position.x >= 0 && $0.position.y >= 0 })
    }

    @Test("Layout is deterministic (same input → same output)")
    func deterministic() {
        let a = ERDLayout.apply(to: graph())
        let b = ERDLayout.apply(to: graph())
        for (na, nb) in zip(a.nodes, b.nodes) {
            #expect(abs(na.position.x - nb.position.x) < 0.001)
            #expect(abs(na.position.y - nb.position.y) < 0.001)
        }
    }

    @Test("Empty graph stays empty")
    func empty() {
        let laid = ERDLayout.apply(to: ERDGraph(nodes: [], edges: []))
        #expect(laid.nodes.isEmpty)
    }
}
