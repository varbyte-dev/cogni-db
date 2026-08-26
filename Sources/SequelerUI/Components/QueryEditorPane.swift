import SwiftUI
import CodeEditor
import SequelerCore

/// Wraps the CodeEditor for a single query tab.
///
/// IMPORTANT: We deliberately do NOT pass a `selection` binding to CodeEditor.
/// Its `updateTextView` converts the selection range with
/// `NSRange(range, in: textView.string)` — using the *text view's* string, which
/// during a tab switch can differ from `source` for a frame. That mismatch
/// crashes in `String.UTF16View._offsetRange` (SIGTRAP). Omitting `selection`
/// skips that code path entirely, so switching tabs can never crash.
///
/// "Run selection" is recovered separately by reading the NSTextView's current
/// selection at run time (see `SelectionReader`), which is always consistent.
struct QueryEditorPane: View {
    @Binding var sql: String
    let theme: CodeEditor.ThemeName
    let fontSize: Double

    init(sql: Binding<String>, theme: CodeEditor.ThemeName, fontSize: Double) {
        _sql = sql
        self.theme = theme
        self.fontSize = fontSize
    }

    var body: some View {
        CodeEditor(
            source: $sql,
            language: .sql,
            theme: theme,
            fontSize: .constant(fontSize)
        )
    }
}
