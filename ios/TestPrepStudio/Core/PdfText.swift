import Foundation
import PDFKit

/// A PDF's text, line by line from the top of each page. PDFKit's own text of a page can have its lines out of order, which
/// moves words between a question and its options, so the lines are put in order by where they are.
public func pdfText(_ pdf: PDFDocument) -> String {
    var out = ""
    for i in 0..<pdf.pageCount {
        autoreleasepool {
            guard let page = pdf.page(at: i) else { return }
            let lines = (page.selection(for: page.bounds(for: .mediaBox))?.selectionsByLine() ?? []).map { line in
                (box: line.bounds(for: page), text: line.string ?? "")
            }
            out += inOrder(lines).joined(separator: "\n") + "\n"
        }
    }
    return out
}

/// Top to bottom. Pieces at the same height are one line, read from the left.
func inOrder(_ lines: [(box: CGRect, text: String)]) -> [String] {
    var rows: [[(box: CGRect, text: String)]] = []
    for line in lines.stableSorted(by: { $0.box.midY > $1.box.midY }) {
        if let first = rows.last?.first, abs(first.box.midY - line.box.midY) < min(first.box.height, line.box.height) / 3 {
            rows[rows.count - 1].append(line)
        } else { rows.append([line]) }
    }
    return rows.map { row in row.stableSorted { $0.box.minX < $1.box.minX }.map(\.text).joined() }
}
