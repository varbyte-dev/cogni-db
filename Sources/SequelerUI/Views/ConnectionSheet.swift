import SwiftUI
import SwiftData
import UniformTypeIdentifiers
import SequelerCore

/// Create / edit a connection. Ports Sequeler's `ConnectionDialog`.
///
/// Phase 1 fully supports SQLite (name, color, file path). Network fields for
/// PostgreSQL/MySQL are shown but wired up in Phase 2.
public struct ConnectionSheet: View {
    @Environment(AppState.self) private var appState
    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss

    /// The config being edited, or nil to create a new one.
    private let existing: ConnectionConfig?

    // Form state
    @State private var title: String
    @State private var kind: DatabaseKind
    @State private var color: Color
    @State private var host: String
    @State private var port: String
    @State private var databaseName: String
    @State private var username: String
    @State private var password: String
    @State private var useSSL: Bool
    @State private var filePath: String

    @State private var showingFileImporter = false
    @State private var feedback: String?
    @State private var isBusy = false

    public init(editing config: ConnectionConfig? = nil) {
        self.existing = config
        _title = State(initialValue: config?.title ?? "New Connection")
        _kind = State(initialValue: config?.kind ?? .sqlite)
        _color = State(initialValue: Color(hex: config?.color ?? "#3689E6"))
        _host = State(initialValue: config?.host ?? "127.0.0.1")
        _port = State(initialValue: config.map { String($0.port) } ?? "5432")
        _databaseName = State(initialValue: config?.databaseName ?? "")
        _username = State(initialValue: config?.username ?? "")
        _password = State(initialValue: "")
        _useSSL = State(initialValue: config?.useSSL ?? false)
        _filePath = State(initialValue: config?.filePath ?? "")
    }

    public var body: some View {
        VStack(spacing: 0) {
            headerBar
            Divider()
            Form {
                TextField("Connection Name", text: $title)
                Picker("Database Type", selection: $kind) {
                    ForEach(DatabaseKind.allCases, id: \.self) { Text($0.rawValue).tag($0) }
                }
                .onChange(of: kind) { _, newKind in
                    if let dp = newKind.defaultPort { port = String(dp) }
                }

                if kind.isFileBased {
                    sqliteSection
                } else {
                    networkSection
                }
            }
            .formStyle(.grouped)

            if let feedback {
                Text(feedback)
                    .font(.callout)
                    .foregroundStyle(feedback.hasPrefix("✓") ? .green : .red)
                    .padding(.horizontal)
            }

            Divider()
            actionBar
        }
        .frame(width: 460, height: 520)
        .fileImporter(
            isPresented: $showingFileImporter,
            allowedContentTypes: sqliteContentTypes,
            allowsMultipleSelection: false
        ) { result in
            if case .success(let urls) = result, let url = urls.first {
                filePath = url.path
                if title == "New Connection" {
                    title = url.deletingPathExtension().lastPathComponent
                }
            }
        }
    }

    // MARK: Sections

    private var headerBar: some View {
        HStack(spacing: 12) {
            Image(systemName: "cylinder.split.1x2")
                .font(.system(size: 28))
                .foregroundStyle(.tint)
            Text(title.isEmpty ? "New Connection" : title)
                .font(.title2.bold())
                .lineLimit(1)
            Spacer()
            ColorPicker("", selection: $color, supportsOpacity: false)
                .labelsHidden()
                .help("Connection color")
        }
        .padding()
    }

    private var sqliteSection: some View {
        Section("SQLite File") {
            HStack {
                TextField("File Path", text: $filePath)
                    .textFieldStyle(.roundedBorder)
                    .disabled(true)
                Button("Choose…") { showingFileImporter = true }
            }
        }
    }

    @ViewBuilder
    private var networkSection: some View {
        Section {
            TextField("Host", text: $host)
            TextField("Database Name", text: $databaseName)
            TextField("Username", text: $username)
            SecureField("Password", text: $password)
            TextField("Port", text: $port)
            Toggle("Use SSL", isOn: $useSSL)
        }
    }

    private var actionBar: some View {
        HStack {
            Button("Test Connection") { Task { await testConnection() } }
                .disabled(!canAttempt || isBusy)
            Spacer()
            Button("Close") { dismiss() }
            Button("Save") { save(); dismiss() }
                .disabled(!canSave)
            Button("Connect") { Task { await saveAndConnect() } }
                .keyboardShortcut(.defaultAction)
                .disabled(!canAttempt || isBusy)
        }
        .padding()
    }

    // MARK: Validation

    private var canSave: Bool {
        if kind.isFileBased { return !filePath.isEmpty }
        return !username.isEmpty
    }
    private var canAttempt: Bool { canSave }

    private var sqliteContentTypes: [UTType] {
        var types: [UTType] = [.database]
        if let sqlite = UTType(filenameExtension: "sqlite") { types.append(sqlite) }
        if let db = UTType(filenameExtension: "db") { types.append(db) }
        types.append(.data)
        return types
    }

    // MARK: Actions

    private var store: ConnectionStore { ConnectionStore(context: modelContext) }

    private func buildConfig() -> ConnectionConfig {
        let config = existing ?? ConnectionConfig()
        config.title = title
        config.kind = kind
        config.color = color.toHex()
        config.host = host
        config.port = Int(port) ?? (kind.defaultPort ?? 0)
        config.databaseName = databaseName
        config.username = username
        config.useSSL = useSSL
        config.filePath = kind.isFileBased ? filePath : nil
        return config
    }

    private func save() {
        let config = buildConfig()
        let pw = password.isEmpty ? nil : password
        if existing == nil {
            try? store.add(config, password: pw)
        } else {
            try? store.update(config, password: pw)
        }
    }

    private func testConnection() async {
        isBusy = true
        feedback = "Testing connection…"
        defer { isBusy = false }
        let config = buildConfig()
        let override = password.isEmpty ? nil : password
        if let error = await appState.test(config: config, overridePassword: override) {
            feedback = error
        } else {
            feedback = "✓ Successfully connected!"
        }
    }

    private func saveAndConnect() async {
        isBusy = true
        defer { isBusy = false }
        save()
        let config = buildConfig()
        let override = password.isEmpty ? nil : password
        let ok = await appState.connect(using: config, overridePassword: override)
        if ok {
            dismiss()
        } else {
            feedback = appState.lastError ?? "Connection failed."
        }
    }
}
