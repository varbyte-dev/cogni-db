import Foundation

public extension DatabaseConnection {
    /// Returns self as an `SQLDatabase` if this engine speaks SQL, else nil.
    /// Because `SQLDatabase`'s generation methods are `nonisolated`, callers can
    /// invoke them synchronously without hopping onto the actor.
    nonisolated var sqlDatabase: (any SQLDatabase)? {
        self as? any SQLDatabase
    }
}
