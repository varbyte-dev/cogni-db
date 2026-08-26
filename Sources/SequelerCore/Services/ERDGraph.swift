import Foundation
import CoreGraphics

/// An entity-relationship graph: table nodes and foreign-key edges, plus an
/// automatic layout that assigns positions. Pure model + layout logic (no UI),
/// so it's fully testable.
public struct ERDGraph: Sendable {
    public struct Node: Identifiable, Sendable {
        public let id: String        // table name
        public var columns: [ColumnInfo]
        public var position: CGPoint // assigned by layout
        public var size: CGSize      // computed from column count

        public init(id: String, columns: [ColumnInfo], position: CGPoint = .zero, size: CGSize = .zero) {
            self.id = id
            self.columns = columns
            self.position = position
            self.size = size
        }
    }

    /// A directed FK edge: source table.column → target table.column.
    public struct Edge: Identifiable, Sendable {
        public let id: String
        public let sourceTable: String
        public let sourceColumn: String
        public let targetTable: String
        public let targetColumn: String
        /// Cardinality of the source side. FK columns are "many" unless unique.
        public let cardinality: Cardinality

        public init(sourceTable: String, sourceColumn: String, targetTable: String, targetColumn: String, cardinality: Cardinality = .manyToOne) {
            self.id = "\(sourceTable).\(sourceColumn)->\(targetTable).\(targetColumn)"
            self.sourceTable = sourceTable
            self.sourceColumn = sourceColumn
            self.targetTable = targetTable
            self.targetColumn = targetColumn
            self.cardinality = cardinality
        }
    }

    public enum Cardinality: Sendable {
        case manyToOne   // FK → PK (the common case)
        case manyToMany  // both sides are FKs (junction table)
    }

    public var nodes: [Node]
    public var edges: [Edge]

    public init(nodes: [Node], edges: [Edge]) {
        self.nodes = nodes
        self.edges = edges
    }

    // MARK: Column metadata for a table node

    /// Column info for an ERD node — name plus whether it participates in a FK.
    public struct ColumnInfo: Sendable, Identifiable {
        public var id: String { name }
        public let name: String
        public let type: String?
        public var isForeignKey: Bool
        public var isPrimaryKey: Bool

        public init(name: String, type: String?, isForeignKey: Bool = false, isPrimaryKey: Bool = false) {
            self.name = name
            self.type = type
            self.isForeignKey = isForeignKey
            self.isPrimaryKey = isPrimaryKey
        }
    }

    // MARK: Build

    /// Assemble the graph from raw table/column data and FK tuples.
    /// `fks` are (sourceTable, sourceColumn, targetTable, targetColumn).
    public static func build(
        tables: [(name: String, columns: [(name: String, type: String?)])],
        fks: [(String, String, String, String)]
    ) -> ERDGraph {
        let fkColumns: Set<String> = Set(fks.map { "\($0.0).\($0.1)" })
        // Detect junction tables (two or more FKs) → their edges are many-to-many.
        var fkCountByTable: [String: Int] = [:]
        for fk in fks { fkCountByTable[fk.0, default: 0] += 1 }

        let nodes = tables.map { table -> Node in
            let cols = table.columns.map { col in
                ColumnInfo(
                    name: col.name,
                    type: col.type,
                    isForeignKey: fkColumns.contains("\(table.name).\(col.name)"),
                    isPrimaryKey: col.name.lowercased() == "id"
                )
            }
            let height = Self.headerHeight + CGFloat(cols.count) * Self.rowHeight
            return Node(id: table.name, columns: cols, size: CGSize(width: Self.nodeWidth, height: height))
        }

        let edges = fks.map { fk -> Edge in
            let isJunction = (fkCountByTable[fk.0] ?? 0) >= 2
            return Edge(
                sourceTable: fk.0, sourceColumn: fk.1,
                targetTable: fk.2, targetColumn: fk.3,
                cardinality: isJunction ? .manyToMany : .manyToOne
            )
        }
        return ERDGraph(nodes: nodes, edges: edges)
    }

    // MARK: Sizing constants
    public static let nodeWidth: CGFloat = 200
    public static let headerHeight: CGFloat = 32
    public static let rowHeight: CGFloat = 22
}
