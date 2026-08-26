import SwiftUI
import SwiftUI
import SequelerCore

/// Identifies what the connection sheet is presenting, so `.sheet(item:)` gives
/// us a fresh view (and fresh @State) on each presentation. Using
/// `.sheet(isPresented:)` reused stale @State — editing a Postgres connection
/// showed the previous connection's data until another sheet was opened first.
private enum ConnectionSheetMode: Identifiable {
    case new
    case edit(ConnectionConfig)

    var id: String {
        switch self {
        case .new: return "new"
        case .edit(let config): return config.id.uuidString
        }
    }

    var config: ConnectionConfig? {
        switch self {
        case .new: return nil
        case .edit(let config): return config
        }
    }
}

/// The top-level view. Mirrors Sequeler's dual `Gtk.Stack` inside a `Gtk.Paned`:
/// a sidebar (Library ↔ Schema) and a detail area (Welcome ↔ DatabaseView),
/// switched by `appState.isConnected`.
public struct RootView: View {
    @Environment(AppState.self) private var appState
    @State private var connectionSheet: ConnectionSheetMode?
    @State private var selectedTable: TableInfo?

    public init() {}

    public var body: some View {
        NavigationSplitView {
            sidebar
                .navigationSplitViewColumnWidth(min: 240, ideal: 260, max: 360)
        } detail: {
            detail
        }
        .navigationTitle(appState.headerTitle)
        .navigationSubtitle(appState.headerSubtitle ?? "")
        .toolbar { toolbarContent }
        .sheet(item: $connectionSheet) { mode in
            ConnectionSheet(editing: mode.config)
        }
    }

    // MARK: Sidebar

    @ViewBuilder
    private var sidebar: some View {
        if appState.isConnected {
            SchemaView(selection: $selectedTable)
        } else {
            LibraryView(
                onAddConnection: { connectionSheet = .new },
                onEditConnection: { config in connectionSheet = .edit(config) }
            )
        }
    }

    // MARK: Detail

    @ViewBuilder
    private var detail: some View {
        if appState.isConnected {
            DatabaseView(selectedTable: selectedTable)
        } else {
            WelcomeView(
                onAddConnection: { connectionSheet = .new },
                onNewWindow: {},
                onImport: {}
            )
        }
    }

    // MARK: Toolbar

    @ToolbarContentBuilder
    private var toolbarContent: some ToolbarContent {
        if appState.isConnected {
            ToolbarItem(placement: .navigation) {
                Button {
                    selectedTable = nil
                    Task { await appState.logout() }
                } label: {
                    Label("Logout", systemImage: "rectangle.portrait.and.arrow.right")
                }
                .help("Logout (⌃⎋)")
            }
        }
    }
}
