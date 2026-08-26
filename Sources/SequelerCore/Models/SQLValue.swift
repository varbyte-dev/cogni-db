import Foundation

/// A type-erased value that can be bound as a SQL parameter or appear in a result set.
public enum SQLValue: Sendable, Equatable {
    case null
    case text(String)
    case integer(Int64)
    case real(Double)
    case blob(Data)
    case bool(Bool)

    // MARK: Convenience accessors

    /// Returns the value as a displayable string (for the result table).
    public var displayString: String {
        switch self {
        case .null: return "NULL"
        case .text(let s): return s
        case .integer(let i): return String(i)
        case .real(let d): return String(d)
        case .blob(let data): return "[\(data.count) bytes]"
        case .bool(let b): return b ? "true" : "false"
        }
    }
}
