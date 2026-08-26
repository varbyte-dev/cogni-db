import Testing
@testable import SequelerCore

@Suite("DatabaseKind")
struct DatabaseKindTests {
    @Test("Default ports match engine conventions")
    func defaultPorts() {
        #expect(DatabaseKind.postgresql.defaultPort == 5432)
        #expect(DatabaseKind.mysql.defaultPort == 3306)
        #expect(DatabaseKind.mariadb.defaultPort == 3306)
        #expect(DatabaseKind.sqlite.defaultPort == nil)
    }

    @Test("Only SQLite is file-based")
    func fileBased() {
        #expect(DatabaseKind.sqlite.isFileBased)
        #expect(!DatabaseKind.postgresql.isFileBased)
    }

    @Test("Database management support matches original")
    func databaseManagement() {
        #expect(DatabaseKind.mysql.supportsDatabaseManagement)
        #expect(DatabaseKind.mariadb.supportsDatabaseManagement)
        #expect(!DatabaseKind.postgresql.supportsDatabaseManagement)
        #expect(!DatabaseKind.sqlite.supportsDatabaseManagement)
    }
}
