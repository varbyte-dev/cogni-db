import Foundation
import CoreGraphics

/// Deterministic force-directed layout for an `ERDGraph`. Nodes repel each other
/// and connected nodes attract, iterated a fixed number of steps. Deterministic
/// (seeded initial placement) so the same schema always lays out the same way,
/// which matters for tests and for a stable user experience.
public enum ERDLayout {
    public struct Config: Sendable {
        public var iterations: Int = 400
        public var repulsion: Double = 120_000   // node-node repel strength
        public var attraction: Double = 0.02      // edge spring strength
        public var idealEdgeLength: Double = 320
        public var canvasPadding: CGFloat = 60
        public init() {}
    }

    /// Returns a new graph with `position` assigned to each node.
    public static func apply(to graph: ERDGraph, config: Config = Config()) -> ERDGraph {
        guard !graph.nodes.isEmpty else { return graph }
        var positions = seedPositions(graph)
        let ids = graph.nodes.map(\.id)
        let index = Dictionary(uniqueKeysWithValues: ids.enumerated().map { ($1, $0) })

        // Adjacency for attraction.
        let edges: [(Int, Int)] = graph.edges.compactMap { e in
            guard let a = index[e.sourceTable], let b = index[e.targetTable], a != b else { return nil }
            return (a, b)
        }

        for _ in 0..<config.iterations {
            var disp = Array(repeating: CGVector(dx: 0, dy: 0), count: positions.count)

            // Repulsion between every pair of nodes.
            for i in 0..<positions.count {
                for j in (i + 1)..<positions.count {
                    let dx = positions[i].x - positions[j].x
                    let dy = positions[i].y - positions[j].y
                    let distSq = max(dx * dx + dy * dy, 0.01)
                    let force = config.repulsion / distSq
                    let dist = sqrt(distSq)
                    let ux = dx / dist, uy = dy / dist
                    disp[i].dx += ux * force; disp[i].dy += uy * force
                    disp[j].dx -= ux * force; disp[j].dy -= uy * force
                }
            }

            // Attraction along edges.
            for (a, b) in edges {
                let dx = positions[b].x - positions[a].x
                let dy = positions[b].y - positions[a].y
                let dist = max(sqrt(dx * dx + dy * dy), 0.01)
                let force = config.attraction * (dist - config.idealEdgeLength)
                let ux = dx / dist, uy = dy / dist
                disp[a].dx += ux * force; disp[a].dy += uy * force
                disp[b].dx -= ux * force; disp[b].dy -= uy * force
            }

            // Apply displacement with a step cap to keep it stable.
            for i in 0..<positions.count {
                let d = disp[i]
                let mag = max(sqrt(d.dx * d.dx + d.dy * d.dy), 0.01)
                let capped = min(mag, 30)
                positions[i].x += (d.dx / mag) * capped
                positions[i].y += (d.dy / mag) * capped
            }
        }

        // Normalize so the top-left of the bounding box is at padding.
        let minX = positions.map(\.x).min() ?? 0
        let minY = positions.map(\.y).min() ?? 0
        var result = graph
        for i in 0..<result.nodes.count {
            result.nodes[i].position = CGPoint(
                x: positions[i].x - minX + config.canvasPadding,
                y: positions[i].y - minY + config.canvasPadding
            )
        }
        return result
    }

    /// Deterministic initial placement on a circle (seeded by index), so the
    /// layout is reproducible rather than random.
    private static func seedPositions(_ graph: ERDGraph) -> [CGPoint] {
        let n = graph.nodes.count
        let radius = Double(max(n, 1)) * 60
        return (0..<n).map { i in
            let angle = (Double(i) / Double(max(n, 1))) * 2 * .pi
            return CGPoint(x: cos(angle) * radius, y: sin(angle) * radius)
        }
    }
}
