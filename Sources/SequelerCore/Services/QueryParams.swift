import Foundation

/// Detects and substitutes named parameters (`:name`) in SQL, the way HTTP
/// clients like Insomnia/Bruno handle template variables — but SQL-aware:
///
/// - `:name` is a parameter.
/// - `::type` (PostgreSQL cast) is NOT a parameter.
/// - Colons inside string literals (`'a : b'`) or comments (`-- :x`, `/* :y */`)
///   are ignored.
///
/// Substitution escapes values safely: numbers pass through, everything else is
/// single-quoted with inner quotes doubled, empty → NULL.
public enum QueryParams {

    /// Return the unique parameter names in first-appearance order.
    public static func parse(_ sql: String) -> [String] {
        var names: [String] = []
        var seen = Set<String>()
        forEachParameter(in: sql) { name, _ in
            if !seen.contains(name) {
                seen.insert(name)
                names.append(name)
            }
        }
        return names
    }

    /// Replace each `:name` with its value(s) from `values`, escaping safely.
    /// A parameter with multiple values is joined with `, ` (for `IN (...)`).
    /// Missing/empty → `NULL`.
    public static func substitute(_ sql: String, values: [String: [String]]) -> String {
        var replacements: [(range: Range<String.Index>, text: String)] = []
        forEachParameter(in: sql) { name, range in
            replacements.append((range, escapeList(values[name])))
        }
        var result = sql
        for r in replacements.reversed() {
            result.replaceSubrange(r.range, with: r.text)
        }
        return result
    }

    /// Convenience overload for single-value parameters (kept for callers/tests).
    public static func substitute(_ sql: String, values: [String: String]) -> String {
        substitute(sql, values: values.mapValues { $0.isEmpty ? [] : [$0] })
    }

    // MARK: Core scanner

    /// Walks the SQL once, invoking `body(name, range)` for every real `:name`
    /// parameter (range covers `:name` including the colon).
    private static func forEachParameter(
        in sql: String,
        _ body: (_ name: String, _ range: Range<String.Index>) -> Void
    ) {
        let chars = Array(sql)
        let indices = Array(sql.indices) + [sql.endIndex]
        var i = 0
        let n = chars.count

        while i < n {
            let c = chars[i]

            // Skip single-quoted string literals: '...' with '' as escaped quote.
            if c == "'" {
                i += 1
                while i < n {
                    if chars[i] == "'" {
                        if i + 1 < n && chars[i + 1] == "'" { i += 2; continue } // escaped ''
                        i += 1; break
                    }
                    i += 1
                }
                continue
            }

            // Skip double-quoted identifiers ("...").
            if c == "\"" {
                i += 1
                while i < n && chars[i] != "\"" { i += 1 }
                i += 1
                continue
            }

            // Skip line comments: -- to end of line.
            if c == "-" && i + 1 < n && chars[i + 1] == "-" {
                i += 2
                while i < n && chars[i] != "\n" { i += 1 }
                continue
            }

            // Skip block comments: /* ... */
            if c == "/" && i + 1 < n && chars[i + 1] == "*" {
                i += 2
                while i + 1 < n && !(chars[i] == "*" && chars[i + 1] == "/") { i += 1 }
                i += 2
                continue
            }

            // Colon handling.
            if c == ":" {
                // PostgreSQL cast "::" — skip both colons, not a parameter.
                if i + 1 < n && chars[i + 1] == ":" {
                    i += 2
                    continue
                }
                // A parameter must be :<letter or _><word chars...>
                let start = i
                var j = i + 1
                if j < n && (chars[j].isLetter || chars[j] == "_") {
                    var name = ""
                    while j < n && (chars[j].isLetter || chars[j].isNumber || chars[j] == "_") {
                        name.append(chars[j])
                        j += 1
                    }
                    let range = indices[start]..<indices[j]
                    body(name, range)
                    i = j
                    continue
                }
                // Lone ':' — not a parameter.
                i += 1
                continue
            }

            i += 1
        }
    }

    /// Escape a parameter value for safe interpolation.
    static func escape(_ value: String?) -> String {
        guard let value, !value.isEmpty else { return "NULL" }
        // Pass numbers (int/decimal) through unquoted.
        if isNumeric(value) { return value }
        // Everything else: single-quote with doubled inner quotes.
        return "'" + value.replacingOccurrences(of: "'", with: "''") + "'"
    }

    /// Escape a list of values, joined with ", " (for `IN (...)`). Empty/nil → NULL.
    static func escapeList(_ values: [String]?) -> String {
        guard let values else { return "NULL" }
        let nonEmpty = values.filter { !$0.isEmpty }
        guard !nonEmpty.isEmpty else { return "NULL" }
        return nonEmpty.map { escape($0) }.joined(separator: ", ")
    }

    private static func isNumeric(_ s: String) -> Bool {
        if Int(s) != nil { return true }
        if Double(s) != nil { return true }
        return false
    }
}
