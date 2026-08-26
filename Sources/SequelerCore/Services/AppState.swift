import Foundation
import Observation

/// Central observable state that drives the top-level UI switch.
///
/// Equivalent to Sequeler's dual `Gtk.Stack`: `isConnected` decides whether the
/// sidebar shows the Library or the schema, and the main area shows Welcome or
/// the database view.
@MainActor
@Observable
public final class AppState {
    /// The currently active connection, if any.
    public private(set) var activeConnection: (any DatabaseConnection)?

    /// The config backing the active connection (for title/subtitle display).
    public private(set) var activeConfig: ConnectionConfig?

    /// Whether a connection is currently open.
    public var isConnected: Bool { activeConnection != nil }

    /// Shared settings.
    public let settings: AppSettings

    /// Factory that builds a connection for a config and an optional password.
    /// Injected by the app layer so Core stays decoupled from the Drivers module.
    private let connectionFactory: @Sendable (ConnectionConfig, String?) throws -> any DatabaseConnection

    /// Keychain access to resolve stored passwords for network engines.
    private let keychain: KeychainService

    /// Non-nil while a connection attempt is in flight (drives the spinner).
    public private(set) var connectingConfigID: UUID?

    /// Last connection error message, if any (surfaced to the UI).
    public var lastError: String?

    public init(
        settings: AppSettings = AppSettings(),
        keychain: KeychainService = KeychainService(),
        connectionFactory: @escaping @Sendable (ConnectionConfig, String?) throws -> any DatabaseConnection = { _, _ in
            throw DatabaseError.unsupportedOperation("No driver factory configured")
        }
    ) {
        self.settings = settings
        self.keychain = keychain
        self.connectionFactory = connectionFactory
    }

    // MARK: AI

    /// The stored AI API key (empty if not configured).
    public var aiKey: String {
        get { ((try? keychain.aiKey()) ?? nil) ?? "" }
        set { try? keychain.setAIKey(newValue) }
    }

    /// Whether AI generation is usable (key present + a connection to describe).
    public var canGenerateAI: Bool {
        !aiKey.isEmpty && isConnected
    }

    /// Build the schema context string from the active connection (ground truth).
    public func buildSchemaContext() async -> String {
        guard let connection = activeConnection, let config = activeConfig else { return "" }
        let schemaName = config.databaseName.isEmpty ? "main" : config.databaseName
        var tables: [SchemaContext.Table] = []
        if let list = try? await connection.listTables(in: schemaName),
           let sqlDB = connection.sqlDatabase {
            for t in list {
                var columns: [SchemaContext.Column] = []
                let structSQL = sqlDB.tableStructureSQL(table: t.name, orderBy: nil, sort: .ascending)
                if let result = try? await connection.fetchRows(query: structSQL) {
                    // The first column of a structure result is the column name;
                    // the second (when present) is its type.
                    for row in result.rows {
                        let name = row.first?.displayString ?? ""
                        let type = row.count > 1 ? row[1].displayString : nil
                        if !name.isEmpty { columns.append(.init(name: name, type: type)) }
                    }
                }
                tables.append(.init(name: t.name, columns: columns))
            }
        }
        return SchemaContext.render(engine: config.kind.rawValue, tables: tables)
    }

    /// Generate a SQL query from a natural-language prompt using the configured
    /// AI endpoint, grounded in the active connection's schema.
    public func generateSQL(from prompt: String) async throws -> String {
        let service = AICompletionService(
            baseURL: settings.aiBaseURL,
            model: settings.aiModel,
            apiKey: aiKey
        )
        let schema = await buildSchemaContext()
        let engine = activeConfig?.kind.rawValue ?? "SQL"
        return try await service.generateSQL(prompt: prompt, schema: schema, engine: engine)
    }

    /// Resolve the stored password for a config (nil for SQLite or if absent).
    private func resolvePassword(for config: ConnectionConfig) -> String? {
        guard !config.kind.isFileBased else { return nil }
        return try? keychain.password(for: config.id.uuidString)
    }

    /// Attempt to open a connection for the given config. On success, becomes the
    /// active connection and flips `isConnected`. On failure, sets `lastError`.
    /// `overridePassword` lets the connection sheet pass a freshly-typed password
    /// that may not be in Keychain yet.
    /// Returns true on success.
    @discardableResult
    public func connect(using config: ConnectionConfig, overridePassword: String? = nil) async -> Bool {
        lastError = nil
        connectingConfigID = config.id
        defer { connectingConfigID = nil }
        do {
            let password = overridePassword ?? resolvePassword(for: config)
            let connection = try connectionFactory(config, password)
            try await connection.connect()
            setActive(connection: connection, config: config)
            return true
        } catch let error as DatabaseError {
            lastError = Self.describe(error)
            return false
        } catch {
            lastError = error.localizedDescription
            return false
        }
    }

    /// Test a connection without keeping it open. Returns nil on success, or an
    /// error message on failure.
    public func test(config: ConnectionConfig, overridePassword: String? = nil) async -> String? {
        do {
            let password = overridePassword ?? resolvePassword(for: config)
            let connection = try connectionFactory(config, password)
            try await connection.test()
            return nil
        } catch let error as DatabaseError {
            return Self.describe(error)
        } catch {
            return error.localizedDescription
        }
    }

    private static func describe(_ error: DatabaseError) -> String {
        switch error {
        case .notConnected: return "Not connected."
        case .connectionFailed(let m): return "Connection failed: \(m)"
        case .queryFailed(let m): return "Query failed: \(m)"
        case .invalidConfiguration(let m): return "Invalid configuration: \(m)"
        case .unsupportedOperation(let m): return m
        }
    }

    /// Header title, e.g. "Connected to My DB".
    public var headerTitle: String {
        guard let config = activeConfig else { return "CogniDB" }
        return "Connected to \(config.title)"
    }

    /// Header subtitle, e.g. "user@host".
    public var headerSubtitle: String? {
        guard let config = activeConfig, !config.kind.isFileBased else { return nil }
        return "\(config.username)@\(config.host)"
    }

    /// Mark a connection as active (called after a successful open).
    public func setActive(connection: any DatabaseConnection, config: ConnectionConfig) {
        self.activeConnection = connection
        self.activeConfig = config
    }

    /// Close the active connection and return to the welcome/library state.
    public func logout() async {
        if let connection = activeConnection {
            try? await connection.disconnect()
        }
        self.activeConnection = nil
        self.activeConfig = nil
    }
}
