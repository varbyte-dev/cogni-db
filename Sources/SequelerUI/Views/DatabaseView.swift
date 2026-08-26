import SwiftUI
import SequelerCore

/// The main area shown when connected. Ports Sequeler's `DataBaseView`: a
/// 4-tab selector (Structure / Content / Relations / Query) over a content area.
public struct DatabaseView: View {
    let selectedTable: TableInfo?

    @State private var tab: Tab = .content

    enum Tab: String, CaseIterable, Identifiable {
        case structure = "Structure"
        case content = "Content"
        case relations = "Relations"
        case query = "Query"
        var id: String { rawValue }
        var icon: String {
            switch self {
            case .structure: return "list.bullet.rectangle"
            case .content: return "tablecells"
            case .relations: return "arrow.triangle.branch"
            case .query: return "terminal"
            }
        }
    }

    public init(selectedTable: TableInfo?) {
        self.selectedTable = selectedTable
    }

    public var body: some View {
        VStack(spacing: 0) {
            Picker("View", selection: $tab) {
                ForEach(Tab.allCases) { tab in
                    Label(tab.rawValue, systemImage: tab.icon).tag(tab)
                }
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            .fixedSize()
            .padding(8)

            Divider()

            switch tab {
            case .structure:
                TableDataView(mode: .structure, table: selectedTable?.name, tableRowCount: selectedTable?.rowCount)
            case .content:
                TableDataView(mode: .content, table: selectedTable?.name, tableRowCount: selectedTable?.rowCount)
            case .relations:
                TableDataView(mode: .relations, table: selectedTable?.name, tableRowCount: selectedTable?.rowCount)
            case .query:
                QueryView()
            }
        }
    }
}
