import SwiftUI
import SequelerCore

/// Which read-only table view is being shown.
enum TableViewMode {
    case structure
    case content
    case relations

    var resultNoun: String {
        switch self {
        case .structure: return "Fields"
        case .content: return "Entries"
        case .relations: return "Constraints"
        }
    }
}

/// Shared view for the Structure / Content / Relations tabs.
///
/// Content uses incremental loading (infinite scroll): it fetches the first
/// batch and appends more as the user nears the end, so large tables stay
/// responsive. Structure/Relations load once (they are short lists).
struct TableDataView: View {
    @Environment(AppState.self) private var appState
    let mode: TableViewMode
    let table: String?
    /// Real row count of the table (from the sidebar badge), for "has more".
    let tableRowCount: Int?

    @State private var result: QueryResult?
    @State private var isLoading = false      // initial load
    @State private var isLoadingMore = false  // appending a batch
    @State private var error: String?
    @State private var loadedPages = 1
    @State private var orderBy: String?
    @State private var ascending = true
    /// For the Relations tab: list of FKs for the selected table, or the full ERD.
    @State private var relationsAsDiagram = true

    init(mode: TableViewMode, table: String?, tableRowCount: Int? = nil) {
        self.mode = mode
        self.table = table
        self.tableRowCount = tableRowCount
    }

    var body: some View {
        VStack(spacing: 0) {
            if mode == .relations {
                relationsSwitcher
                Divider()
            }
            if mode == .relations && relationsAsDiagram {
                ERDView()
            } else {
                content
                Divider()
                infoBar
            }
        }
        // Reload from scratch when the table, sort, or batch size changes.
        .task(id: reloadKey) { await reloadFromStart() }
    }

    /// Toggle between the FK list (of the selected table) and the full ERD diagram.
    private var relationsSwitcher: some View {
        HStack {
            Picker("", selection: $relationsAsDiagram) {
                Label("Diagram", systemImage: "circle.grid.cross").tag(true)
                Label("List", systemImage: "list.bullet").tag(false)
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            .fixedSize()
            Spacer()
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
    }

    /// Changing any of these restarts the query from page 1.
    private var reloadKey: String {
        "\(table ?? "")|\(mode.resultNoun)|\(orderBy ?? "")|\(ascending)|\(appState.settings.limitResults)|\(relationsAsDiagram)"
    }

    @ViewBuilder
    private var content: some View {
        if table == nil {
            ContentUnavailableView("Select Table",
                systemImage: "tablecells",
                description: Text("Select a table from the left sidebar to activate this view."))
        } else if isLoading {
            VStack { Spacer(); ProgressView(); Spacer() }
        } else if let error {
            ContentUnavailableView("Error", systemImage: "exclamationmark.triangle", description: Text(error))
        } else if let result {
            if result.isEmpty && mode == .relations {
                ContentUnavailableView("No Relations",
                    systemImage: "arrow.triangle.branch",
                    description: Text("This table has no foreign key relationships."))
            } else if result.columns.isEmpty {
                ContentUnavailableView("No Results",
                    systemImage: "tablecells",
                    description: Text("This view returned no data."))
            } else {
                ResultTableView(
                    result: result,
                    isLoadingMore: isLoadingMore,
                    hasMore: mode == .content && hasMore,
                    onSort: { column, asc in
                        orderBy = column
                        ascending = asc
                    },
                    onLoadMore: mode == .content ? { Task { await loadMore() } } : nil
                )
            }
        } else {
            Color.clear
        }
    }

    private var infoBar: some View {
        HStack {
            if mode == .content {
                pageSizeSelector
            }
            Spacer()
            Text(resultMessage)
                .font(.caption)
                .foregroundStyle(.secondary)
            Button { Task { await reloadFromStart() } } label: {
                Image(systemName: "arrow.clockwise")
            }
            .buttonStyle(.borderless)
            .help("Reload Results")
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
    }

    /// Lets the user pick the batch size: preset options plus a free-form field.
    @ViewBuilder
    private var pageSizeSelector: some View {
        let presets = [25, 50, 100, 250, 500, 1000]
        HStack(spacing: 4) {
            Menu {
                ForEach(presets, id: \.self) { size in
                    Button {
                        setPageSize(size)
                    } label: {
                        if appState.settings.limitResults == size {
                            Label("\(size) per batch", systemImage: "checkmark")
                        } else {
                            Text("\(size) per batch")
                        }
                    }
                }
            } label: {
                Text("\(appState.settings.limitResults) / batch")
                    .font(.caption)
            }
            .menuStyle(.borderlessButton)
            .fixedSize()

            TextField("", value: pageSizeBinding, format: .number)
                .textFieldStyle(.roundedBorder)
                .frame(width: 56)
                .font(.caption)
                .help("Rows per batch")
        }
    }

    private var pageSizeBinding: Binding<Int> {
        Binding(
            get: { appState.settings.limitResults },
            set: { newValue in setPageSize(newValue) }
        )
    }

    private func setPageSize(_ size: Int) {
        let clamped = max(1, size)
        guard clamped != appState.settings.limitResults else { return }
        appState.settings.limitResults = clamped
    }

    // MARK: Derived state

    private var loadedRowCount: Int { result?.rowCount ?? 0 }

    private var tableRowCountValue: Int {
        tableRowCount ?? result?.totalCount ?? 0
    }

    /// Whether more rows can be loaded. If we know the table's total, compare to
    /// loaded rows; otherwise assume more while the last batch was full.
    private var hasMore: Bool {
        guard mode == .content, let result else { return false }
        let batch = max(appState.settings.limitResults, 1)
        if let total = tableRowCount {
            return loadedRowCount < total
        }
        // Unknown total: more likely if the last fetch filled a whole batch.
        return result.rowCount == batch * loadedPages
    }

    private var resultMessage: String {
        guard let result else { return "" }
        if mode == .content {
            let total = tableRowCountValue
            if total > 0 {
                return "\(result.rowCount) of \(total) \(mode.resultNoun)"
            }
        }
        return "\(result.rowCount) \(mode.resultNoun)"
    }

    // MARK: Loading

    private func currentSQL(page: Int, limit: Int) -> String? {
        guard let table, let sqlDB = appState.activeConnection?.sqlDatabase else { return nil }
        let schema = appState.activeConfig?.databaseName ?? "main"
        let sort: SortDirection = ascending ? .ascending : .descending
        switch mode {
        case .structure:
            return sqlDB.tableStructureSQL(table: table, orderBy: orderBy, sort: sort)
        case .content:
            return sqlDB.tableContentSQL(table: table, orderBy: orderBy, sort: sort, page: page, limit: limit)
        case .relations:
            return sqlDB.tableRelationsSQL(table: table, schema: schema, orderBy: orderBy, sort: sort)
        }
    }

    /// Load the first batch, replacing any existing result.
    private func reloadFromStart() async {
        guard table != nil, let connection = appState.activeConnection else {
            result = nil
            return
        }
        isLoading = true
        error = nil
        loadedPages = 1
        defer { isLoading = false }

        let limit = appState.settings.limitResults
        guard let sql = currentSQL(page: 1, limit: limit) else {
            error = "This operation is not supported for the current engine."
            return
        }
        do {
            result = try await connection.fetchRows(query: sql)
        } catch {
            self.error = error.localizedDescription
            result = nil
        }
    }

    /// Fetch the next batch and append it to the current result.
    private func loadMore() async {
        guard mode == .content, hasMore, !isLoadingMore, !isLoading,
              let connection = appState.activeConnection,
              let existing = result
        else { return }

        isLoadingMore = true
        defer { isLoadingMore = false }

        let limit = appState.settings.limitResults
        let nextPage = loadedPages + 1
        guard let sql = currentSQL(page: nextPage, limit: limit) else { return }

        do {
            let batch = try await connection.fetchRows(query: sql)
            guard !batch.rows.isEmpty else { return }
            // Append rows, keeping the original columns.
            let merged = QueryResult(
                columns: existing.columns,
                rows: existing.rows + batch.rows,
                totalCount: tableRowCount ?? existing.totalCount
            )
            result = merged
            loadedPages = nextPage
        } catch {
            self.error = error.localizedDescription
        }
    }
}
