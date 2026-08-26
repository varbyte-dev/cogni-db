import Foundation

/// Serializes a `QueryResult` to CSV or tab-separated text.
/// Pure logic (no UI) so it can be unit-tested.
public enum ResultExporter {
    public enum Format: Sendable {
        case csv
        case text
    }

    /// Export a result set to a string in the chosen format.
    public static func export(_ result: QueryResult, as format: Format) -> String {
        switch format {
        case .csv:
            return exportCSV(result)
        case .text:
            return exportText(result)
        }
    }

    private static func exportCSV(_ result: QueryResult) -> String {
        var lines: [String] = []
        lines.append(result.columns.map { csvEscape($0.name) }.joined(separator: ","))
        for row in result.rows {
            lines.append(row.map { csvEscape($0.exportString) }.joined(separator: ","))
        }
        return lines.joined(separator: "\n")
    }

    private static func exportText(_ result: QueryResult) -> String {
        var lines: [String] = []
        lines.append(result.columns.map(\.name).joined(separator: "\t"))
        for row in result.rows {
            lines.append(row.map(\.exportString).joined(separator: "\t"))
        }
        return lines.joined(separator: "\n")
    }

    /// Escape a CSV field: wrap in quotes if it contains comma, quote, or newline.
    private static func csvEscape(_ field: String) -> String {
        if field.contains(",") || field.contains("\"") || field.contains("\n") {
            return "\"" + field.replacingOccurrences(of: "\"", with: "\"\"") + "\""
        }
        return field
    }
}

private extension SQLValue {
    /// Value as a string for export. NULL becomes empty (CSV convention).
    var exportString: String {
        if case .null = self { return "" }
        return displayString
    }
}
