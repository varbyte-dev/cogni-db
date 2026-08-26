import Foundation
import Observation

/// A single query tab's persistable content. Results are NOT persisted — they
/// are re-run on demand — so this only carries what should survive a relaunch.
public struct QueryTabState: Identifiable, Codable, Equatable, Sendable {
    public var id: UUID
    public var title: String
    public var sql: String
    /// Values for named parameters (:param), keyed by param name. Each parameter
    /// holds a LIST of values (tags): one value → single value, many → a list
    /// suitable for `IN (...)`.
    public var paramValues: [String: [String]]

    public init(id: UUID = UUID(), title: String, sql: String = "", paramValues: [String: [String]] = [:]) {
        self.id = id
        self.title = title
        self.sql = sql
        self.paramValues = paramValues
    }

    // Custom Codable to stay backward-compatible with the old persisted format
    // where paramValues was [String: String] (a single value per parameter).
    private enum CodingKeys: String, CodingKey { case id, title, sql, paramValues }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(UUID.self, forKey: .id)
        title = try c.decode(String.self, forKey: .title)
        sql = try c.decode(String.self, forKey: .sql)
        // Try the new [String:[String]] shape first; fall back to the old
        // [String:String] and wrap each value in a single-element array.
        if let lists = try? c.decode([String: [String]].self, forKey: .paramValues) {
            paramValues = lists
        } else if let singles = try? c.decode([String: String].self, forKey: .paramValues) {
            paramValues = singles.mapValues { $0.isEmpty ? [] : [$0] }
        } else {
            paramValues = [:]
        }
    }

    public func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(id, forKey: .id)
        try c.encode(title, forKey: .title)
        try c.encode(sql, forKey: .sql)
        try c.encode(paramValues, forKey: .paramValues)
    }
}

/// Manages the set of open query tabs, the active tab, and persistence.
///
/// Ports Sequeler's `DynamicNotebook` behaviour: always at least one tab, a "+"
/// creates "Query N", closing a tab activates a neighbour. Tab contents (title +
/// sql) persist across launches; results do not.
@MainActor
@Observable
public final class QueryTabsModel {
    public private(set) var tabs: [QueryTabState]
    public var activeTabID: UUID

    private let defaults: UserDefaults
    private let storageKey = "query-tabs-v1"
    private let activeKey = "query-tabs-active-v1"

    public init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        // Restore persisted tabs, or start with a single empty one.
        let restored = Self.loadTabs(from: defaults, key: storageKey)
        if restored.isEmpty {
            let first = QueryTabState(title: "Query 1")
            self.tabs = [first]
            self.activeTabID = first.id
        } else {
            self.tabs = restored
            if let savedActive = defaults.string(forKey: activeKey),
               let uuid = UUID(uuidString: savedActive),
               restored.contains(where: { $0.id == uuid }) {
                self.activeTabID = uuid
            } else {
                self.activeTabID = restored[0].id
            }
        }
    }

    // MARK: Active tab access

    public var activeTab: QueryTabState {
        tabs.first(where: { $0.id == activeTabID }) ?? tabs[0]
    }

    /// Index of the active tab (safe — always in range).
    private var activeIndex: Int {
        tabs.firstIndex(where: { $0.id == activeTabID }) ?? 0
    }

    // MARK: Mutations

    /// Update the SQL of the active tab (called as the editor changes).
    public func updateActiveSQL(_ sql: String) {
        guard let index = tabs.firstIndex(where: { $0.id == activeTabID }) else { return }
        guard tabs[index].sql != sql else { return }
        tabs[index].sql = sql
        persist()
    }

    /// Set the list of values (tags) for a named parameter on the active tab.
    public func setParamValues(_ values: [String], for name: String) {
        guard let index = tabs.firstIndex(where: { $0.id == activeTabID }) else { return }
        guard tabs[index].paramValues[name] != values else { return }
        tabs[index].paramValues[name] = values
        persist()
    }

    /// Rename the active tab (e.g. after saving with a name).
    public func renameActive(to title: String) {
        guard let index = tabs.firstIndex(where: { $0.id == activeTabID }) else { return }
        tabs[index].title = title
        persist()
    }

    /// Create a new empty tab titled "Query N" and make it active.
    @discardableResult
    public func newTab() -> QueryTabState {
        let tab = QueryTabState(title: nextUntitledName())
        tabs.append(tab)
        activeTabID = tab.id
        persist()
        return tab
    }

    /// Open a tab pre-filled with a saved query, and make it active.
    @discardableResult
    public func openTab(title: String, sql: String, paramValues: [String: [String]] = [:]) -> QueryTabState {
        let tab = QueryTabState(title: title, sql: sql, paramValues: paramValues)
        tabs.append(tab)
        activeTabID = tab.id
        persist()
        return tab
    }

    /// Close a tab. Guarantees at least one tab remains; if the active tab is
    /// closed, a neighbour becomes active.
    public func closeTab(_ id: UUID) {
        guard tabs.count > 1 else {
            // Closing the last tab resets it to a fresh empty tab.
            let fresh = QueryTabState(title: "Query 1")
            tabs = [fresh]
            activeTabID = fresh.id
            persist()
            return
        }
        guard let index = tabs.firstIndex(where: { $0.id == id }) else { return }
        let wasActive = (id == activeTabID)
        tabs.remove(at: index)
        if wasActive {
            let neighbour = min(index, tabs.count - 1)
            activeTabID = tabs[neighbour].id
        }
        persist()
    }

    public func selectTab(_ id: UUID) {
        guard tabs.contains(where: { $0.id == id }) else { return }
        activeTabID = id
        defaults.set(id.uuidString, forKey: activeKey)
    }

    // MARK: Persistence

    private func persist() {
        if let data = try? JSONEncoder().encode(tabs) {
            defaults.set(data, forKey: storageKey)
        }
        defaults.set(activeTabID.uuidString, forKey: activeKey)
    }

    private static func loadTabs(from defaults: UserDefaults, key: String) -> [QueryTabState] {
        guard let data = defaults.data(forKey: key),
              let tabs = try? JSONDecoder().decode([QueryTabState].self, from: data)
        else { return [] }
        return tabs
    }

    /// Generates "Query N" using the smallest N not already used by an untitled tab.
    private func nextUntitledName() -> String {
        var n = tabs.count + 1
        let existing = Set(tabs.map(\.title))
        while existing.contains("Query \(n)") { n += 1 }
        return "Query \(n)"
    }
}
