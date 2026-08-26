import Foundation

/// Builds a compact, human-readable description of a database schema to give the
/// AI model as ground truth when generating SQL. Kept as pure formatting logic
/// (the fetching is done by the caller with a live connection) so it's testable.
public enum SchemaContext {
    /// A table plus its columns, as gathered from the live connection.
    public struct Table: Sendable {
        public let name: String
        public let columns: [Column]
        public init(name: String, columns: [Column]) {
            self.name = name
            self.columns = columns
        }
    }

    public struct Column: Sendable {
        public let name: String
        public let type: String?
        public init(name: String, type: String?) {
            self.name = name
            self.type = type
        }
    }

    /// Render a schema description like:
    /// ```
    /// Table users: id (INTEGER), name (TEXT), created (TIMESTAMP)
    /// Table orders: id (INTEGER), user_id (INTEGER), total (REAL)
    /// ```
    /// Truncated to `maxCharacters` so we don't blow past the model's context
    /// window or trigger a 413. If truncated, a note is appended.
    public static func render(
        engine: String,
        tables: [Table],
        maxCharacters: Int = 6000
    ) -> String {
        var lines: [String] = ["Database engine: \(engine)"]
        for table in tables {
            let cols = table.columns.map { col in
                if let type = col.type, !type.isEmpty {
                    return "\(col.name) (\(type))"
                }
                return col.name
            }.joined(separator: ", ")
            lines.append("Table \(table.name): \(cols)")
        }
        var text = lines.joined(separator: "\n")
        if text.count > maxCharacters {
            let cut = text.index(text.startIndex, offsetBy: maxCharacters)
            text = String(text[..<cut]) + "\n[schema truncated]"
        }
        return text
    }
}
