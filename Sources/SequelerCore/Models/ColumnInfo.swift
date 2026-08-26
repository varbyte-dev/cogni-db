import Foundation

/// Metadata for a single column in a query result.
public struct ColumnInfo: Sendable, Identifiable {
    public let id: Int
    /// Column name as returned by the database.
    public let name: String
    /// Column type name (engine-specific, e.g. "VARCHAR", "INTEGER").
    public let typeName: String?

    public init(id: Int, name: String, typeName: String? = nil) {
        self.id = id
        self.name = name
        self.typeName = typeName
    }
}
