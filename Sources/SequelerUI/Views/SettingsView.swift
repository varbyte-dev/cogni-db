import SwiftUI
import SequelerCore

/// App settings — currently the AI query-generation configuration.
/// The API key is stored in the macOS Keychain (never in plain preferences).
public struct SettingsView: View {
    @Environment(AppState.self) private var appState

    @State private var apiKey = ""
    @State private var baseURL = ""
    @State private var model = ""
    @State private var saved = false

    public init() {}

    public var body: some View {
        Form {
            Section("AI Query Generation") {
                SecureField("API Key", text: $apiKey)
                    .help("Stored securely in your macOS Keychain.")
                TextField("Base URL", text: $baseURL)
                    .help("OpenAI-compatible endpoint. Default: Groq.")
                TextField("Model", text: $model)
                    .help("Model identifier, e.g. groq/compound.")

                Text("Get a free Groq API key at console.groq.com. The database schema is sent to this endpoint as context — use a local endpoint if that's a concern.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Section {
                HStack {
                    Button("Restore Groq Defaults") {
                        baseURL = "https://api.groq.com/openai/v1"
                        model = "groq/compound"
                    }
                    Spacer()
                    if saved {
                        Label("Saved", systemImage: "checkmark.circle.fill")
                            .foregroundStyle(.green)
                            .font(.caption)
                    }
                    Button("Save") { save() }
                        .keyboardShortcut(.defaultAction)
                }
            }
        }
        .formStyle(.grouped)
        .frame(width: 460, height: 320)
        .onAppear {
            apiKey = appState.aiKey
            baseURL = appState.settings.aiBaseURL
            model = appState.settings.aiModel
        }
    }

    private func save() {
        appState.aiKey = apiKey
        appState.settings.aiBaseURL = baseURL.trimmingCharacters(in: .whitespacesAndNewlines)
        appState.settings.aiModel = model.trimmingCharacters(in: .whitespacesAndNewlines)
        saved = true
        DispatchQueue.main.asyncAfter(deadline: .now() + 2) { saved = false }
    }
}
