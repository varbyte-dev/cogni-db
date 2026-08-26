import Testing
import SequelerCore
@testable import SequelerDrivers

@Suite("DriverFactory")
struct DriverFactoryTests {
    @Test("SQLite with a file path produces a connection")
    func sqliteProducesConnection() throws {
        let config = ConnectionConfig(kind: .sqlite, filePath: "/tmp/example.db")
        let connection = try DriverFactory.makeConnection(for: config)
        #expect(connection is SQLiteConnection)
    }

    @Test("SQLite without a file path is rejected")
    func sqliteRequiresPath() {
        let config = ConnectionConfig(kind: .sqlite, filePath: nil)
        #expect(throws: DatabaseError.self) {
            _ = try DriverFactory.makeConnection(for: config)
        }
    }

    @Test("Network drivers are created for their engines (Phase 2)")
    func networkDriversCreated() throws {
        let pg = ConnectionConfig(kind: .postgresql, host: "localhost", databaseName: "db", username: "u")
        #expect(try DriverFactory.makeConnection(for: pg, password: "p") is PostgreSQLConnection)

        let mysql = ConnectionConfig(kind: .mysql, host: "localhost", databaseName: "db", username: "u")
        #expect(try DriverFactory.makeConnection(for: mysql, password: "p") is MySQLConnection)

        let mariadb = ConnectionConfig(kind: .mariadb, host: "localhost", databaseName: "db", username: "u")
        #expect(try DriverFactory.makeConnection(for: mariadb, password: "p") is MySQLConnection)
    }
}
