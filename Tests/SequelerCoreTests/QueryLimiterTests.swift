import Testing
@testable import SequelerCore

@Suite("QueryLimiter")
struct QueryLimiterTests {

    @Test("Adds LIMIT to a plain SELECT")
    func plainSelect() {
        let out = QueryLimiter.applyingDefaultLimit("SELECT * FROM users", limit: 25)
        #expect(out == "SELECT * FROM users LIMIT 25")
    }

    @Test("Respects an existing LIMIT")
    func existingLimit() {
        let sql = "SELECT * FROM users LIMIT 5"
        #expect(QueryLimiter.applyingDefaultLimit(sql, limit: 25) == sql)
    }

    @Test("Respects an existing lowercase limit")
    func existingLowercaseLimit() {
        let sql = "select * from users limit 5"
        #expect(QueryLimiter.applyingDefaultLimit(sql, limit: 25) == sql)
    }

    @Test("Preserves a trailing semicolon when adding LIMIT")
    func trailingSemicolon() {
        let out = QueryLimiter.applyingDefaultLimit("SELECT * FROM users;", limit: 25)
        #expect(out == "SELECT * FROM users LIMIT 25;")
    }

    @Test("Does not touch INSERT/UPDATE/DELETE")
    func nonSelect() {
        #expect(QueryLimiter.applyingDefaultLimit("INSERT INTO t VALUES (1)", limit: 25) == "INSERT INTO t VALUES (1)")
        #expect(QueryLimiter.applyingDefaultLimit("UPDATE t SET x=1", limit: 25) == "UPDATE t SET x=1")
        #expect(QueryLimiter.applyingDefaultLimit("DELETE FROM t", limit: 25) == "DELETE FROM t")
    }

    @Test("Does not touch SHOW/PRAGMA")
    func showPragma() {
        #expect(QueryLimiter.applyingDefaultLimit("SHOW TABLES", limit: 25) == "SHOW TABLES")
        #expect(QueryLimiter.applyingDefaultLimit("PRAGMA table_info('t')", limit: 25) == "PRAGMA table_info('t')")
    }

    @Test("Applies to WITH ... SELECT (CTE)")
    func cte() {
        let sql = "WITH x AS (SELECT 1) SELECT * FROM x"
        #expect(QueryLimiter.applyingDefaultLimit(sql, limit: 25) == sql + " LIMIT 25")
    }

    @Test("Leaves query alone if a subquery already has LIMIT (conservative)")
    func subqueryWithLimit() {
        // Conservative: any LIMIT present → don't add another.
        let sql = "SELECT * FROM (SELECT * FROM t LIMIT 10) sub"
        #expect(QueryLimiter.applyingDefaultLimit(sql, limit: 25) == sql)
    }

    @Test("Does not touch multi-statement input")
    func multiStatement() {
        let sql = "SELECT * FROM a; SELECT * FROM b"
        #expect(QueryLimiter.applyingDefaultLimit(sql, limit: 25) == sql)
    }

    @Test("Ignores leading comments when detecting SELECT")
    func leadingComment() {
        let sql = "-- fetch users\nSELECT * FROM users"
        let out = QueryLimiter.applyingDefaultLimit(sql, limit: 25)
        #expect(out == sql + " LIMIT 25")
    }

    @Test("limit <= 0 disables the behaviour")
    func disabled() {
        let sql = "SELECT * FROM users"
        #expect(QueryLimiter.applyingDefaultLimit(sql, limit: 0) == sql)
    }

    @Test("Does not add LIMIT to a column named 'limit_reached'")
    func wordBoundary() {
        // 'limit_reached' contains 'limit' but not as a whole word → still adds.
        let sql = "SELECT limit_reached FROM flags"
        let out = QueryLimiter.applyingDefaultLimit(sql, limit: 25)
        #expect(out == "SELECT limit_reached FROM flags LIMIT 25")
    }

    // MARK: Pagination

    @Test("isPaginable: plain SELECT is paginable")
    func paginablePlain() {
        #expect(QueryLimiter.isPaginable("SELECT * FROM users"))
        #expect(QueryLimiter.isPaginable("WITH x AS (SELECT 1) SELECT * FROM x"))
    }

    @Test("isPaginable: query with own LIMIT is NOT paginable")
    func notPaginableWithLimit() {
        #expect(!QueryLimiter.isPaginable("SELECT * FROM users LIMIT 10"))
    }

    @Test("isPaginable: non-SELECT and multi-statement are NOT paginable")
    func notPaginableOther() {
        #expect(!QueryLimiter.isPaginable("SHOW TABLES"))
        #expect(!QueryLimiter.isPaginable("UPDATE t SET x=1"))
        #expect(!QueryLimiter.isPaginable("SELECT 1; SELECT 2"))
    }

    @Test("pagedSQL: page 1 adds only LIMIT")
    func pagedFirst() {
        #expect(QueryLimiter.pagedSQL("SELECT * FROM t", page: 1, limit: 25) == "SELECT * FROM t LIMIT 25")
    }

    @Test("pagedSQL: page 3 adds LIMIT and OFFSET")
    func pagedThird() {
        #expect(QueryLimiter.pagedSQL("SELECT * FROM t", page: 3, limit: 25) == "SELECT * FROM t LIMIT 25 OFFSET 50")
    }

    @Test("pagedSQL: preserves trailing semicolon")
    func pagedSemicolon() {
        #expect(QueryLimiter.pagedSQL("SELECT * FROM t;", page: 2, limit: 10) == "SELECT * FROM t LIMIT 10 OFFSET 10;")
    }

    @Test("pagedSQL: non-paginable query is returned unchanged")
    func pagedNonPaginable() {
        let sql = "SELECT * FROM t LIMIT 5"
        #expect(QueryLimiter.pagedSQL(sql, page: 2, limit: 25) == sql)
    }
}
