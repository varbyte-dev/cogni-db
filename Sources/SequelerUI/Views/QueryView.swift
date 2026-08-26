import SwiftUI
import SwiftData
import UniformTypeIdentifiers
import CodeEditor
import SequelerCore

/// Per-tab, non-persisted result state (results are re-run, never saved).
private struct TabResults {
    var result: QueryResult?
    var affectedRows: Int?
    var error: String?
    var isRunning = false
    var isLoadingMore = false
    // Pagination state (only for paginable SELECT queries run via infinite scroll).
    var paginable = false
    var baseSQL = ""       // the query being paged (without our LIMIT/OFFSET)
    var loadedPages = 0
    var reachedEnd = false
    /// Real total row count from a parallel COUNT(*), when computed.
    var totalCount: Int?
    var countingTotal = false
}

/// The Query tab: a multi-tab SQL editor (like DataGrip/DBeaver and Sequeler's
/// original DynamicNotebook). Each tab has its own SQL, selection and results.
struct QueryView: View {
    @Environment(AppState.self) private var appState
    @Environment(QueryLog.self) private var queryLog
    @Environment(\.modelContext) private var modelContext
    @Query(sort: [SortDescriptor(\SavedQuery.createdAt, order: .reverse)])
    private var savedQueries: [SavedQuery]

    /// Owns the open tabs + persistence.
    @State private var tabsModel = QueryTabsModel()
    /// Per-tab results, keyed by tab id.
    @State private var results: [UUID: TabResults] = [:]

    // Save-query dialog
    @State private var showingSaveDialog = false
    @State private var newQueryName = ""

    // AI query generation
    @State private var aiPrompt = ""
    @State private var aiExpanded = false
    @State private var aiGenerating = false
    @State private var aiError: String?

    // Query log section
    @State private var showLog = false

    // Export state
    @State private var exportDocument: TextFileDocument?
    @State private var showingExporter = false
    @State private var exportContentType: UTType = .commaSeparatedText

    init() {}

    var body: some View {
        VStack(spacing: 0) {
            tabBar
            Divider()
            aiBar
            VSplitView {
                editor
                    .frame(minHeight: 120)
                resultsArea
                    .frame(minHeight: 160)
            }
            logSection
        }
        .alert("Save Query", isPresented: $showingSaveDialog) {
            TextField("Query name", text: $newQueryName)
            Button("Cancel", role: .cancel) { newQueryName = "" }
            Button("Save") { saveCurrentQuery() }
        } message: {
            Text("Give this query a name to reuse it later.")
        }
    }

    // MARK: AI bar

    @ViewBuilder
    private var aiBar: some View {
        VStack(spacing: 0) {
            HStack(spacing: 8) {
                Button {
                    aiExpanded.toggle()
                } label: {
                    Label("Ask AI", systemImage: "sparkles")
                        .font(.caption)
                }
                .buttonStyle(.borderless)

                if aiExpanded {
                    TextField("Describe the query in plain language…", text: $aiPrompt)
                        .textFieldStyle(.roundedBorder)
                        .onSubmit { generateWithAI() }
                        .disabled(aiGenerating)

                    if aiGenerating {
                        ProgressView().controlSize(.small)
                    } else {
                        Button("Generate") { generateWithAI() }
                            .disabled(aiPrompt.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                                      || !appState.isConnected)
                    }
                }
                Spacer()
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 6)

            if aiExpanded, let aiError {
                HStack {
                    Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(.orange)
                    Text(aiError).font(.caption).textSelection(.enabled)
                    Spacer()
                }
                .padding(.horizontal, 10)
                .padding(.bottom, 6)
            }

            if aiExpanded, !appState.isConnected {
                Text("Connect to a database first — the AI uses its schema as context.")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, 10)
                    .padding(.bottom, 6)
            }
            Divider()
        }
    }

    private func generateWithAI() {
        let prompt = aiPrompt.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !prompt.isEmpty, appState.isConnected, !aiGenerating else { return }
        if appState.aiKey.isEmpty {
            aiError = "No API key set. Add one in Settings (⌘,)."
            return
        }
        aiGenerating = true
        aiError = nil
        Task {
            defer { aiGenerating = false }
            do {
                let sql = try await appState.generateSQL(from: prompt)
                // Insert the generated SQL into the active tab's editor.
                let current = tabsModel.activeTab.sql
                let separator = current.isEmpty ? "" : "\n\n"
                tabsModel.updateActiveSQL(current + separator + sql)
                aiPrompt = ""
            } catch {
                aiError = Self.describeAIError(error)
            }
        }
    }

    private static func describeAIError(_ error: Error) -> String {
        guard let e = error as? AICompletionService.AIError else {
            return error.localizedDescription
        }
        switch e {
        case .missingAPIKey: return "No API key set. Add one in Settings."
        case .invalidURL: return "Invalid AI endpoint URL in Settings."
        case .http(let status, let body):
            let snippet = body.prefix(200)
            return "AI error \(status): \(snippet)"
        case .emptyResponse: return "The model returned no query."
        case .network(let m): return "Network error: \(m)"
        }
    }

    // MARK: Tab bar

    private var tabBar: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 2) {
                ForEach(tabsModel.tabs) { tab in
                    tabChip(tab)
                }
                Button {
                    tabsModel.newTab()
                } label: {
                    Image(systemName: "plus")
                        .padding(.horizontal, 6)
                }
                .buttonStyle(.borderless)
                .keyboardShortcut("t", modifiers: [.command])
                .help("New Query (⌘T)")
            }
            .padding(.horizontal, 6)
            .padding(.vertical, 4)
        }
    }

    private func tabChip(_ tab: QueryTabState) -> some View {
        let isActive = tab.id == tabsModel.activeTabID
        return HStack(spacing: 6) {
            Text(tab.title)
                .font(.caption)
                .lineLimit(1)
            Button {
                closeTab(tab.id)
            } label: {
                Image(systemName: "xmark")
                    .font(.system(size: 8, weight: .bold))
            }
            .buttonStyle(.borderless)
            .help("Close tab")
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 5)
        .background(
            RoundedRectangle(cornerRadius: 6)
                .fill(isActive ? Color.accentColor.opacity(0.18) : Color.secondary.opacity(0.08))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 6)
                .stroke(isActive ? Color.accentColor.opacity(0.5) : Color.clear, lineWidth: 1)
        )
        .contentShape(Rectangle())
        .onTapGesture {
            tabsModel.selectTab(tab.id)
        }
    }

    // MARK: Editor

    private var editor: some View {
        VStack(spacing: 0) {
            actionBar
            Divider()
            HSplitView {
                QueryEditorPane(
                    sql: activeSQLBinding,
                    theme: editorTheme,
                    fontSize: appState.settings.editorFontSize
                )
                .id(tabsModel.activeTabID) // each tab gets a fresh, isolated editor
                .frame(minWidth: 200)

                if !detectedParams.isEmpty {
                    paramsPanel
                        .frame(minWidth: 180, idealWidth: 220, maxWidth: 320)
                }
            }
        }
    }

    /// Named parameters (:param) detected in the active tab's SQL.
    private var detectedParams: [String] {
        QueryParams.parse(tabsModel.activeTab.sql)
    }

    /// Side panel listing each detected parameter with an editable value field.
    private var paramsPanel: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("PARAMETERS")
                .font(.caption.bold())
                .foregroundStyle(.secondary)
                .padding(.horizontal, 10)
                .padding(.vertical, 8)
            Divider()
            ScrollView {
                VStack(alignment: .leading, spacing: 8) {
                    ForEach(detectedParams, id: \.self) { name in
                        VStack(alignment: .leading, spacing: 2) {
                            Text(":\(name)")
                                .font(.system(size: 11, weight: .medium, design: .monospaced))
                                .foregroundStyle(.tint)
                            TagsInputField(tags: paramBinding(name))
                        }
                    }
                }
                .padding(10)
            }
            Spacer()
            VStack(alignment: .leading, spacing: 2) {
                Text("Type a value, press comma or ↵ to add")
                Text("Multiple values → IN (...). Empty → NULL")
                Text("For LIKE: use :param and add %value%")
            }
            .font(.caption2)
            .foregroundStyle(.secondary)
            .padding(.horizontal, 10)
            .padding(.bottom, 8)
        }
        .background(Color(nsColor: .windowBackgroundColor))
    }

    /// Binding to a single parameter's list of values, persisted on the active tab.
    private func paramBinding(_ name: String) -> Binding<[String]> {
        Binding(
            get: { tabsModel.activeTab.paramValues[name] ?? [] },
            set: { tabsModel.setParamValues($0, for: name) }
        )
    }

    /// Binding that reads/writes the active tab's SQL through the model.
    private var activeSQLBinding: Binding<String> {
        Binding(
            get: { tabsModel.activeTab.sql },
            set: { tabsModel.updateActiveSQL($0) }
        )
    }

    private var editorTheme: CodeEditor.ThemeName {
        switch appState.settings.editorTheme {
        case AppSettings.EditorTheme.solarizedDark.rawValue: return .init(rawValue: "solarized-dark")
        case AppSettings.EditorTheme.solarizedLight.rawValue: return .init(rawValue: "solarized-light")
        default: return .default
        }
    }

    private var actionBar: some View {
        HStack(spacing: 8) {
            Menu {
                if savedQueries.isEmpty {
                    Text("No saved queries")
                } else {
                    ForEach(savedQueries) { saved in
                        Button(saved.name) { open(saved) }
                    }
                    Divider()
                    Menu("Delete") {
                        ForEach(savedQueries) { saved in
                            Button(saved.name, role: .destructive) { delete(saved) }
                        }
                    }
                }
            } label: {
                Label("Saved Queries", systemImage: "books.vertical")
            }
            .menuStyle(.borderlessButton)
            .fixedSize()

            Button {
                newQueryName = tabsModel.activeTab.title
                showingSaveDialog = true
            } label: {
                Label("Save Query", systemImage: "square.and.arrow.down")
            }
            .disabled(activeSQL.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            .help("Save the current query to your library")

            if activeResults.isRunning {
                ProgressView().controlSize(.small)
                Text("Running…").font(.caption).foregroundStyle(.secondary)
            }

            Spacer()

            Button {
                Task { await run() }
            } label: {
                Label("Run Query", systemImage: "play.fill")
            }
            .keyboardShortcut(.return, modifiers: [.command])
            .disabled(activeSQL.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || activeResults.isRunning)
            .help("Run Query — runs the selected text if any (⌘⏎)")
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
    }

    // MARK: Active tab helpers

    private var activeSQL: String { tabsModel.activeTab.sql }

    private var activeResults: TabResults {
        results[tabsModel.activeTabID] ?? TabResults()
    }

    // MARK: Results area

    @ViewBuilder
    private var resultsArea: some View {
        let state = activeResults
        VStack(spacing: 0) {
            if let error = state.error {
                HStack {
                    Image(systemName: "exclamationmark.triangle.fill")
                    Text(error).textSelection(.enabled)
                    Spacer()
                }
                .font(.callout)
                .foregroundStyle(.white)
                .padding(8)
                .background(Color.red.opacity(0.8))
            }

            if let result = state.result {
                ResultTableView(
                    result: result,
                    isLoadingMore: state.isLoadingMore,
                    hasMore: state.paginable && !state.reachedEnd,
                    onLoadMore: (state.paginable && !state.reachedEnd)
                        ? { let id = tabsModel.activeTabID; Task { await loadMore(tabID: id) } }
                        : nil
                )
            } else if state.affectedRows != nil {
                ContentUnavailableView("Statement Executed",
                    systemImage: "checkmark.circle",
                    description: Text("\(state.affectedRows ?? 0) rows affected."))
            } else {
                ContentUnavailableView("No Results",
                    systemImage: "text.magnifyingglass",
                    description: Text("Write a query and press Run (⌘⏎). Select text to run only that part."))
            }

            Divider()
            infoBar(state)
        }
    }

    private func infoBar(_ state: TabResults) -> some View {
        HStack {
            if let result = state.result {
                Image(systemName: "checkmark.circle.fill").foregroundStyle(.green)
                if state.paginable && !state.reachedEnd {
                    if let total = state.totalCount {
                        Text("\(result.rowCount) of \(total) results").font(.caption)
                    } else if state.countingTotal {
                        HStack(spacing: 4) {
                            Text("\(result.rowCount) loaded").font(.caption)
                            ProgressView().controlSize(.mini)
                            Text("counting total…").font(.caption)
                        }
                    } else {
                        Text("\(result.rowCount) loaded (scroll for more)").font(.caption)
                    }
                } else {
                    Text("\(state.totalCount ?? result.rowCount) Total Results").font(.caption)
                }
            } else if let affectedRows = state.affectedRows {
                Image(systemName: "checkmark.circle.fill").foregroundStyle(.green)
                Text("\(affectedRows) Rows Affected").font(.caption)
            } else if state.error != nil {
                Image(systemName: "xmark.circle.fill").foregroundStyle(.red)
                Text("Query failed").font(.caption)
            }
            Spacer()
            // Batch size selector — controls how many rows load per fetch.
            batchSizeSelector
            if let result = state.result, !result.isEmpty {
                Menu {
                    Button("Export as CSV") { startExport(result, format: .csv) }
                    Button("Export as Text") { startExport(result, format: .text) }
                } label: {
                    Label("Export Results", systemImage: "square.and.arrow.up")
                }
                .menuStyle(.borderlessButton)
                .fixedSize()
            }
        }
        .foregroundStyle(.secondary)
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
        .fileExporter(
            isPresented: $showingExporter,
            document: exportDocument,
            contentType: exportContentType,
            defaultFilename: "query-results"
        ) { _ in }
    }

    /// Batch size selector — how many rows to fetch per page/scroll load.
    @ViewBuilder
    private var batchSizeSelector: some View {
        let presets = [25, 50, 100, 250, 500, 1000]
        Menu {
            ForEach(presets, id: \.self) { size in
                Button {
                    appState.settings.limitResults = size
                } label: {
                    if appState.settings.limitResults == size {
                        Label("\(size) per batch", systemImage: "checkmark")
                    } else {
                        Text("\(size) per batch")
                    }
                }
            }
        } label: {
            Text("\(appState.settings.limitResults) / batch").font(.caption)
        }
        .menuStyle(.borderlessButton)
        .fixedSize()
    }

    private func startExport(_ result: QueryResult, format: ResultExporter.Format) {
        let text = ResultExporter.export(result, as: format)
        exportContentType = (format == .csv) ? .commaSeparatedText : .plainText
        exportDocument = TextFileDocument(text: text, contentType: exportContentType)
        showingExporter = true
    }

    // MARK: Tabs / saved queries actions

    private func closeTab(_ id: UUID) {
        results[id] = nil
        tabsModel.closeTab(id)
    }

    private func saveCurrentQuery() {
        let name = newQueryName.trimmingCharacters(in: .whitespacesAndNewlines)
        let body = activeSQL.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty, !body.isEmpty else { return }
        let saved = SavedQuery(name: name, sql: activeSQL)
        saved.paramValues = tabsModel.activeTab.paramValues  // persist param values too
        modelContext.insert(saved)
        try? modelContext.save()
        tabsModel.renameActive(to: name) // reflect the name on the tab
        newQueryName = ""
    }

    /// Loading a saved query opens it in a NEW tab (never overwrites).
    private func open(_ saved: SavedQuery) {
        tabsModel.openTab(title: saved.name, sql: saved.sql, paramValues: saved.paramValues)
    }

    private func delete(_ saved: SavedQuery) {
        modelContext.delete(saved)
        try? modelContext.save()
    }

    // MARK: Query log (collapsible)

    @ViewBuilder
    private var logSection: some View {
        Divider()
        VStack(spacing: 0) {
            // Header bar (always visible) — click to expand/collapse.
            Button {
                withAnimation(.easeInOut(duration: 0.15)) { showLog.toggle() }
            } label: {
                HStack(spacing: 6) {
                    Image(systemName: showLog ? "chevron.down" : "chevron.right")
                        .font(.system(size: 9, weight: .bold))
                    Image(systemName: "clock.arrow.circlepath")
                    Text("Query Log").font(.caption.bold())
                    if let last = queryLog.entries.first {
                        Text("· last \(Self.formatMs(last.durationMs))")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                    if !queryLog.entries.isEmpty {
                        Text("\(queryLog.entries.count)")
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                    }
                }
                .contentShape(Rectangle())
                .padding(.horizontal, 10)
                .padding(.vertical, 6)
            }
            .buttonStyle(.plain)

            if showLog {
                Divider()
                logList
                    .frame(height: 160)
            }
        }
        .background(Color(nsColor: .windowBackgroundColor))
    }

    private var logList: some View {
        VStack(spacing: 0) {
            HStack {
                Spacer()
                Button("Clear") { queryLog.clear() }
                    .buttonStyle(.borderless)
                    .font(.caption)
                    .disabled(queryLog.entries.isEmpty)
            }
            .padding(.horizontal, 10)
            .padding(.top, 4)

            if queryLog.entries.isEmpty {
                Spacer()
                Text("No queries run yet this session.")
                    .font(.caption).foregroundStyle(.secondary)
                Spacer()
            } else {
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 0) {
                        ForEach(queryLog.entries) { entry in
                            logRow(entry)
                            Divider()
                        }
                    }
                }
            }
        }
    }

    private func logRow(_ entry: QueryLogEntry) -> some View {
        HStack(spacing: 10) {
            Image(systemName: entry.succeeded ? "checkmark.circle.fill" : "xmark.circle.fill")
                .font(.caption2)
                .foregroundStyle(entry.succeeded ? .green : .red)
            Text(Self.timeFormatter.string(from: entry.timestamp))
                .font(.caption2).foregroundStyle(.secondary)
                .frame(width: 56, alignment: .leading)
            Text(Self.formatMs(entry.durationMs))
                .font(.caption2.bold().monospacedDigit())
                .frame(width: 60, alignment: .trailing)
            Text(entry.status)
                .font(.caption2).foregroundStyle(.secondary)
                .frame(width: 90, alignment: .leading)
                .lineLimit(1)
            // SQL on a single line, truncated, monospaced.
            Text(entry.sql.replacingOccurrences(of: "\n", with: " "))
                .font(.system(size: 11, design: .monospaced))
                .lineLimit(1)
                .truncationMode(.tail)
                .textSelection(.enabled)
            Spacer(minLength: 4)
            Button {
                NSPasteboard.general.clearContents()
                NSPasteboard.general.setString(entry.sql, forType: .string)
            } label: {
                Image(systemName: "doc.on.doc").font(.caption2)
            }
            .buttonStyle(.borderless)
            .help("Copy full SQL")
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 4)
        .help(entry.sql)   // full SQL on hover
    }

    private static func formatMs(_ ms: Double) -> String {
        ms >= 1000 ? String(format: "%.2f s", ms / 1000) : String(format: "%.0f ms", ms)
    }

    private static let timeFormatter: DateFormatter = {
        let f = DateFormatter(); f.dateFormat = "HH:mm:ss"; return f
    }()

    // MARK: Query log end

    // MARK: Execution

    private func run() async {
        guard let connection = appState.activeConnection else { return }
        let tabID = tabsModel.activeTabID
        // Run the selected text if the user has a selection, else the whole tab.
        let source = SelectionReader.selectedText() ?? activeSQL
        // Substitute named parameters (:param) with the panel's values (safely
        // escaped) before executing.
        let substituted = QueryParams.substitute(source, values: tabsModel.activeTab.paramValues)
        let trimmed = substituted.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }

        var state = TabResults()
        state.isRunning = true
        results[tabID] = state
        defer { results[tabID]?.isRunning = false }

        let engine = appState.activeConfig?.kind.rawValue ?? ""
        let start = ContinuousClock.now
        var loggedRows: Int?
        var loggedAffected: Int?
        var loggedError: String?

        if isSelectLike(trimmed) {
            let batch = appState.settings.limitResults
            if QueryLimiter.isPaginable(trimmed) {
                let sql = QueryLimiter.pagedSQL(trimmed, page: 1, limit: batch)
                do {
                    let r = try await connection.fetchRows(query: sql)
                    results[tabID]?.result = r
                    results[tabID]?.paginable = true
                    results[tabID]?.baseSQL = trimmed
                    results[tabID]?.loadedPages = 1
                    results[tabID]?.reachedEnd = r.rowCount < batch
                    loggedRows = r.rowCount
                    // If the page filled the batch, there may be more → count the
                    // real total in parallel, without blocking the results.
                    if r.rowCount >= batch {
                        countTotalInParallel(tabID: tabID, baseSQL: trimmed, connection: connection)
                    } else {
                        results[tabID]?.totalCount = r.rowCount
                    }
                } catch {
                    loggedError = error.localizedDescription
                    results[tabID]?.error = loggedError
                }
            } else {
                do {
                    let r = try await connection.fetchRows(query: trimmed)
                    results[tabID]?.result = r
                    results[tabID]?.totalCount = r.rowCount
                    loggedRows = r.rowCount
                } catch {
                    loggedError = error.localizedDescription
                    results[tabID]?.error = loggedError
                }
            }
        } else {
            do {
                let affected = try await connection.execute(statement: trimmed)
                results[tabID]?.affectedRows = affected
                loggedAffected = affected
            } catch {
                loggedError = error.localizedDescription
                results[tabID]?.error = loggedError
            }
        }

        let elapsed = start.duration(to: ContinuousClock.now)
        let ms = Double(elapsed.components.seconds) * 1000
            + Double(elapsed.components.attoseconds) / 1e15
        queryLog.append(QueryLogEntry(
            sql: trimmed, durationMs: ms,
            rowCount: loggedRows, affectedRows: loggedAffected,
            error: loggedError, engine: engine
        ))
    }

    /// Compute the real total via COUNT(*) wrapping the base query, in parallel,
    /// updating the tab's totalCount when done. Never blocks the shown results.
    private func countTotalInParallel(tabID: UUID, baseSQL: String, connection: any DatabaseConnection) {
        results[tabID]?.countingTotal = true
        Task {
            // Strip a trailing semicolon before wrapping.
            var core = baseSQL.trimmingCharacters(in: .whitespacesAndNewlines)
            if core.hasSuffix(";") { core = String(core.dropLast()) }
            let countSQL = "SELECT COUNT(*) FROM (\(core)) AS _cognidb_count"
            if let r = try? await connection.fetchRows(query: countSQL),
               let first = r.rows.first?.first,
               case let .integer(n) = first {
                results[tabID]?.totalCount = Int(n)
            } else if let r = try? await connection.fetchRows(query: countSQL),
                      let text = r.rows.first?.first?.displayString, let n = Int(text) {
                results[tabID]?.totalCount = n
            }
            results[tabID]?.countingTotal = false
        }
    }

    /// Fetch and append the next page of a paginable query (infinite scroll).
    private func loadMore(tabID: UUID) async {
        guard let connection = appState.activeConnection,
              var state = results[tabID],
              state.paginable, !state.reachedEnd, !state.isLoadingMore, !state.isRunning,
              let existing = state.result
        else { return }

        state.isLoadingMore = true
        results[tabID] = state
        defer { results[tabID]?.isLoadingMore = false }

        let batch = appState.settings.limitResults
        let nextPage = state.loadedPages + 1
        let sql = QueryLimiter.pagedSQL(state.baseSQL, page: nextPage, limit: batch)
        do {
            let more = try await connection.fetchRows(query: sql)
            guard !more.rows.isEmpty else {
                results[tabID]?.reachedEnd = true
                return
            }
            let merged = QueryResult(
                columns: existing.columns,
                rows: existing.rows + more.rows,
                totalCount: existing.rows.count + more.rows.count
            )
            results[tabID]?.result = merged
            results[tabID]?.loadedPages = nextPage
            results[tabID]?.reachedEnd = more.rowCount < batch
        } catch {
            results[tabID]?.error = error.localizedDescription
        }
    }

    private func isSelectLike(_ sql: String) -> Bool {
        let upper = sql.uppercased()
        return ["SELECT", "SHOW", "PRAGMA", "EXPLAIN", "DESCRIBE", "WITH"].contains { upper.hasPrefix($0) }
    }
}
