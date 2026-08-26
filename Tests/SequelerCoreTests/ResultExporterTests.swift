import Testing
@testable import SequelerCore

@Suite("ResultExporter")
struct ResultExporterTests {
    private func sample() -> QueryResult {
        QueryResult(
            columns: [
                ColumnInfo(id: 0, name: "name"),
                ColumnInfo(id: 1, name: "note")
            ],
            rows: [
                [.text("Ada"), .null],
                [.text("with, comma"), .text("has \"quotes\"")]
            ]
        )
    }

    @Test("CSV export escapes commas and quotes, NULL becomes empty")
    func csv() {
        let out = ResultExporter.export(sample(), as: .csv)
        let lines = out.split(separator: "\n", omittingEmptySubsequences: false)
        #expect(lines[0] == "name,note")
        #expect(lines[1] == "Ada,")
        #expect(lines[2] == "\"with, comma\",\"has \"\"quotes\"\"\"")
    }

    @Test("Text export is tab-separated")
    func text() {
        let out = ResultExporter.export(sample(), as: .text)
        let lines = out.split(separator: "\n", omittingEmptySubsequences: false)
        #expect(lines[0] == "name\tnote")
        #expect(lines[1] == "Ada\t")
    }
}
