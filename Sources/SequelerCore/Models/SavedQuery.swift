import Foundation
import SwiftData

/// A named SQL query saved by the user for reuse. Persisted with SwiftData.
@Model
public final class SavedQuery {
    /// Unique identifier.
    @Attribute(.unique) public var id: UUID
    /// User-given name shown in the saved-queries menu.
    public var name: String
    /// The SQL text.
    public var sql: String
    /// Saved values for named parameters (:param), as a JSON string.
    /// Optional so SwiftData can lightweight-migrate an older store that lacks
    /// this field (adding a non-optional field would fail migration).
    public var paramValuesJSON: String?
    /// When it was created (for ordering).
    public var createdAt: Date

    public init(id: UUID = UUID(), name: String, sql: String, paramValuesJSON: String? = "{}", createdAt: Date = Date()) {
        self.id = id
        self.name = name
        self.sql = sql
        self.paramValuesJSON = paramValuesJSON
        self.createdAt = createdAt
    }

    /// Decode the saved parameter values (list per parameter).
    /// Backward-compatible: old stores held [String:String]; each such value
    /// becomes a single-element list.
    public var paramValues: [String: [String]] {
        get {
            guard let json = paramValuesJSON, let data = json.data(using: .utf8) else { return [:] }
            if let lists = try? JSONDecoder().decode([String: [String]].self, from: data) {
                return lists
            }
            if let singles = try? JSONDecoder().decode([String: String].self, from: data) {
                return singles.mapValues { $0.isEmpty ? [] : [$0] }
            }
            return [:]
        }
        set {
            if let data = try? JSONEncoder().encode(newValue),
               let json = String(data: data, encoding: .utf8) {
                paramValuesJSON = json
            }
        }
    }
}
