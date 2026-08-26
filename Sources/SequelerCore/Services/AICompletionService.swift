import Foundation

/// Generates SQL from a natural-language prompt using an OpenAI-compatible chat
/// endpoint (default: Groq). Mirrors the standard `POST /chat/completions` shape:
/// Bearer auth, system + user messages, response in `choices[0].message.content`.
///
/// The database schema is injected as ground truth so the model writes SQL that
/// matches the user's actual tables/columns.
public struct AICompletionService: Sendable {
    public enum AIError: Error, Sendable {
        case missingAPIKey
        case invalidURL
        case http(status: Int, body: String)
        case emptyResponse
        case network(String)
    }

    private let baseURL: String
    private let model: String
    private let apiKey: String
    private let session: URLSession

    public init(baseURL: String, model: String, apiKey: String, session: URLSession = .shared) {
        self.baseURL = baseURL
        self.model = model
        self.apiKey = apiKey
        self.session = session
    }

    /// Generate a SQL query for `prompt`, grounded in `schema` for `engine`.
    /// Returns the cleaned SQL (code fences stripped).
    public func generateSQL(prompt: String, schema: String, engine: String) async throws -> String {
        guard !apiKey.isEmpty else { throw AIError.missingAPIKey }
        guard let url = URL(string: baseURL.trimmingCharacters(in: .init(charactersIn: "/")) + "/chat/completions") else {
            throw AIError.invalidURL
        }

        let system = Self.systemPrompt(engine: engine, schema: schema)

        let payload: [String: Any] = [
            "model": model,
            "messages": [
                ["role": "system", "content": system],
                ["role": "user", "content": prompt]
            ],
            "temperature": 0.2,        // low temperature → deterministic SQL
            "max_tokens": 1024
        ]

        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("Bearer \(apiKey)", forHTTPHeaderField: "Authorization")
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = try JSONSerialization.data(withJSONObject: payload)

        let data: Data
        let response: URLResponse
        do {
            (data, response) = try await session.data(for: request)
        } catch {
            throw AIError.network(error.localizedDescription)
        }

        if let http = response as? HTTPURLResponse, !(200...299).contains(http.statusCode) {
            let body = String(data: data, encoding: .utf8) ?? ""
            throw AIError.http(status: http.statusCode, body: body)
        }

        guard
            let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
            let choices = json["choices"] as? [[String: Any]],
            let message = choices.first?["message"] as? [String: Any],
            let content = message["content"] as? String
        else {
            throw AIError.emptyResponse
        }

        let sql = Self.stripCodeFences(content).trimmingCharacters(in: .whitespacesAndNewlines)
        guard !sql.isEmpty else { throw AIError.emptyResponse }
        return sql
    }

    // MARK: Helpers

    static func systemPrompt(engine: String, schema: String) -> String {
        """
        You are an expert SQL assistant for a \(engine) database.
        Generate a single valid SQL query that satisfies the user's request.
        Use ONLY the tables and columns from the schema below as ground truth.
        Respond with ONLY the SQL query — no explanation, no markdown, no comments.

        Schema:
        \(schema)
        """
    }

    /// Remove ```sql ... ``` or ``` ... ``` fences the model may wrap around SQL.
    static func stripCodeFences(_ text: String) -> String {
        var s = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard s.hasPrefix("```") else { return s }
        // Drop the opening fence line (``` or ```sql).
        if let firstNewline = s.firstIndex(of: "\n") {
            s = String(s[s.index(after: firstNewline)...])
        }
        // Drop the trailing fence.
        if let range = s.range(of: "```", options: .backwards) {
            s = String(s[..<range.lowerBound])
        }
        return s.trimmingCharacters(in: .whitespacesAndNewlines)
    }
}
