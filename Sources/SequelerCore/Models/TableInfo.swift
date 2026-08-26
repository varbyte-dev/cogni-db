import Foundation

/// Metadata for a table listed in the schema sidebar.
public struct TableInfo: Sendable, Identifiable, Hashable {
    public var id: String { name }
    /// Table name.
    public let name: String
    /// Approximate row count (for the badge). Nil if unknown.
    public let rowCount: Int?

    public init(name: String, rowCount: Int? = nil) {
        self.name = name
        self.rowCount = rowCount
    }
}
