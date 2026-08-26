import Foundation
import GRDB
import SequelerCore

/// Bridges the engine-agnostic `SQLValue` (defined in SequelerCore, which knows
/// nothing about GRDB) to and from GRDB's `DatabaseValue`. Living in the Drivers
/// target keeps Core free of any database-library dependency.
extension SQLValue {
    /// Build a `SQLValue` from a GRDB `DatabaseValue`, mapping SQLite storage
    /// classes directly. NULLs become `.null`.
    init(databaseValue: DatabaseValue) {
        switch databaseValue.storage {
        case .null:
            self = .null
        case .int64(let int64):
            self = .integer(int64)
        case .double(let double):
            self = .real(double)
        case .string(let string):
            self = .text(string)
        case .blob(let data):
            self = .blob(data)
        }
    }

    /// Convert to a GRDB `DatabaseValue` for parameter binding.
    var databaseValue: DatabaseValue {
        switch self {
        case .null:            return .null
        case .text(let s):     return s.databaseValue
        case .integer(let i):  return i.databaseValue
        case .real(let d):     return d.databaseValue
        case .blob(let data):  return data.databaseValue
        case .bool(let b):     return (b ? 1 : 0).databaseValue
        }
    }
}
