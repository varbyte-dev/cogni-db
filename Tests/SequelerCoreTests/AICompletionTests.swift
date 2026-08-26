import Testing
@testable import SequelerCore

@Suite("AICompletionService helpers")
struct AICompletionTests {
    @Test("Strips ```sql fences")
    func stripSqlFence() {
        let input = "```sql\nSELECT * FROM users\n```"
        #expect(AICompletionService.stripCodeFences(input) == "SELECT * FROM users")
    }

    @Test("Strips plain ``` fences")
    func stripPlainFence() {
        let input = "```\nSELECT 1\n```"
        #expect(AICompletionService.stripCodeFences(input) == "SELECT 1")
    }

    @Test("Leaves unfenced SQL untouched")
    func noFence() {
        #expect(AICompletionService.stripCodeFences("SELECT * FROM t") == "SELECT * FROM t")
    }

    @Test("System prompt includes engine and schema")
    func systemPrompt() {
        let p = AICompletionService.systemPrompt(engine: "PostgreSQL", schema: "Table users: id (int)")
        #expect(p.contains("PostgreSQL"))
        #expect(p.contains("Table users: id (int)"))
        #expect(p.contains("ONLY the SQL"))
    }

    @Test("Missing API key throws")
    func missingKey() async {
        let svc = AICompletionService(baseURL: "https://api.groq.com/openai/v1", model: "groq/compound", apiKey: "")
        await #expect(throws: AICompletionService.AIError.self) {
            _ = try await svc.generateSQL(prompt: "all users", schema: "", engine: "SQLite")
        }
    }
}

@Suite("SchemaContext")
struct SchemaContextTests {
    @Test("Renders tables and columns with types")
    func render() {
        let tables = [
            SchemaContext.Table(name: "users", columns: [
                SchemaContext.Column(name: "id", type: "INTEGER"),
                SchemaContext.Column(name: "name", type: "TEXT")
            ])
        ]
        let out = SchemaContext.render(engine: "SQLite", tables: tables)
        #expect(out.contains("Database engine: SQLite"))
        #expect(out.contains("Table users: id (INTEGER), name (TEXT)"))
    }

    @Test("Truncates when over the limit")
    func truncates() {
        let cols = (0..<500).map { SchemaContext.Column(name: "col\($0)", type: "TEXT") }
        let tables = [SchemaContext.Table(name: "big", columns: cols)]
        let out = SchemaContext.render(engine: "SQLite", tables: tables, maxCharacters: 200)
        #expect(out.count <= 220)
        #expect(out.contains("[schema truncated]"))
    }
}
