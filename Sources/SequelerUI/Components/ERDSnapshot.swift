import SwiftUI
import SequelerCore

/// A static, non-interactive rendering of the ERD used only for PNG export via
/// `ImageRenderer`. Mirrors the on-screen layout (positions + offsets) but with
/// no gestures or state.
struct ERDSnapshot: View {
    let graph: ERDGraph
    let nodeOffsets: [String: CGSize]

    private var bounds: CGSize {
        var maxX: CGFloat = 0, maxY: CGFloat = 0
        for node in graph.nodes {
            let off = nodeOffsets[node.id] ?? .zero
            maxX = max(maxX, node.position.x + off.width + node.size.width)
            maxY = max(maxY, node.position.y + off.height + node.size.height)
        }
        return CGSize(width: maxX + 60, height: maxY + 60)
    }

    var body: some View {
        ZStack(alignment: .topLeading) {
            Canvas { ctx, _ in
                for edge in graph.edges {
                    guard let from = rect(edge.sourceTable), let to = rect(edge.targetTable) else { continue }
                    var path = Path()
                    let start = anchor(from, toward: to.center)
                    let end = anchor(to, toward: from.center)
                    let midX = (start.x + end.x) / 2
                    path.move(to: start)
                    path.addCurve(to: end,
                                  control1: CGPoint(x: midX, y: start.y),
                                  control2: CGPoint(x: midX, y: end.y))
                    ctx.stroke(path, with: .color(.accentColor.opacity(0.7)), lineWidth: 1.5)
                }
            }
            ForEach(graph.nodes) { node in
                box(node).position(centerOf(node))
            }
        }
        .frame(width: bounds.width, height: bounds.height)
        .background(Color(nsColor: .textBackgroundColor))
    }

    private func box(_ node: ERDGraph.Node) -> some View {
        VStack(spacing: 0) {
            Text(node.id)
                .font(.caption.bold())
                .frame(maxWidth: .infinity).padding(.vertical, 6)
                .background(Color.accentColor.opacity(0.85)).foregroundStyle(.white)
            ForEach(node.columns) { col in
                HStack(spacing: 4) {
                    Text(col.name).font(.system(size: 11))
                    Spacer(minLength: 4)
                    if let type = col.type {
                        Text(type).font(.system(size: 9)).foregroundStyle(.secondary)
                    }
                }
                .padding(.horizontal, 8).frame(height: ERDGraph.rowHeight)
            }
        }
        .frame(width: ERDGraph.nodeWidth)
        .background(Color(nsColor: .windowBackgroundColor))
        .overlay(RoundedRectangle(cornerRadius: 6).stroke(Color.secondary.opacity(0.4), lineWidth: 1))
        .clipShape(RoundedRectangle(cornerRadius: 6))
    }

    private func centerOf(_ node: ERDGraph.Node) -> CGPoint {
        let off = nodeOffsets[node.id] ?? .zero
        return CGPoint(x: node.position.x + off.width + node.size.width / 2,
                       y: node.position.y + off.height + node.size.height / 2)
    }

    private func rect(_ id: String) -> CGRect? {
        guard let node = graph.nodes.first(where: { $0.id == id }) else { return nil }
        let off = nodeOffsets[id] ?? .zero
        return CGRect(x: node.position.x + off.width, y: node.position.y + off.height,
                      width: node.size.width, height: node.size.height)
    }

    private func anchor(_ rect: CGRect, toward target: CGPoint) -> CGPoint {
        let c = CGPoint(x: rect.midX, y: rect.midY)
        let dx = target.x - c.x, dy = target.y - c.y
        guard dx != 0 || dy != 0 else { return c }
        let scale = 1.0 / max(abs(dx) / (rect.width / 2), abs(dy) / (rect.height / 2))
        return CGPoint(x: c.x + dx * scale, y: c.y + dy * scale)
    }
}

private extension CGRect {
    var center: CGPoint { CGPoint(x: midX, y: midY) }
}
