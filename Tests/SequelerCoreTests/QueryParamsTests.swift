import Testing
@testable import SequelerCore

@Suite("QueryParams.parse")
struct QueryParamsParseTests {
    @Test("Finds simple named params in order")
    func simple() {
        let names = QueryParams.parse("SELECT * FROM users WHERE id = :id AND name = :name")
        #expect(names == ["id", "name"])
    }

    @Test("Deduplicates repeated params, keeps first-seen order")
    func deduped() {
        let names = QueryParams.parse("SELECT * FROM t WHERE a = :x OR b = :y OR c = :x")
        #expect(names == ["x", "y"])
    }

    @Test("Ignores PostgreSQL :: casts")
    func ignoresCast() {
        let names = QueryParams.parse("SELECT id::text, created::date FROM t WHERE id = :id")
        #expect(names == ["id"])
    }

    @Test("Ignores colons inside string literals")
    func ignoresStrings() {
        let names = QueryParams.parse("SELECT * FROM t WHERE note = 'time is 10:30' AND id = :id")
        #expect(names == ["id"])
    }

    @Test("Ignores escaped quotes inside strings")
    func escapedQuotes() {
        let names = QueryParams.parse("SELECT * FROM t WHERE s = 'it''s :notparam' AND id = :real")
        #expect(names == ["real"])
    }

    @Test("Ignores colons in line comments")
    func lineComment() {
        let names = QueryParams.parse("SELECT * FROM t -- filter by :fake\nWHERE id = :id")
        #expect(names == ["id"])
    }

    @Test("Ignores colons in block comments")
    func blockComment() {
        let names = QueryParams.parse("SELECT * /* :fake here */ FROM t WHERE id = :id")
        #expect(names == ["id"])
    }

    @Test("Ignores colons in double-quoted identifiers")
    func quotedIdentifier() {
        let names = QueryParams.parse("SELECT \"weird:col\" FROM t WHERE id = :id")
        #expect(names == ["id"])
    }

    @Test("Param names allow underscores and digits")
    func nameChars() {
        let names = QueryParams.parse("SELECT * FROM t WHERE a = :user_id2")
        #expect(names == ["user_id2"])
    }

    @Test("No params returns empty")
    func none() {
        #expect(QueryParams.parse("SELECT * FROM t").isEmpty)
    }
}

@Suite("QueryParams.substitute")
struct QueryParamsSubstituteTests {
    @Test("Substitutes text values with quoting")
    func textValues() {
        let out = QueryParams.substitute("SELECT * FROM users WHERE name = :name",
                                         values: ["name": "Ada"])
        #expect(out == "SELECT * FROM users WHERE name = 'Ada'")
    }

    @Test("Numbers pass through unquoted")
    func numbers() {
        let out = QueryParams.substitute("SELECT * FROM t WHERE id = :id AND price > :p",
                                         values: ["id": "42", "p": "9.99"])
        #expect(out == "SELECT * FROM t WHERE id = 42 AND price > 9.99")
    }

    @Test("Escapes single quotes to prevent injection")
    func escapesQuotes() {
        let out = QueryParams.substitute("SELECT * FROM t WHERE name = :n",
                                         values: ["n": "O'Brien"])
        #expect(out == "SELECT * FROM t WHERE name = 'O''Brien'")
    }

    @Test("Injection attempt is neutralized")
    func injection() {
        let out = QueryParams.substitute("SELECT * FROM t WHERE name = :n",
                                         values: ["n": "x'; DROP TABLE t;--"])
        // The whole thing is a single quoted literal — cannot break out.
        #expect(out == "SELECT * FROM t WHERE name = 'x''; DROP TABLE t;--'")
    }

    @Test("Missing or empty value becomes NULL")
    func missing() {
        let out = QueryParams.substitute("SELECT * FROM t WHERE x = :a AND y = :b",
                                         values: ["a": ""])
        #expect(out == "SELECT * FROM t WHERE x = NULL AND y = NULL")
    }

    @Test("Repeated param substituted everywhere")
    func repeated() {
        let out = QueryParams.substitute("SELECT * FROM t WHERE a = :x OR b = :x",
                                         values: ["x": "5"])
        #expect(out == "SELECT * FROM t WHERE a = 5 OR b = 5")
    }

    @Test("Does not substitute inside casts or strings")
    func leavesCastsAndStrings() {
        let out = QueryParams.substitute("SELECT id::text FROM t WHERE note = 'a:b' AND id = :id",
                                         values: ["id": "1"])
        #expect(out == "SELECT id::text FROM t WHERE note = 'a:b' AND id = 1")
    }

    @Test("LIKE pattern: param outside quotes, wildcards in the value")
    func likePattern() {
        // Recommended way (option C): the parameter goes unquoted; the value
        // itself carries the % wildcards. substitute() quotes the whole value.
        let out = QueryParams.substitute("SELECT * FROM users WHERE name LIKE :pattern",
                                         values: ["pattern": "%Ada%"])
        #expect(out == "SELECT * FROM users WHERE name LIKE '%Ada%'")
    }

    @Test("IN with a list of numbers")
    func inNumbers() {
        let out = QueryParams.substitute("SELECT * FROM t WHERE id IN (:ids)",
                                         values: ["ids": ["1", "2", "3"]])
        #expect(out == "SELECT * FROM t WHERE id IN (1, 2, 3)")
    }

    @Test("IN with a list of text values quotes each one")
    func inText() {
        let out = QueryParams.substitute("SELECT * FROM t WHERE name IN (:names)",
                                         values: ["names": ["Ada", "Alan"]])
        #expect(out == "SELECT * FROM t WHERE name IN ('Ada', 'Alan')")
    }

    @Test("NOT IN with a list")
    func notIn() {
        let out = QueryParams.substitute("SELECT * FROM t WHERE status NOT IN (:s)",
                                         values: ["s": ["active", "pending"]])
        #expect(out == "SELECT * FROM t WHERE status NOT IN ('active', 'pending')")
    }

    @Test("Single-element list behaves like a single value")
    func singleElement() {
        let out = QueryParams.substitute("SELECT * FROM t WHERE id = :id",
                                         values: ["id": ["42"]])
        #expect(out == "SELECT * FROM t WHERE id = 42")
    }

    @Test("Empty list becomes NULL")
    func emptyList() {
        let out = QueryParams.substitute("SELECT * FROM t WHERE id IN (:ids)",
                                         values: ["ids": []])
        #expect(out == "SELECT * FROM t WHERE id IN (NULL)")
    }

    @Test("List injection attempt is neutralized per element")
    func listInjection() {
        let out = QueryParams.substitute("SELECT * FROM t WHERE name IN (:n)",
                                         values: ["n": ["ok", "x'); DROP TABLE t;--"]])
        #expect(out == "SELECT * FROM t WHERE name IN ('ok', 'x''); DROP TABLE t;--')")
    }
}
