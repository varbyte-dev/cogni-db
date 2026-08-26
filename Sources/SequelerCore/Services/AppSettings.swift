import Foundation
import Observation

/// Application preferences, backed by UserDefaults.
///
/// Mirrors the tunable keys from Sequeler's GSettings schema that are still
/// relevant on macOS. Window geometry is handled by SwiftUI's scene restoration,
/// so only behavioural preferences live here.
@Observable
public final class AppSettings: @unchecked Sendable {
    private let defaults: UserDefaults

    public init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        self.limitResults = defaults.object(forKey: Keys.limitResults) as? Int ?? 25
        self.editorFontSize = defaults.object(forKey: Keys.editorFontSize) as? Double ?? 13
        self.editorTheme = defaults.string(forKey: Keys.editorTheme) ?? EditorTheme.solarizedLight.rawValue
        self.aiBaseURL = defaults.string(forKey: Keys.aiBaseURL) ?? "https://api.groq.com/openai/v1"
        self.aiModel = defaults.string(forKey: Keys.aiModel) ?? "groq/compound"
    }

    /// Max rows fetched per page (LIMIT/OFFSET). Default 25.
    public var limitResults: Int {
        didSet { defaults.set(limitResults, forKey: Keys.limitResults) }
    }

    /// SQL editor font size. Zoom in/out adjust this (min 7, max 72).
    public var editorFontSize: Double {
        didSet {
            editorFontSize = min(max(editorFontSize, 7), 72)
            defaults.set(editorFontSize, forKey: Keys.editorFontSize)
        }
    }

    /// Editor color theme identifier.
    public var editorTheme: String {
        didSet { defaults.set(editorTheme, forKey: Keys.editorTheme) }
    }

    // MARK: AI query generation (OpenAI-compatible endpoint)

    /// Base URL of the OpenAI-compatible endpoint (default: Groq).
    public var aiBaseURL: String {
        didSet { defaults.set(aiBaseURL, forKey: Keys.aiBaseURL) }
    }

    /// Model identifier to use for generation (default: groq/compound).
    public var aiModel: String {
        didSet { defaults.set(aiModel, forKey: Keys.aiModel) }
    }

    public enum EditorTheme: String, CaseIterable, Sendable {
        case highContrast = "classic"
        case solarizedLight = "solarized-light"
        case solarizedDark = "solarized-dark"
    }

    private enum Keys {
        static let limitResults = "limit-results"
        static let editorFontSize = "editor-font-size"
        static let editorTheme = "editor-theme"
        static let aiBaseURL = "ai-base-url"
        static let aiModel = "ai-model"
    }
}
