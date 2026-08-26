import Foundation

/// Adds a default row limit to result-returning queries that don't already
/// specify one, so exploratory `SELECT`s don't accidentally pull huge tables.
///
/// Rules (conservative — when in doubt, leave the query untouched):
/// - Only applies to a single statement starting with SELECT or WITH.
/// - Skips if the query already contains a top-level LIMIT.
/// - Skips multi-statement input (contains an inner `;`).
/// - Never touches INSERT/UPDATE/DELETE/DDL/SHOW/PRAGMA/EXPLAIN/etc.
public enum QueryLimiter {

    /// Returns `sql` with `LIMIT <limit>` appended when appropriate, else `sql`
    /// unchanged. `limit <= 0` disables the behaviour.
    public static func applyingDefaultLimit(_ sql: String, limit: Int) -> String {
        guard limit > 0 else { return sql }

        // Work on a trimmed copy without a trailing semicolon for analysis.
        let trimmed = sql.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return sql }

        // Strip a single trailing semicolon (and following whitespace) if present.
        var core = trimmed
        var hadTrailingSemicolon = false
        if core.hasSuffix(";") {
            core = String(core.dropLast()).trimmingCharacters(in: .whitespacesAndNewlines)
            hadTrailingSemicolon = true
        }

        // Multi-statement input (an inner semicolon) → don't touch it.
        if core.contains(";") { return sql }

        // Must be a result-returning SELECT/WITH query.
        guard startsWithSelectOrWith(core) else { return sql }

        // Already has a LIMIT clause → respect it.
        if hasLimitClause(core) { return sql }

        // Append the default limit.
        let limited = core + " LIMIT \(limit)"
        return hadTrailingSemicolon ? limited + ";" : limited
    }

    /// Whether a query can be safely paginated with LIMIT/OFFSET by us:
    /// a single SELECT/WITH statement that doesn't already have its own LIMIT.
    /// If false, the query should run as-is (respecting the user's SQL).
    public static func isPaginable(_ sql: String) -> Bool {
        let trimmed = sql.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return false }

        var core = trimmed
        if core.hasSuffix(";") {
            core = String(core.dropLast()).trimmingCharacters(in: .whitespacesAndNewlines)
        }
        if core.contains(";") { return false }           // multi-statement
        guard startsWithSelectOrWith(core) else { return false }
        if hasLimitClause(core) { return false }          // user's own LIMIT
        return true
    }

    /// Builds the SQL for a specific page of a paginable query, appending
    /// `LIMIT <limit> OFFSET <limit*(page-1)>`. `page` is 1-based. Returns the
    /// query unchanged if it isn't paginable.
    public static func pagedSQL(_ sql: String, page: Int, limit: Int) -> String {
        guard limit > 0, page >= 1, isPaginable(sql) else { return sql }

        let trimmed = sql.trimmingCharacters(in: .whitespacesAndNewlines)
        var core = trimmed
        var hadTrailingSemicolon = false
        if core.hasSuffix(";") {
            core = String(core.dropLast()).trimmingCharacters(in: .whitespacesAndNewlines)
            hadTrailingSemicolon = true
        }
        var paged = core + " LIMIT \(limit)"
        if page > 1 {
            paged += " OFFSET \(limit * (page - 1))"
        }
        return hadTrailingSemicolon ? paged + ";" : paged
    }

    // MARK: Detection helpers

    /// True if the statement's first keyword is SELECT or WITH (ignoring leading
    /// comments and whitespace).
    static func startsWithSelectOrWith(_ sql: String) -> Bool {
        let cleaned = stripLeadingComments(sql).uppercased()
        return cleaned.hasPrefix("SELECT") || cleaned.hasPrefix("WITH")
    }

    /// True if the query contains a `LIMIT` keyword as a whole word. This is a
    /// pragmatic check: if a LIMIT appears anywhere (including a subquery), we
    /// conservatively leave the query alone rather than risk a double LIMIT.
    static func hasLimitClause(_ sql: String) -> Bool {
        let upper = sql.uppercased()
        // Match LIMIT as a standalone word (preceded/followed by non-word char).
        guard let regex = try? NSRegularExpression(pattern: "\\bLIMIT\\b") else {
            return upper.contains("LIMIT")
        }
        let range = NSRange(upper.startIndex..<upper.endIndex, in: upper)
        return regex.firstMatch(in: upper, range: range) != nil
    }

    /// Removes leading line (`--`) and block (`/* */`) comments plus whitespace.
    private static func stripLeadingComments(_ sql: String) -> String {
        var s = Substring(sql)
        while true {
            let before = s
            s = s.drop(while: { $0 == " " || $0 == "\n" || $0 == "\t" || $0 == "\r" })
            if s.hasPrefix("--") {
                if let nl = s.firstIndex(of: "\n") {
                    s = s[s.index(after: nl)...]
                } else {
                    s = ""
                }
            } else if s.hasPrefix("/*") {
                if let end = s.range(of: "*/") {
                    s = s[end.upperBound...]
                } else {
                    s = ""
                }
            }
            if s == before { break }
        }
        return String(s)
    }
}
