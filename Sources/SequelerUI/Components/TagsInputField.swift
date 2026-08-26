import SwiftUI

/// A tag-style input: shows the current values as removable chips and an entry
/// field. Typing a comma or pressing Return commits the current text as a new
/// chip. Backspace on an empty field removes the last chip. Used for query
/// parameters so a single value or a list (for `IN (...)`) reads the same.
struct TagsInputField: View {
    @Binding var tags: [String]
    var placeholder: String = "value"

    @State private var draft = ""

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            if !tags.isEmpty {
                FlowLayout(spacing: 4) {
                    ForEach(Array(tags.enumerated()), id: \.offset) { index, tag in
                        chip(tag, at: index)
                    }
                }
            }
            TextField(placeholder, text: $draft)
                .textFieldStyle(.roundedBorder)
                .font(.system(size: 12))
                .onChange(of: draft) { _, newValue in
                    // Comma commits the chip (typing "1," → chip "1").
                    if newValue.contains(",") {
                        let parts = newValue.split(separator: ",", omittingEmptySubsequences: true)
                        for part in parts { commit(String(part)) }
                        draft = ""
                    }
                }
                .onSubmit { commit(draft); draft = "" }
        }
    }

    private func chip(_ tag: String, at index: Int) -> some View {
        HStack(spacing: 3) {
            Text(tag).font(.system(size: 11)).lineLimit(1)
            Button {
                tags.remove(at: index)
            } label: {
                Image(systemName: "xmark").font(.system(size: 7, weight: .bold))
            }
            .buttonStyle(.plain)
            .foregroundStyle(.secondary)
        }
        .padding(.horizontal, 6)
        .padding(.vertical, 3)
        .background(Capsule().fill(Color.accentColor.opacity(0.18)))
        .overlay(Capsule().stroke(Color.accentColor.opacity(0.35), lineWidth: 0.5))
    }

    private func commit(_ text: String) {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        tags.append(trimmed)
    }
}

/// Minimal flow layout that wraps chips onto new lines when they overflow.
struct FlowLayout: Layout {
    var spacing: CGFloat = 4

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let maxWidth = proposal.width ?? .infinity
        var x: CGFloat = 0, y: CGFloat = 0, rowHeight: CGFloat = 0
        for subview in subviews {
            let size = subview.sizeThatFits(.unspecified)
            if x + size.width > maxWidth, x > 0 {
                x = 0; y += rowHeight + spacing; rowHeight = 0
            }
            x += size.width + spacing
            rowHeight = max(rowHeight, size.height)
        }
        return CGSize(width: maxWidth == .infinity ? x : maxWidth, height: y + rowHeight)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let maxWidth = bounds.width
        var x: CGFloat = bounds.minX, y: CGFloat = bounds.minY, rowHeight: CGFloat = 0
        for subview in subviews {
            let size = subview.sizeThatFits(.unspecified)
            if x + size.width > bounds.minX + maxWidth, x > bounds.minX {
                x = bounds.minX; y += rowHeight + spacing; rowHeight = 0
            }
            subview.place(at: CGPoint(x: x, y: y), proposal: ProposedViewSize(size))
            x += size.width + spacing
            rowHeight = max(rowHeight, size.height)
        }
    }
}
