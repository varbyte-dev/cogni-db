import SwiftUI
import SequelerCore

/// An interactive ERD diagram embedded in the Relations tab. Renders every table
/// as a draggable box and every foreign key as a connector, with zoom/pan,
/// cardinality markers, relationship highlighting, auto-layout and PNG export.
struct ERDView: View {
    @Environment(AppState.self) private var appState

    @State private var graph: ERDGraph?
    @State private var isLoading = false
    @State private var error: String?

    // Canvas transform
    @State private var zoom: CGFloat = 1.0
    @State private var pan: CGSize = .zero
    @State private var panAccumulated: CGSize = .zero

    // Node dragging + highlight
    @State private var nodeOffsets: [String: CGSize] = [:]
    @GestureState private var dragTranslation: CGSize = .zero
    @State private var draggingNode: String?
    @State private var highlightedTable: String?

    var body: some View {
        ZStack {
            if isLoading {
                ProgressView("Building diagram…")
            } else if let error {
                ContentUnavailableView("Couldn't Build Diagram",
                    systemImage: "exclamationmark.triangle", description: Text(error))
            } else if let graph, !graph.nodes.isEmpty {
                diagram(graph)
            } else {
                ContentUnavailableView("No Tables",
                    systemImage: "circle.grid.cross",
                    description: Text("This schema has no tables to diagram."))
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color(nsColor: .textBackgroundColor))
        .overlay(alignment: .topTrailing) { toolbar }
        .task(id: appState.activeConfig?.id) { await load() }
    }

    // MARK: Diagram canvas

    @ViewBuilder
    private func diagram(_ graph: ERDGraph) -> some View {
        GeometryReader { _ in
            ZStack(alignment: .topLeading) {
                // Edges drawn with Canvas (fast, non-interactive layer).
                Canvas { ctx, _ in
                    for edge in graph.edges {
                        guard let from = nodeRect(edge.sourceTable, in: graph),
                              let to = nodeRect(edge.targetTable, in: graph) else { continue }
                        drawEdge(ctx: ctx, from: from, to: to, edge: edge)
                    }
                }

                // Table boxes (interactive layer).
                ForEach(graph.nodes) { node in
                    tableBox(node, in: graph)
                        .position(center(of: node))
                }
            }
            .scaleEffect(zoom, anchor: .topLeading)
            .offset(pan)
            .frame(width: 10_000, height: 10_000, alignment: .topLeading)
            .contentShape(Rectangle())
            .gesture(panGesture)
            .gesture(zoomGesture)
        }
        .clipped()
    }

    // MARK: Table box

    @ViewBuilder
    private func tableBox(_ node: ERDGraph.Node, in graph: ERDGraph) -> some View {
        let isHighlighted = highlightedTable == nil || isRelated(node.id, to: highlightedTable)
        VStack(spacing: 0) {
            Text(node.id)
                .font(.caption.bold())
                .frame(maxWidth: .infinity)
                .padding(.vertical, 6)
                .background(Color.accentColor.opacity(0.85))
                .foregroundStyle(.white)

            ForEach(node.columns) { col in
                HStack(spacing: 4) {
                    if col.isPrimaryKey {
                        Image(systemName: "key.fill").font(.system(size: 8)).foregroundStyle(.yellow)
                    } else if col.isForeignKey {
                        Image(systemName: "link").font(.system(size: 8)).foregroundStyle(.secondary)
                    } else {
                        Spacer().frame(width: 10)
                    }
                    Text(col.name).font(.system(size: 11))
                    Spacer(minLength: 4)
                    if let type = col.type {
                        Text(type).font(.system(size: 9)).foregroundStyle(.secondary).lineLimit(1)
                    }
                }
                .padding(.horizontal, 8)
                .frame(height: ERDGraph.rowHeight)
            }
        }
        .frame(width: ERDGraph.nodeWidth)
        .background(Color(nsColor: .windowBackgroundColor))
        .overlay(
            RoundedRectangle(cornerRadius: 6)
                .stroke(highlightedTable == node.id ? Color.accentColor : Color.secondary.opacity(0.4),
                        lineWidth: highlightedTable == node.id ? 2 : 1)
        )
        .clipShape(RoundedRectangle(cornerRadius: 6))
        .shadow(radius: 2, y: 1)
        .opacity(isHighlighted ? 1 : 0.35)
        .onTapGesture {
            highlightedTable = (highlightedTable == node.id) ? nil : node.id
        }
        .highPriorityGesture(nodeDragGesture(node))
    }

    // MARK: Toolbar

    private var toolbar: some View {
        HStack(spacing: 6) {
            Button { withAnimation { zoom = min(zoom * 1.2, 3) } } label: { Image(systemName: "plus.magnifyingglass") }
            Button { withAnimation { zoom = max(zoom / 1.2, 0.3) } } label: { Image(systemName: "minus.magnifyingglass") }
            Button { withAnimation { zoom = 1; pan = .zero; panAccumulated = .zero } } label: { Image(systemName: "arrow.counterclockwise") }
                .help("Reset view")
            Divider().frame(height: 16)
            Button { Task { await load(reLayout: true) } } label: { Image(systemName: "wand.and.stars") }
                .help("Auto-layout")
            Button { exportPNG() } label: { Image(systemName: "square.and.arrow.up") }
                .help("Export as PNG")
        }
        .buttonStyle(.borderless)
        .padding(6)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 8))
        .padding(8)
    }

    // MARK: Gestures

    private var panGesture: some Gesture {
        DragGesture()
            .onChanged { value in
                guard draggingNode == nil else { return }
                pan = CGSize(width: panAccumulated.width + value.translation.width,
                             height: panAccumulated.height + value.translation.height)
            }
            .onEnded { _ in panAccumulated = pan }
    }

    private var zoomGesture: some Gesture {
        MagnificationGesture()
            .onChanged { value in zoom = min(max(value, 0.3), 3) }
    }

    private func nodeDragGesture(_ node: ERDGraph.Node) -> some Gesture {
        DragGesture()
            .updating($dragTranslation) { value, state, _ in
                // Live, scaled translation. @GestureState auto-resets to .zero on
                // end, so there's no residual jump between the gesture and state.
                state = CGSize(width: value.translation.width / zoom,
                               height: value.translation.height / zoom)
            }
            .onChanged { _ in
                if draggingNode != node.id { draggingNode = node.id }
            }
            .onEnded { value in
                // Commit the final translation into the persisted offset.
                let base = nodeOffsets[node.id] ?? .zero
                nodeOffsets[node.id] = CGSize(
                    width: base.width + value.translation.width / zoom,
                    height: base.height + value.translation.height / zoom
                )
                draggingNode = nil
            }
    }

    // MARK: Geometry helpers

    /// Live offset for a node = its persisted offset plus the in-flight drag
    /// translation (only for the node currently being dragged).
    private func liveOffset(_ id: String) -> CGSize {
        let base = nodeOffsets[id] ?? .zero
        guard draggingNode == id else { return base }
        return CGSize(width: base.width + dragTranslation.width,
                      height: base.height + dragTranslation.height)
    }

    private func center(of node: ERDGraph.Node) -> CGPoint {
        let off = liveOffset(node.id)
        return CGPoint(x: node.position.x + node.size.width / 2 + off.width,
                       y: node.position.y + node.size.height / 2 + off.height)
    }

    private func nodeRect(_ id: String, in graph: ERDGraph) -> CGRect? {
        guard let node = graph.nodes.first(where: { $0.id == id }) else { return nil }
        let off = liveOffset(id)
        return CGRect(x: node.position.x + off.width, y: node.position.y + off.height,
                      width: node.size.width, height: node.size.height)
    }

    private func isRelated(_ table: String, to highlight: String?) -> Bool {
        guard let highlight, let graph else { return true }
        if table == highlight { return true }
        return graph.edges.contains {
            ($0.sourceTable == highlight && $0.targetTable == table) ||
            ($0.targetTable == highlight && $0.sourceTable == table)
        }
    }

    // MARK: Edge drawing

    private func drawEdge(ctx: GraphicsContext, from: CGRect, to: CGRect, edge: ERDGraph.Edge) {
        let start = edgeAnchor(from: from, toward: to.center)
        let end = edgeAnchor(from: to, toward: from.center)
        var path = Path()
        path.move(to: start)
        // Simple orthogonal-ish curve to reduce visual overlap with boxes.
        let midX = (start.x + end.x) / 2
        path.addCurve(to: end,
                      control1: CGPoint(x: midX, y: start.y),
                      control2: CGPoint(x: midX, y: end.y))

        let dim = highlightedTable != nil &&
            edge.sourceTable != highlightedTable && edge.targetTable != highlightedTable
        let color: Color = dim ? .secondary.opacity(0.15) : .accentColor.opacity(0.7)
        ctx.stroke(path, with: .color(color), lineWidth: dim ? 1 : 1.5)

        // Cardinality markers: "1" at the target (PK) side, "N" / "N:N" at source.
        let sourceLabel = edge.cardinality == .manyToMany ? "N" : "N"
        drawLabel(ctx: ctx, text: sourceLabel, at: start, color: color)
        drawLabel(ctx: ctx, text: "1", at: end, color: color)
    }

    private func drawLabel(ctx: GraphicsContext, text: String, at point: CGPoint, color: Color) {
        let resolved = ctx.resolve(Text(text).font(.system(size: 9, weight: .bold)).foregroundColor(color))
        ctx.draw(resolved, at: point)
    }

    /// Anchor point on the edge of `rect` pointing toward `target`.
    private func edgeAnchor(from rect: CGRect, toward target: CGPoint) -> CGPoint {
        let c = rect.center
        let dx = target.x - c.x, dy = target.y - c.y
        guard dx != 0 || dy != 0 else { return c }
        let halfW = rect.width / 2, halfH = rect.height / 2
        let scale = 1.0 / max(abs(dx) / halfW, abs(dy) / halfH)
        return CGPoint(x: c.x + dx * scale, y: c.y + dy * scale)
    }

    // MARK: Loading

    private func load(reLayout: Bool = false) async {
        guard let connection = appState.activeConnection, let config = appState.activeConfig else {
            graph = nil
            return
        }
        isLoading = true
        error = nil
        defer { isLoading = false }

        let schema = config.databaseName.isEmpty ? "main" : config.databaseName
        guard let sqlDB = connection.sqlDatabase else {
            error = "Diagrams are only available for SQL databases."
            return
        }

        do {
            // Tables + columns.
            let tableInfos = try await connection.listTables(in: schema)
            var tables: [(name: String, columns: [(name: String, type: String?)])] = []
            for t in tableInfos {
                let structSQL = sqlDB.tableStructureSQL(table: t.name, orderBy: nil, sort: .ascending)
                let cols = (try? await connection.fetchRows(query: structSQL))?.rows.compactMap { row -> (String, String?)? in
                    guard let name = row.first?.displayString, !name.isEmpty else { return nil }
                    let type = row.count > 1 ? row[1].displayString : nil
                    return (name, type)
                } ?? []
                tables.append((t.name, cols))
            }

            // All foreign keys at once.
            let fkSQL = sqlDB.allRelationsSQL(schema: schema)
            let fkResult = try await connection.fetchRows(query: fkSQL)
            let fks: [(String, String, String, String)] = fkResult.rows.compactMap { row in
                guard row.count >= 4 else { return nil }
                return (row[0].displayString, row[1].displayString, row[2].displayString, row[3].displayString)
            }

            var g = ERDGraph.build(tables: tables, fks: fks)
            g = ERDLayout.apply(to: g)
            if reLayout { nodeOffsets = [:] }
            graph = g
        } catch {
            self.error = error.localizedDescription
        }
    }

    // MARK: Export

    private func exportPNG() {
        guard let graph, !graph.nodes.isEmpty else { return }
        let renderer = ImageRenderer(content: ERDSnapshot(graph: graph, nodeOffsets: nodeOffsets))
        renderer.scale = 2
        guard let image = renderer.nsImage else { return }

        let panel = NSSavePanel()
        panel.allowedContentTypes = [.png]
        panel.nameFieldStringValue = "erd-diagram.png"
        panel.begin { response in
            guard response == .OK, let url = panel.url,
                  let tiff = image.tiffRepresentation,
                  let rep = NSBitmapImageRep(data: tiff),
                  let png = rep.representation(using: .png, properties: [:]) else { return }
            try? png.write(to: url)
        }
    }
}

private extension CGRect {
    var center: CGPoint { CGPoint(x: midX, y: midY) }
}
