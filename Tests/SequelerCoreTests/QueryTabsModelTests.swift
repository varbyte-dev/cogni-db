import Testing
import Foundation
@testable import SequelerCore

@MainActor
@Suite("QueryTabsModel")
struct QueryTabsModelTests {
    /// Fresh in-memory UserDefaults so tests don't touch real prefs.
    private func makeDefaults() -> UserDefaults {
        let d = UserDefaults(suiteName: "test-\(UUID().uuidString)")!
        return d
    }

    @Test("Starts with one empty tab")
    func startsWithOneTab() {
        let model = QueryTabsModel(defaults: makeDefaults())
        #expect(model.tabs.count == 1)
        #expect(model.activeTab.title == "Query 1")
        #expect(model.activeTab.sql.isEmpty)
    }

    @Test("New tab is added and becomes active with a unique name")
    func newTab() {
        let model = QueryTabsModel(defaults: makeDefaults())
        let created = model.newTab()
        #expect(model.tabs.count == 2)
        #expect(model.activeTabID == created.id)
        #expect(created.title == "Query 2")
    }

    @Test("Open tab pre-fills sql and title")
    func openTab() {
        let model = QueryTabsModel(defaults: makeDefaults())
        let tab = model.openTab(title: "My Report", sql: "SELECT 1")
        #expect(model.activeTabID == tab.id)
        #expect(model.activeTab.sql == "SELECT 1")
        #expect(model.activeTab.title == "My Report")
    }

    @Test("Closing the active tab activates a neighbour")
    func closeActivatesNeighbour() {
        let model = QueryTabsModel(defaults: makeDefaults())
        let t2 = model.newTab()   // active = t2
        _ = model.newTab()        // active = t3
        model.selectTab(t2.id)    // active = t2 (middle)
        model.closeTab(t2.id)
        #expect(model.tabs.count == 2)
        #expect(model.activeTabID != t2.id)
    }

    @Test("Closing the last remaining tab resets to a fresh empty tab")
    func closeLastResets() {
        let model = QueryTabsModel(defaults: makeDefaults())
        let onlyID = model.activeTabID
        model.updateActiveSQL("SELECT 42")
        model.closeTab(onlyID)
        #expect(model.tabs.count == 1)
        #expect(model.activeTab.sql.isEmpty)  // fresh, cleared
    }

    @Test("Renaming the active tab updates its title")
    func rename() {
        let model = QueryTabsModel(defaults: makeDefaults())
        model.renameActive(to: "Saved Report")
        #expect(model.activeTab.title == "Saved Report")
    }

    @Test("Tabs persist across model re-initialization")
    func persistence() {
        let defaults = makeDefaults()
        let model = QueryTabsModel(defaults: defaults)
        model.updateActiveSQL("SELECT * FROM users")
        model.renameActive(to: "Users Query")
        _ = model.openTab(title: "Orders", sql: "SELECT * FROM orders")

        // A new model reading the same defaults should restore both tabs.
        let restored = QueryTabsModel(defaults: defaults)
        #expect(restored.tabs.count == 2)
        #expect(restored.tabs.contains(where: { $0.title == "Users Query" && $0.sql == "SELECT * FROM users" }))
        #expect(restored.tabs.contains(where: { $0.title == "Orders" }))
    }

    @Test("Active tab is restored on reload")
    func activeRestored() {
        let defaults = makeDefaults()
        let model = QueryTabsModel(defaults: defaults)
        let second = model.openTab(title: "Second", sql: "SELECT 2")
        model.selectTab(second.id)

        let restored = QueryTabsModel(defaults: defaults)
        #expect(restored.activeTabID == second.id)
    }
}
