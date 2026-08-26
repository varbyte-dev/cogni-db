import SwiftUI
import SequelerCore

/// The schema sidebar shown when connected. Ports Sequeler's `DataBaseSchema`:
/// a table list with row-count badges, search filtering, and reload.
public struct SchemaView: View {
    @Environment(AppState.self) private var appState
    @Binding var selection: TableInfo?

    @State private var tables: [TableInfo] = []
    @State private var searchText = ""
    @State private var isLoading = false
    @State private var loadError: String?

    public init(selection: Binding<TableInfo?>) {
        _selection = selection
    }

    public var body: some View {
        VStack(spacing: 0) {
            searchField
            Divider()
            content
            Divider()
            toolbar
        }
        .task(id: appState.activeConfig?.id) { await reload() }
    }

    private var searchField: some View {
        HStack {
            Image(systemName: "magnifyingglass").foregroundStyle(.secondary)
            TextField("Search Tables…", text: $searchText)
                .textFieldStyle(.plain)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
    }

    @ViewBuilder
    private var content: some View {
        if isLoading {
            VStack { Spacer(); ProgressView(); Spacer() }
        } else if let loadError {
            VStack {
                Spacer()
                ContentUnavailableView("Couldn't Load Tables", systemImage: "exclamationmark.triangle", description: Text(loadError))
                Spacer()
            }
        } else {
            List(selection: $selection) {
                Section("TABLES") {
                    ForEach(filteredTables) { table in
                        HStack {
                            Image(systemName: (table.rowCount ?? 0) == 0 ? "tablecells" : "tablecells.fill")
                                .foregroundStyle(.secondary)
                            Text(table.name).lineLimit(1)
                            Spacer()
                            if let count = table.rowCount {
                                Text("\(count)")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                                    .padding(.horizontal, 6)
                                    .padding(.vertical, 1)
                                    .background(Capsule().fill(Color.secondary.opacity(0.15)))
                            }
                        }
                        .tag(table)
                        .contextMenu {
                            Button("Copy Table Name") {
                                NSPasteboard.general.clearContents()
                                NSPasteboard.general.setString(table.name, forType: .string)
                            }
                        }
                    }
                }
            }
            .listStyle(.sidebar)
        }
    }

    private var toolbar: some View {
        HStack {
            Spacer()
            Button { Task { await reload() } } label: {
                Image(systemName: "arrow.clockwise")
            }
            .buttonStyle(.borderless)
            .help("Reload Tables")
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
    }

    private var filteredTables: [TableInfo] {
        guard !searchText.isEmpty else { return tables }
        return tables.filter { $0.name.localizedCaseInsensitiveContains(searchText) }
    }

    private func reload() async {
        guard let connection = appState.activeConnection else { return }
        isLoading = true
        loadError = nil
        defer { isLoading = false }
        do {
            let schema = appState.activeConfig?.databaseName ?? "main"
            tables = try await connection.listTables(in: schema)
        } catch {
            loadError = error.localizedDescription
            tables = []
        }
    }
}
