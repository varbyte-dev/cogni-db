import Foundation
import Observation

/// A single executed-query record for the session log.
public struct QueryLogEntry: Identifiable, Sendable {
    public let id = UUID()
    public let timestamp: Date
    public let sql: String
    public let durationMs: Double
    public let rowCount: Int?
    public let affectedRows: Int?
    public let error: String?
    public let engine: String

    public init(
        timestamp: Date = Date(),
        sql: String,
        durationMs: Double,
        rowCount: Int? = nil,
        affectedRows: Int? = nil,
        error: String? = nil,
        engine: String = ""
    ) {
        self.timestamp = timestamp
        self.sql = sql
        self.durationMs = durationMs
        self.rowCount = rowCount
        self.affectedRows = affectedRows
        self.error = error
        self.engine = engine
    }

    /// A short one-line status for the log row.
    public var status: String {
        if let error { return "Error: \(error)" }
        if let rowCount { return "\(rowCount) rows" }
        if let affectedRows { return "\(affectedRows) affected" }
        return "OK"
    }

    public var succeeded: Bool { error == nil }
}

/// Session-scoped log of executed queries (not persisted). Newest entries first,
/// capped so it never grows unbounded.
@MainActor
@Observable
public final class QueryLog {
    public private(set) var entries: [QueryLogEntry] = []
    private let cap: Int

    public init(cap: Int = 50) {
        self.cap = cap
    }

    /// Record an execution. Inserts at the front; trims to `cap`.
    public func append(_ entry: QueryLogEntry) {
        entries.insert(entry, at: 0)
        if entries.count > cap {
            entries.removeLast(entries.count - cap)
        }
    }

    public func clear() {
        entries.removeAll()
    }
}
