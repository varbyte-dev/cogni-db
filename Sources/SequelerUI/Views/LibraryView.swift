import SwiftUI
import SwiftData
import SequelerCore

/// The "SAVED CONNECTIONS" sidebar shown when no connection is active.
/// Ports Sequeler's `Library` + `LibraryItem`.
public struct LibraryView: View {
    @Environment(AppState.self) private var appState
    @Environment(\.modelContext) private var modelContext
    @Query(sort: [SortDescriptor(\ConnectionConfig.sortOrder), SortDescriptor(\ConnectionConfig.createdAt)])
    private var connections: [ConnectionConfig]

    /// Called when the user wants to add a new connection.
    public var onAddConnection: () -> Void
    /// Called when the user wants to edit an existing connection.
    public var onEditConnection: (ConnectionConfig) -> Void

    public init(
        onAddConnection: @escaping () -> Void,
        onEditConnection: @escaping (ConnectionConfig) -> Void
    ) {
        self.onAddConnection = onAddConnection
        self.onEditConnection = onEditConnection
    }

    public var body: some View {
        VStack(spacing: 0) {
            header
            Divider()
            if connections.isEmpty {
                emptyState
            } else {
                connectionList
            }
            Divider()
            toolbar
        }
    }

    // MARK: Header

    private var header: some View {
        Text("SAVED CONNECTIONS")
            .font(.caption.bold())
            .foregroundStyle(.secondary)
            .frame(maxWidth: .infinity, alignment: .center)
            .padding(.vertical, 8)
    }

    // MARK: List

    private var connectionList: some View {
        List {
            ForEach(connections) { config in
                LibraryItemRow(
                    config: config,
                    isConnecting: appState.connectingConfigID == config.id,
                    onConnect: { connect(config) },
                    onEdit: { onEditConnection(config) },
                    onDuplicate: { duplicate(config) },
                    onDelete: { delete(config) }
                )
                .contentShape(Rectangle())
                .onTapGesture(count: 2) { connect(config) }
            }
            .onMove(perform: reorder)
        }
        .listStyle(.sidebar)
    }

    private var emptyState: some View {
        VStack {
            Spacer()
            ContentUnavailableView {
                Label("No Connections", systemImage: "bookmark.slash")
            } description: {
                Text("Add a database connection to get started.")
            } actions: {
                Button("Add Connection", action: onAddConnection)
            }
            Spacer()
        }
    }

    // MARK: Toolbar

    private var toolbar: some View {
        HStack(spacing: 4) {
            Button(action: onAddConnection) {
                Image(systemName: "plus")
            }
            .help("Add Connection")

            Spacer()

            Button(role: .destructive, action: deleteAll) {
                Image(systemName: "trash")
            }
            .help("Delete All")
            .disabled(connections.isEmpty)
        }
        .buttonStyle(.borderless)
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
    }

    // MARK: Actions

    private var store: ConnectionStore { ConnectionStore(context: modelContext) }

    private func connect(_ config: ConnectionConfig) {
        Task { await appState.connect(using: config) }
    }

    private func duplicate(_ config: ConnectionConfig) {
        try? store.duplicate(config)
    }

    private func delete(_ config: ConnectionConfig) {
        try? store.delete(config)
    }

    private func deleteAll() {
        try? store.deleteAll()
    }

    private func reorder(from source: IndexSet, to destination: Int) {
        var reordered = connections
        reordered.move(fromOffsets: source, toOffset: destination)
        try? store.reorder(reordered)
    }
}

/// A single connection row: color indicator, title, engine, spinner, and a menu.
struct LibraryItemRow: View {
    let config: ConnectionConfig
    let isConnecting: Bool
    let onConnect: () -> Void
    let onEdit: () -> Void
    let onDuplicate: () -> Void
    let onDelete: () -> Void

    var body: some View {
        HStack(spacing: 10) {
            RoundedRectangle(cornerRadius: 3)
                .fill(Color(hex: config.color))
                .frame(width: 12, height: 12)

            VStack(alignment: .leading, spacing: 1) {
                Text(config.title)
                    .fontWeight(.medium)
                    .lineLimit(1)
                Text(config.kind.rawValue)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Spacer()

            if isConnecting {
                ProgressView()
                    .controlSize(.small)
            } else {
                Menu {
                    Button("Connect", action: onConnect)
                    Button("Edit Connection", action: onEdit)
                    Button("Duplicate Connection", action: onDuplicate)
                    Divider()
                    Button("Delete Connection", role: .destructive, action: onDelete)
                } label: {
                    Image(systemName: "ellipsis.circle")
                }
                .menuStyle(.borderlessButton)
                .fixedSize()
            }
        }
        .padding(.vertical, 2)
    }
}
