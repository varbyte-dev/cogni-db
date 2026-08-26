import AppKit

/// Reads the currently-selected text from the key window's first-responder text
/// view, at the moment it's called (not reactively).
///
/// This is how we implement "run selection" without feeding a selection binding
/// back into CodeEditor (which crashes on tab switches — see QueryEditorPane).
/// Reading on demand is always consistent because we read the live text view.
@MainActor
enum SelectionReader {
    /// Returns the selected substring of the focused text view, or nil if there
    /// is no focused text view or the selection is empty.
    static func selectedText() -> String? {
        guard let responder = NSApp.keyWindow?.firstResponder as? NSTextView else {
            return nil
        }
        let ns = responder.string as NSString
        let range = responder.selectedRange()
        guard range.length > 0, range.location + range.length <= ns.length else {
            return nil
        }
        let selected = ns.substring(with: range).trimmingCharacters(in: .whitespacesAndNewlines)
        return selected.isEmpty ? nil : selected
    }
}
