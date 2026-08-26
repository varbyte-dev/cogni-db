import SwiftUI
import SequelerCore

/// The welcome screen shown when no connection is active.
///
/// Ports Sequeler's `Granite.Widgets.Welcome`: a large title, subtitle, and a
/// list of large icon+title+description options.
public struct WelcomeView: View {
    /// Called when the user chooses "Add a New Database".
    public var onAddConnection: () -> Void
    /// Called when the user chooses "New Window".
    public var onNewWindow: () -> Void
    /// Called when the user chooses "Import Connections".
    public var onImport: () -> Void

    public init(
        onAddConnection: @escaping () -> Void,
        onNewWindow: @escaping () -> Void,
        onImport: @escaping () -> Void
    ) {
        self.onAddConnection = onAddConnection
        self.onNewWindow = onNewWindow
        self.onImport = onImport
    }

    public var body: some View {
        VStack(spacing: 24) {
            Spacer()

            VStack(spacing: 8) {
                Image(systemName: "cylinder.split.1x2")
                    .font(.system(size: 64))
                    .foregroundStyle(.tint)
                Text("Welcome to CogniDB")
                    .font(.largeTitle.bold())
                Text("Connect to Any Local or Remote Database.")
                    .font(.title3)
                    .foregroundStyle(.secondary)
            }

            VStack(spacing: 12) {
                WelcomeOption(
                    icon: "plus.rectangle.on.folder",
                    title: "Add a New Database",
                    description: "Connect to a Database and Save It in Your Library",
                    action: onAddConnection
                )
                WelcomeOption(
                    icon: "macwindow.badge.plus",
                    title: "New Window",
                    description: "Open a New CogniDB Window",
                    action: onNewWindow
                )
                WelcomeOption(
                    icon: "square.and.arrow.down",
                    title: "Import Connections",
                    description: "Import Previously Exported CogniDB Connections",
                    action: onImport
                )
            }
            .frame(maxWidth: 460)

            Spacer()
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .padding()
    }
}

/// A single large option row on the welcome screen.
private struct WelcomeOption: View {
    let icon: String
    let title: String
    let description: String
    let action: () -> Void

    @State private var isHovering = false

    var body: some View {
        Button(action: action) {
            HStack(spacing: 16) {
                Image(systemName: icon)
                    .font(.system(size: 28))
                    .foregroundStyle(.tint)
                    .frame(width: 40)
                VStack(alignment: .leading, spacing: 2) {
                    Text(title)
                        .font(.headline)
                        .foregroundStyle(.primary)
                    Text(description)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
                Spacer()
            }
            .padding(12)
            .background(
                RoundedRectangle(cornerRadius: 8)
                    .fill(isHovering ? Color.secondary.opacity(0.12) : Color.secondary.opacity(0.05))
            )
        }
        .buttonStyle(.plain)
        .onHover { isHovering = $0 }
    }
}
