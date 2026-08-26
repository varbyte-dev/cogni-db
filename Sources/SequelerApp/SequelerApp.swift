import SwiftUI
import SwiftData
import SequelerCore
import SequelerDrivers
import SequelerUI

/// Application entry point. Wires up SwiftData persistence, the shared
/// `AppState`, and the root scene with keyboard command definitions.
@main
struct SequelerApp: App {
    @State private var appState = AppState(
        connectionFactory: { config, password in
            try DriverFactory.makeConnection(for: config, password: password)
        }
    )
    @State private var queryLog = QueryLog()

    /// SwiftData container backing saved connections and saved queries.
    /// SwiftData container backing saved connections and saved queries.
    ///
    /// SwiftData performs lightweight migration automatically when new fields are
    /// optional (see `SavedQuery.paramValuesJSON`). If a store still can't be
    /// opened, we BACK IT UP (never delete) before starting fresh, so data is
    /// always recoverable — the earlier destructive wipe lost user connections.
    private let modelContainer: ModelContainer = {
        let schema = Schema([ConnectionConfig.self, SavedQuery.self])
        do {
            return try ModelContainer(for: schema)
        } catch {
            let base = URL.applicationSupportDirectory.appending(path: "default.store")
            let stamp = ISO8601DateFormatter().string(from: Date())
                .replacingOccurrences(of: ":", with: "-")
            // Move (not delete) the incompatible store + sidecars to a backup.
            for ext in ["", "-shm", "-wal"] {
                let src = URL(fileURLWithPath: base.path + ext)
                let dst = URL(fileURLWithPath: base.path + ".backup-\(stamp)" + ext)
                try? FileManager.default.moveItem(at: src, to: dst)
            }
            do {
                return try ModelContainer(for: schema)
            } catch {
                let config = ModelConfiguration(isStoredInMemoryOnly: true)
                return try! ModelContainer(for: schema, configurations: config)
            }
        }
    }()

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(appState)
                .environment(queryLog)
                .frame(minWidth: 900, minHeight: 600)
        }
        .modelContainer(modelContainer)
        .commands { commands }

        // Settings scene — opened with ⌘, — holds the AI configuration.
        Settings {
            SettingsView()
                .environment(appState)
        }
    }

    @CommandsBuilder
    private var commands: some Commands {
        // Replace the default New Item command with our connection commands.
        CommandGroup(replacing: .newItem) {
            Button("New Connection") {}
                .keyboardShortcut("n", modifiers: [.command, .shift])
            Button("New Window") {}
                .keyboardShortcut("n", modifiers: [.command])
        }
        CommandMenu("Query") {
            Button("Run Query") {}
                .keyboardShortcut(.return, modifiers: [.command])
                .disabled(!appState.isConnected)
            Divider()
            Button("Zoom In") { appState.settings.editorFontSize += 1 }
                .keyboardShortcut("+", modifiers: [.command])
            Button("Zoom Out") { appState.settings.editorFontSize -= 1 }
                .keyboardShortcut("-", modifiers: [.command])
            Button("Actual Size") { appState.settings.editorFontSize = 13 }
                .keyboardShortcut("0", modifiers: [.command])
        }
    }
}
