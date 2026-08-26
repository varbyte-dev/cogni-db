import Foundation

/// Represents the result of a SQL query execution.
public struct QueryResult: Sendable {
    /// Column names in order.
    public let columns: [ColumnInfo]
    /// Rows of values, each row aligned with `columns` by index.
    public let rows: [[SQLValue]]
    /// Total number of rows matching the query (before LIMIT), if known.
    public let totalCount: Int?

    public init(columns: [ColumnInfo], rows: [[SQLValue]], totalCount: Int? = nil) {
        self.columns = columns
        self.rows = rows
        self.totalCount = totalCount
    }

    /// Number of rows returned in this page.
    public var rowCount: Int { rows.count }
    /// Number of columns.
    public var columnCount: Int { columns.count }
    /// Whether the result set is empty.
    public var isEmpty: Bool { rows.isEmpty }
}
