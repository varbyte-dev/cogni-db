import SwiftUI
import SequelerCore

/// A reusable table that renders a `QueryResult` with dynamic columns.
///
/// - Fills the full available width: columns stretch to fill when there's spare
///   room, and fall back to a minimum width (with horizontal scroll) when there
///   are too many columns.
/// - Header and rows share the exact same per-column width, so they stay aligned.
/// - Rows render lazily; an optional `onLoadMore` enables infinite scroll.
/// - An optional built-in search field filters the loaded rows.
public struct ResultTableView: View {
    let result: QueryResult
    var onSort: ((String, Bool) -> Void)?
    var onLoadMore: (() -> Void)?
    var isLoadingMore: Bool
    var hasMore: Bool
    /// Show the built-in row filter field.
    var showsSearch: Bool

    @State private var sortColumn: String?
    @State private var sortAscending = true
    @State private var searchText = ""

    private let minColumnWidth: CGFloat = 120

    public init(
        result: QueryResult,
        isLoadingMore: Bool = false,
        hasMore: Bool = false,
        showsSearch: Bool = true,
        onSort: ((String, Bool) -> Void)? = nil,
        onLoadMore: (() -> Void)? = nil
    ) {
        self.result = result
        self.isLoadingMore = isLoadingMore
        self.hasMore = hasMore
        self.showsSearch = showsSearch
        self.onSort = onSort
        self.onLoadMore = onLoadMore
    }

    public var body: some View {
        if result.columns.isEmpty {
            ContentUnavailableView("No Columns", systemImage: "tablecells")
        } else {
            VStack(spacing: 0) {
                if showsSearch { searchBar }
                table
            }
        }
    }

    // MARK: Search

    private var searchBar: some View {
        VStack(spacing: 0) {
            HStack(spacing: 6) {
                Image(systemName: "magnifyingglass").foregroundStyle(.secondary).font(.caption)
                TextField("Filter results…", text: $searchText)
                    .textFieldStyle(.plain)
                    .font(.caption)
                if !searchText.isEmpty {
                    Text("\(filteredRows.count) match\(filteredRows.count == 1 ? "" : "es")")
                        .font(.caption2).foregroundStyle(.secondary)
                    Button { searchText = "" } label: { Image(systemName: "xmark.circle.fill") }
                        .buttonStyle(.plain).foregroundStyle(.secondary)
                }
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 5)
            .background(Color.secondary.opacity(0.06))
            Divider()
        }
    }

    /// Rows after applying the client-side text filter (matches any column).
    private var filteredRows: [(offset: Int, row: [SQLValue])] {
        let all = Array(result.rows.enumerated()).map { (offset: $0.offset, row: $0.element) }
        guard !searchText.isEmpty else { return all }
        let needle = searchText.lowercased()
        return all.filter { item in
            item.row.contains { $0.displayString.lowercased().contains(needle) }
        }
    }

    // MARK: Table

    private var table: some View {
        GeometryReader { geo in
            let colWidth = columnWidth(for: geo.size.width)
            let totalWidth = colWidth * CGFloat(result.columns.count)
            ScrollView([.horizontal, .vertical]) {
                LazyVStack(alignment: .leading, spacing: 0, pinnedViews: [.sectionHeaders]) {
                    Section {
                        ForEach(filteredRows, id: \.offset) { item in
                            row(item.row, index: item.offset, colWidth: colWidth)
                                .onAppear { maybeLoadMore(at: item.offset) }
                            Divider()
                        }
                        footer
                    } header: {
                        headerRow(colWidth: colWidth)
                    }
                }
                .frame(width: totalWidth, alignment: .leading)
            }
        }
    }

    /// Column width: stretch to fill the viewport when columns fit; otherwise use
    /// the minimum and let the view scroll horizontally.
    private func columnWidth(for available: CGFloat) -> CGFloat {
        let n = CGFloat(max(result.columns.count, 1))
        let evenly = available / n
        return max(minColumnWidth, evenly)
    }

    private func headerRow(colWidth: CGFloat) -> some View {
        HStack(spacing: 0) {
            ForEach(result.columns) { column in
                Button {
                    toggleSort(column.name)
                } label: {
                    cell(
                        text: column.name,
                        width: colWidth,
                        bold: true,
                        trailing: sortColumn == column.name
                            ? (sortAscending ? "chevron.up" : "chevron.down") : nil
                    )
                }
                .buttonStyle(.plain)
            }
        }
        .background(.bar)
        .overlay(alignment: .bottom) { Divider() }
    }

    private func row(_ row: [SQLValue], index: Int, colWidth: CGFloat) -> some View {
        HStack(spacing: 0) {
            ForEach(Array(row.enumerated()), id: \.offset) { colIndex, value in
                cell(text: value.displayString, width: colWidth, isNull: value == .null)
                    .textSelection(.enabled)
                    .contextMenu {
                        Button("Copy") { copyToPasteboard(value.displayString) }
                        if colIndex < result.columns.count {
                            Button("Copy \(result.columns[colIndex].name)") {
                                copyToPasteboard(value.displayString)
                            }
                        }
                    }
            }
        }
        .background(index.isMultiple(of: 2) ? Color.clear : Color.secondary.opacity(0.04))
    }

    /// A single cell — used identically by header and rows so widths align.
    private func cell(text: String, width: CGFloat, bold: Bool = false, isNull: Bool = false, trailing: String? = nil) -> some View {
        HStack(spacing: 4) {
            Text(text)
                .fontWeight(bold ? .semibold : .regular)
                .foregroundStyle(isNull ? Color.secondary : Color.primary)
                .italic(isNull)
                .lineLimit(1)
                .truncationMode(.tail)
            if let trailing {
                Image(systemName: trailing).font(.caption2)
            }
            Spacer(minLength: 0)
        }
        .frame(width: width, alignment: .leading)
        .padding(.horizontal, 8)
        .padding(.vertical, bold ? 6 : 4)
    }

    @ViewBuilder
    private var footer: some View {
        if isLoadingMore {
            HStack {
                Spacer()
                ProgressView().controlSize(.small)
                Text("Loading more…").font(.caption).foregroundStyle(.secondary)
                Spacer()
            }
            .padding(.vertical, 8)
        }
    }

    // MARK: Incremental loading

    private func maybeLoadMore(at index: Int) {
        guard hasMore, !isLoadingMore, onLoadMore != nil, searchText.isEmpty else { return }
        let threshold = max(result.rows.count - 5, 0)
        if index >= threshold { onLoadMore?() }
    }

    // MARK: Sorting

    private func toggleSort(_ column: String) {
        if sortColumn == column {
            sortAscending.toggle()
        } else {
            sortColumn = column
            sortAscending = true
        }
        onSort?(column, sortAscending)
    }

    private func copyToPasteboard(_ text: String) {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(text, forType: .string)
    }
}
