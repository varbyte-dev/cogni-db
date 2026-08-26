import Testing
@testable import SequelerCore

@MainActor
@Suite("QueryLog")
struct QueryLogTests {
    @Test("Newest entry is first")
    func order() {
        let log = QueryLog()
        log.append(QueryLogEntry(sql: "SELECT 1", durationMs: 1))
        log.append(QueryLogEntry(sql: "SELECT 2", durationMs: 2))
        #expect(log.entries.first?.sql == "SELECT 2")
        #expect(log.entries.count == 2)
    }

    @Test("Caps at the configured size, dropping oldest")
    func cap() {
        let log = QueryLog(cap: 3)
        for i in 1...5 { log.append(QueryLogEntry(sql: "Q\(i)", durationMs: Double(i))) }
        #expect(log.entries.count == 3)
        #expect(log.entries.first?.sql == "Q5")   // newest kept
        #expect(log.entries.last?.sql == "Q3")    // oldest kept within cap
    }

    @Test("Status reflects rows, affected, or error")
    func status() {
        #expect(QueryLogEntry(sql: "", durationMs: 0, rowCount: 5).status == "5 rows")
        #expect(QueryLogEntry(sql: "", durationMs: 0, affectedRows: 3).status == "3 affected")
        #expect(QueryLogEntry(sql: "", durationMs: 0, error: "boom").status == "Error: boom")
        #expect(!QueryLogEntry(sql: "", durationMs: 0, error: "x").succeeded)
    }

    @Test("Clear empties the log")
    func clear() {
        let log = QueryLog()
        log.append(QueryLogEntry(sql: "x", durationMs: 1))
        log.clear()
        #expect(log.entries.isEmpty)
    }
}
