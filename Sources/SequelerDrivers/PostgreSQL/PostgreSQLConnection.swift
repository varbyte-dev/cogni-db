import Foundation
import PostgresNIO
import NIOCore
import NIOSSL
import Logging
import SequelerCore

/// PostgreSQL driver backed by PostgresNIO's `PostgresClient`.
/// Conforms to `SQLDatabase`. As an `actor`, connection state is isolated.
public actor PostgreSQLConnection: SQLDatabase {
    private let config: PostgresClient.Configuration
    private let databaseName: String
    private let builder = PostgreSQLSQL()
    private let logger = Logger(label: "sequeler.postgresql")

    private var client: PostgresClient?
    private var runTask: Task<Void, Never>?

    public init(
        host: String,
        port: Int,
        username: String,
        password: String?,
        database: String,
        useTLS: Bool
    ) {
        self.databaseName = database
        var tls: PostgresClient.Configuration.TLS = .disable
        if useTLS {
            // Prefer TLS but tolerate self-signed certs common in dev.
            var tlsConfig = TLSConfiguration.makeClientConfiguration()
            tlsConfig.certificateVerification = .none
            tls = .prefer(tlsConfig)
        }
        self.config = PostgresClient.Configuration(
            host: host,
            port: port,
            username: username,
            password: password,
            database: database.isEmpty ? nil : database,
            tls: tls
        )
    }

    // MARK: DatabaseConnection

    public var isConnected: Bool { client != nil }

    public func connect() async throws {
        guard client == nil else { return }
        let client = PostgresClient(configuration: config)
        // PostgresClient requires its run() loop to be active for the lifetime
        // of the connection. We hold it in a Task tied to this actor.
        let task = Task { await client.run() }
        self.client = client
        self.runTask = task
        // Probe the connection so failures surface immediately.
        do {
            _ = try await client.query("SELECT 1", logger: logger)
        } catch {
            await teardown()
            throw SequelerCore.DatabaseError.connectionFailed(error.localizedDescription)
        }
    }

    public func disconnect() async throws {
        await teardown()
    }

    public func test() async throws {
        let probe = PostgresClient(configuration: config)
        let task = Task { await probe.run() }
        defer { task.cancel() }
        do {
            _ = try await probe.query("SELECT 1", logger: logger)
        } catch {
            throw SequelerCore.DatabaseError.connectionFailed(error.localizedDescription)
        }
    }

    public func listSchemas() async throws -> [String] {
        let result = try await fetchRows(query: builder.showSchemaSQL(), parameters: [])
        return result.rows.compactMap { $0.first?.textValue }
    }

    public func listTables(in schema: String) async throws -> [TableInfo] {
        let result = try await fetchRows(query: builder.tableListSQL(), parameters: [])
        return result.rows.map { row in
            let name = row.first?.textValue ?? ""
            // reltuples (approx row estimate) is the second column.
            let count = row.count > 1 ? row[1].intValue : nil
            return TableInfo(name: name, rowCount: count)
        }
    }

    public func fetchRows(query: String, parameters: [SQLValue]) async throws -> QueryResult {
        let client = try requireClient()
        do {
            let postgresQuery = Self.makeQuery(query, parameters: parameters)
            let rowSequence = try await client.query(postgresQuery, logger: logger)

            let columns = rowSequence.columns.enumerated().map { index, col in
                ColumnInfo(id: index, name: col.name, typeName: String(describing: col.dataType))
            }
            var rows: [[SQLValue]] = []
            for try await row in rowSequence {
                var values: [SQLValue] = []
                for cell in row {
                    values.append(Self.mapCell(cell))
                }
                rows.append(values)
            }
            return QueryResult(columns: columns, rows: rows, totalCount: rows.count)
        } catch let error as SequelerCore.DatabaseError {
            throw error
        } catch {
            throw SequelerCore.DatabaseError.queryFailed(error.localizedDescription)
        }
    }

    @discardableResult
    public func execute(statement: String, parameters: [SQLValue]) async throws -> Int {
        let client = try requireClient()
        do {
            let query = Self.makeQuery(statement, parameters: parameters)
            _ = try await client.query(query, logger: logger)
            // PostgresNIO does not surface affected-row counts on this API path;
            // return 0 as a neutral value (the UI shows "executed").
            return 0
        } catch {
            throw SequelerCore.DatabaseError.queryFailed(error.localizedDescription)
        }
    }

    // MARK: SQLDatabase (delegates to PostgreSQLSQL)

    public nonisolated func showSchemaSQL() -> String { builder.showSchemaSQL() }
    public nonisolated func tableListSQL(schema: String) -> String { builder.tableListSQL() }
    public nonisolated func tableStructureSQL(table: String, orderBy: String?, sort: SortDirection) -> String {
        builder.tableStructureSQL(table: table, orderBy: orderBy, sort: sort)
    }
    public nonisolated func tableContentSQL(table: String, orderBy: String?, sort: SortDirection, page: Int, limit: Int) -> String {
        builder.tableContentSQL(table: table, orderBy: orderBy, sort: sort, page: page, limit: limit)
    }
    public nonisolated func tableRelationsSQL(table: String, schema: String, orderBy: String?, sort: SortDirection) -> String {
        builder.tableRelationsSQL(table: table, schema: schema, orderBy: orderBy, sort: sort)
    }
    public nonisolated func editTableNameSQL(from oldName: String, to newName: String) -> String {
        builder.editTableNameSQL(from: oldName, to: newName)
    }
    public nonisolated func createDatabaseSQL(name: String) -> String { builder.createDatabaseSQL(name: name) }
    public nonisolated func deleteDatabaseSQL(name: String) -> String { builder.deleteDatabaseSQL(name: name) }
    public nonisolated func allRelationsSQL(schema: String) -> String { builder.allRelationsSQL(schema: schema) }
    public nonisolated func quotedIdentifier(_ name: String) -> String { builder.quotedIdentifier(name) }
    public nonisolated func quotedLiteral(_ value: String) -> String { builder.quotedLiteral(value) }

    // MARK: Private helpers

    private func requireClient() throws -> PostgresClient {
        guard let client else { throw SequelerCore.DatabaseError.notConnected }
        return client
    }

    private func teardown() async {
        runTask?.cancel()
        runTask = nil
        client = nil
    }

    /// Build a `PostgresQuery` with positional binding. PostgresNIO uses $1, $2…
    /// placeholders; we translate `?` occurrences to those.
    private static func makeQuery(_ sql: String, parameters: [SQLValue]) -> PostgresQuery {
        guard !parameters.isEmpty else {
            return PostgresQuery(unsafeSQL: sql)
        }
        var bindings = PostgresBindings(capacity: parameters.count)
        for param in parameters {
            switch param {
            case .null: bindings.appendNull()
            case .text(let s): bindings.append(s)
            case .integer(let i): bindings.append(i)
            case .real(let d): bindings.append(d)
            case .bool(let b): bindings.append(b)
            case .blob(let data): bindings.append([UInt8](data))
            }
        }
        // Translate ? placeholders to $1, $2, ...
        var index = 0
        var translated = ""
        for char in sql {
            if char == "?" {
                index += 1
                translated += "$\(index)"
            } else {
                translated.append(char)
            }
        }
        return PostgresQuery(unsafeSQL: translated, binds: bindings)
    }

    /// Map a PostgresCell to a SQLValue, dispatching on the column's Postgres
    /// type so dates/timestamps are decoded as dates (not garbled numbers or
    /// nulls) and rendered in a readable form.
    private static func mapCell(_ cell: PostgresCell) -> SQLValue {
        guard cell.bytes != nil else { return .null }

        switch cell.dataType {
        case .date:
            if let date = try? cell.decode(Date.self, context: .default) {
                return .text(ValueFormatter.string(from: date, dateOnly: true))
            }
        case .timestamp, .timestamptz:
            if let date = try? cell.decode(Date.self, context: .default) {
                return .text(ValueFormatter.string(from: date))
            }
        case .time, .timetz:
            // Time-of-day has no binary Date decoder; keep the text form.
            if let string = try? cell.decode(String.self, context: .default) {
                return .text(string)
            }
        case .bool:
            if let bool = try? cell.decode(Bool.self, context: .default) {
                return .bool(bool)
            }
        case .int2, .int4, .int8:
            if let int = try? cell.decode(Int64.self, context: .default) {
                return .integer(int)
            }
        case .float4, .float8, .numeric:
            if let double = try? cell.decode(Double.self, context: .default) {
                return .real(double)
            }
        default:
            break
        }

        // Fallback: try text, then numeric types, then null.
        if let string = try? cell.decode(String.self, context: .default) {
            return .text(string)
        }
        if let int = try? cell.decode(Int64.self, context: .default) {
            return .integer(int)
        }
        if let double = try? cell.decode(Double.self, context: .default) {
            return .real(double)
        }
        return .null
    }
}

private extension SQLValue {
    var textValue: String? {
        if case .text(let s) = self { return s }
        if case .integer(let i) = self { return String(i) }
        return nil
    }
    var intValue: Int? {
        switch self {
        case .integer(let i): return Int(i)
        case .real(let d): return Int(d)
        case .text(let s): return Int(s) ?? Int(Double(s) ?? 0)
        default: return nil
        }
    }
}
