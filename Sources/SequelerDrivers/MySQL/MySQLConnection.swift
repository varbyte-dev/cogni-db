import Foundation
import MySQLNIO
import NIOCore
import NIOPosix
import Logging
import SequelerCore

/// MySQL/MariaDB driver backed by MySQLNIO.
/// Conforms to `SQLDatabase`. As an `actor`, connection state is isolated.
public actor MySQLConnection: SQLDatabase {
    private let host: String
    private let port: Int
    private let username: String
    private let password: String?
    private let database: String
    private let useTLS: Bool
    private let builder = MySQLSQL()
    private let logger = Logger(label: "sequeler.mysql")

    private var eventLoopGroup: (any EventLoopGroup)?
    private var connection: MySQLNIO.MySQLConnection?

    public init(
        host: String,
        port: Int,
        username: String,
        password: String?,
        database: String,
        useTLS: Bool
    ) {
        self.host = host
        self.port = port
        self.username = username
        self.password = password
        self.database = database
        self.useTLS = useTLS
    }

    // MARK: DatabaseConnection

    public var isConnected: Bool { connection != nil }

    public func connect() async throws {
        guard connection == nil else { return }
        let group = MultiThreadedEventLoopGroup(numberOfThreads: 1)
        self.eventLoopGroup = group
        do {
            let address = try SocketAddress.makeAddressResolvingHost(host, port: port)
            let tls: TLSConfiguration? = useTLS ? {
                var c = TLSConfiguration.makeClientConfiguration()
                c.certificateVerification = .none
                return c
            }() : nil
            let conn = try await MySQLNIO.MySQLConnection.connect(
                to: address,
                username: username,
                database: database,
                password: password,
                tlsConfiguration: tls,
                logger: logger,
                on: group.next()
            ).get()
            self.connection = conn
        } catch {
            try? await group.shutdownGracefully()
            self.eventLoopGroup = nil
            throw SequelerCore.DatabaseError.connectionFailed(error.localizedDescription)
        }
    }

    public func disconnect() async throws {
        if let connection {
            try? await connection.close().get()
        }
        connection = nil
        if let eventLoopGroup {
            try? await eventLoopGroup.shutdownGracefully()
        }
        eventLoopGroup = nil
    }

    public func test() async throws {
        try await connect()
        try await disconnect()
    }

    public func listSchemas() async throws -> [String] {
        let result = try await fetchRows(query: builder.showSchemaSQL(), parameters: [])
        return result.rows.compactMap { $0.first?.textValue }
    }

    public func listTables(in schema: String) async throws -> [TableInfo] {
        let target = schema.isEmpty ? database : schema
        let result = try await fetchRows(query: builder.tableListSQL(schema: target), parameters: [])
        return result.rows.map { row in
            let name = row.first?.textValue ?? ""
            let count = row.count > 1 ? row[1].intValue : nil
            return TableInfo(name: name, rowCount: count)
        }
    }

    public func fetchRows(query: String, parameters: [SQLValue]) async throws -> QueryResult {
        let conn = try requireConnection()
        do {
            let mysqlRows = try await conn.query(query, parameters.map { $0.mysqlData }).get()
            guard let first = mysqlRows.first else {
                return QueryResult(columns: [], rows: [], totalCount: 0)
            }
            let columnNames = first.columnDefinitions.map(\.name)
            let columns = columnNames.enumerated().map { index, name in
                ColumnInfo(id: index, name: name, typeName: nil)
            }
            let rows: [[SQLValue]] = mysqlRows.map { row in
                columnNames.map { name in
                    SQLValue(mysqlData: row.column(name))
                }
            }
            return QueryResult(columns: columns, rows: rows, totalCount: rows.count)
        } catch {
            throw SequelerCore.DatabaseError.queryFailed(error.localizedDescription)
        }
    }

    @discardableResult
    public func execute(statement: String, parameters: [SQLValue]) async throws -> Int {
        let conn = try requireConnection()
        do {
            _ = try await conn.query(statement, parameters.map { $0.mysqlData }).get()
            return 0
        } catch {
            throw SequelerCore.DatabaseError.queryFailed(error.localizedDescription)
        }
    }

    // MARK: SQLDatabase (delegates to MySQLSQL)

    public nonisolated func showSchemaSQL() -> String { builder.showSchemaSQL() }
    public nonisolated func tableListSQL(schema: String) -> String { builder.tableListSQL(schema: schema) }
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

    // MARK: Private

    private func requireConnection() throws -> MySQLNIO.MySQLConnection {
        guard let connection else { throw SequelerCore.DatabaseError.notConnected }
        return connection
    }
}

private extension SQLValue {
    init(mysqlData: MySQLData?) {
        guard let mysqlData, mysqlData.buffer != nil else {
            self = .null
            return
        }
        // Temporal types first: decode as Date and render readably, so
        // DATE/DATETIME/TIMESTAMP don't come through as raw or garbled text.
        switch mysqlData.type {
        case .date:
            if let date = mysqlData.date {
                self = .text(ValueFormatter.string(from: date, dateOnly: true))
                return
            }
        case .datetime, .timestamp, .timestamp2, .datetime2:
            if let date = mysqlData.date {
                self = .text(ValueFormatter.string(from: date))
                return
            }
        case .time, .time2:
            // Time-of-day: keep MySQL's textual form.
            if let string = mysqlData.string {
                self = .text(string)
                return
            }
        default:
            break
        }

        if let string = mysqlData.string {
            self = .text(string)
        } else if let int = mysqlData.int {
            self = .integer(Int64(int))
        } else if let double = mysqlData.double {
            self = .real(double)
        } else if let bool = mysqlData.bool {
            self = .bool(bool)
        } else {
            self = .null
        }
    }

    var mysqlData: MySQLData {
        switch self {
        case .null: return MySQLData.null
        case .text(let s): return MySQLData(string: s)
        case .integer(let i): return MySQLData(int: Int(i))
        case .real(let d): return MySQLData(double: d)
        case .bool(let b): return MySQLData(bool: b)
        case .blob(let data): return MySQLData(string: String(decoding: data, as: UTF8.self))
        }
    }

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
