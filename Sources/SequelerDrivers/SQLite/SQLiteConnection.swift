import Foundation
import GRDB
import SequelerCore

/// SQLite driver backed by GRDB's `DatabaseQueue`.
///
/// Conforms to `SQLDatabase`. As an `actor`, all access to the underlying
/// connection is serialized — safe under Swift 6 strict concurrency. This
/// replaces Sequeler's manual `Thread + Idle + yield` pattern with `async`.
public actor SQLiteConnection: SQLDatabase {
    private let filePath: String
    private let builder = SQLiteSQL()
    private var queue: DatabaseQueue?

    public init(filePath: String) {
        self.filePath = filePath
    }

    // MARK: DatabaseConnection

    public var isConnected: Bool { queue != nil }

    public func connect() async throws {
        guard queue == nil else { return }
        do {
            queue = try DatabaseQueue(path: filePath)
        } catch {
            throw SequelerCore.DatabaseError.connectionFailed(error.localizedDescription)
        }
    }

    public func disconnect() async throws {
        queue = nil // GRDB closes the connection when the queue is deallocated.
    }

    public func test() async throws {
        // Opening validates the file is a usable SQLite database.
        let probe: DatabaseQueue
        do {
            probe = try DatabaseQueue(path: filePath)
        } catch {
            throw SequelerCore.DatabaseError.connectionFailed(error.localizedDescription)
        }
        // A trivial query confirms the handle works.
        do {
            try await probe.read { db in
                _ = try Int.fetchOne(db, sql: "SELECT 1")
            }
        } catch {
            throw SequelerCore.DatabaseError.connectionFailed(error.localizedDescription)
        }
    }

    public func listSchemas() async throws -> [String] {
        // SQLite has a single implicit schema; expose the file name for the picker.
        [(filePath as NSString).lastPathComponent]
    }

    public func listTables(in schema: String) async throws -> [TableInfo] {
        let names = try await fetchScalarColumn(sql: builder.tableListSQL())
        var tables: [TableInfo] = []
        tables.reserveCapacity(names.count)
        for name in names {
            let count = try? await fetchRowCount(table: name)
            tables.append(TableInfo(name: name, rowCount: count))
        }
        return tables
    }

    public func fetchRows(query: String, parameters: [SQLValue]) async throws -> QueryResult {
        let db = try requireQueue()
        do {
            return try await db.read { database in
                let statementArgs = StatementArguments(parameters.map { $0.databaseValue })
                let rows = try Row.fetchAll(database, sql: query, arguments: statementArgs)
                return Self.buildResult(from: rows)
            }
        } catch let error as SequelerCore.DatabaseError {
            throw error
        } catch {
            throw SequelerCore.DatabaseError.queryFailed(error.localizedDescription)
        }
    }

    @discardableResult
    public func execute(statement: String, parameters: [SQLValue]) async throws -> Int {
        let db = try requireQueue()
        do {
            return try await db.write { database in
                let statementArgs = StatementArguments(parameters.map { $0.databaseValue })
                try database.execute(sql: statement, arguments: statementArgs)
                return database.changesCount
            }
        } catch {
            throw SequelerCore.DatabaseError.queryFailed(error.localizedDescription)
        }
    }

    // MARK: SQLDatabase (SQL generation — delegates to SQLiteSQL)

    public nonisolated func showSchemaSQL() -> String { builder.showSchemaSQL() }
    public nonisolated func tableListSQL(schema: String) -> String { builder.tableListSQL() }
    public nonisolated func tableStructureSQL(table: String, orderBy: String?, sort: SortDirection) -> String {
        builder.tableStructureSQL(table: table)
    }
    public nonisolated func tableContentSQL(table: String, orderBy: String?, sort: SortDirection, page: Int, limit: Int) -> String {
        builder.tableContentSQL(table: table, orderBy: orderBy, sort: sort, page: page, limit: limit)
    }
    public nonisolated func tableRelationsSQL(table: String, schema: String, orderBy: String?, sort: SortDirection) -> String {
        builder.tableRelationsSQL(table: table)
    }
    public nonisolated func editTableNameSQL(from oldName: String, to newName: String) -> String {
        builder.editTableNameSQL(from: oldName, to: newName)
    }
    public nonisolated func createDatabaseSQL(name: String) -> String { "" } // Not supported by SQLite
    public nonisolated func deleteDatabaseSQL(name: String) -> String { "" } // Not supported by SQLite
    public nonisolated func allRelationsSQL(schema: String) -> String { builder.allRelationsSQL() }
    public nonisolated func quotedIdentifier(_ name: String) -> String { builder.quotedIdentifier(name) }
    public nonisolated func quotedLiteral(_ value: String) -> String { builder.quotedLiteral(value) }

    // MARK: Private helpers

    private func requireQueue() throws -> DatabaseQueue {
        guard let queue else { throw SequelerCore.DatabaseError.notConnected }
        return queue
    }

    private func fetchRowCount(table: String) async throws -> Int {
        let db = try requireQueue()
        return try await db.read { database in
            try Int.fetchOne(database, sql: builder.rowCountSQL(table: table)) ?? 0
        }
    }

    private func fetchScalarColumn(sql: String) async throws -> [String] {
        let db = try requireQueue()
        return try await db.read { database in
            try String.fetchAll(database, sql: sql)
        }
    }

    /// Maps a set of GRDB rows into a `QueryResult`, sanitizing NULLs and
    /// preserving column order.
    private static func buildResult(from rows: [Row]) -> QueryResult {
        guard let first = rows.first else {
            return QueryResult(columns: [], rows: [], totalCount: 0)
        }
        let columnNames = Array(first.columnNames)
        let columns = columnNames.enumerated().map { index, name in
            ColumnInfo(id: index, name: name, typeName: nil)
        }
        let mappedRows: [[SQLValue]] = rows.map { row in
            columnNames.map { name in
                SQLValue(databaseValue: row[name])
            }
        }
        return QueryResult(columns: columns, rows: mappedRows, totalCount: rows.count)
    }
}
