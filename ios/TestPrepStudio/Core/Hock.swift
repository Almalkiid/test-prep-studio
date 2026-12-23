import Foundation

/// CIA Part 2: the last study unit of each section, and the section's share of the exam.
private let ciaPart2 = [
    (name: "Engagement Planning", weight: 50.0, lastUnit: 7),
    (name: "Information Gathering, Analysis, and Evaluation", weight: 40.0, lastUnit: 15),
    (name: "Engagement Supervision and Communication", weight: 10.0, lastUnit: 17),
]
let part2 = "CIA Part 2"

/// Whether the section is one of the real exam's. AI questions added on the web bring sections of their own.
func isExamSection(_ name: String) -> Bool { ciaPart2.contains { $0.name == name } }

/// The first version shortened two names, and banks saved then still have them.
private let shortNames = ["Information Gathering": ciaPart2[1].name, "Supervision": ciaPart2[2].name]
func fullName(_ section: String) -> String { shortNames[section] ?? section }

public func withFullNames(_ bank: Bank) -> Bank {
    guard bank.name == part2 else { return bank }
    var out = bank
    out.sections = bank.sections.map { Section(name: fullName($0.name), weight: $0.weight) }
    out.questions = bank.questions.map { var q = $0; q.section = fullName(q.section); return q }
    return out
}

public struct Parsed: Sendable {
    public var name: String
    public var questions: [Question]
    /// Questions found but not safe to use: no options, or the two answer marks disagree
    public var skipped: [String]

    public init(name: String, questions: [Question], skipped: [String] = []) {
        self.name = name; self.questions = questions; self.skipped = skipped
    }
}

private let namePattern = Pattern("^.*?\\b(CIA Part \\d)\\b.*HOCK")
private let pageTop = Pattern("^\\d+/\\d+/\\d+, .*HOCK International.*$")
private let pageEnd = Pattern("^https?://\\S*hockinternational\\S*.*$")
private let blockStart = Pattern("^\\d+\\. Question ID:")
private let headPattern = Pattern("\\A\\d+\\. Question ID:\\s*([A-Z]+\\d*\\s+[\\d.]+)\\s*\\(Topic:\\s*([\\s\\S]*?)\\)\\s*\\n")
private let explainedPattern = Pattern("^Correct Answer Explanation for ([A-Z]):")
private let unitPattern = Pattern("^Study Unit (\\d+):\\s*([\\s\\S]*?)\\s+covers\\s+the\\s+information")
private let markPattern = Pattern("^([A-Z])\\. ")
private let endPattern = Pattern("^Question \\d+ of \\d+[\\s\\S]*\\z")

/// Reads the text of a HOCK "Q & answer" PDF. Each question is printed twice; only the second has its options.
public func parseHock(_ raw: String) -> Parsed {
    let name = namePattern.first(raw)?.groups[1] ?? "Question bank"
    let text = pageEnd.replace(pageTop.replace(raw.replacingOccurrences(of: "\r", with: ""), with: ""), with: "")
    let starts = blockStart.all(text).map(\.range.lowerBound)
    var found: [String: Question] = [:], seen: [String] = []
    for (i, start) in starts.enumerated() {
        let block = text.part(start, i + 1 < starts.count ? starts[i + 1] : nil)
        guard let head = headPattern.first(block) else { continue }
        let id = oneLine(head.groups[1])
        seen.append(id)
        if let q = readQuestion(id, oneLine(head.groups[2]), name, block.part(head.range.upperBound)) { found[id] = q }
    }
    let ids = seen.uniqued()
    return Parsed(name: name, questions: ids.compactMap { found[$0] }, skipped: ids.filter { found[$0] == nil })
}

private func readQuestion(_ id: String, _ topic: String, _ bank: String, _ body: String) -> Question? {
    guard let explained = explainedPattern.first(body), let unit = unitPattern.first(body) else { return nil }
    let asked = body.part(0, unit.range.lowerBound)
    let marks = markPattern.all(asked)
    // The options are the last run of A, B, C, D, so a lettered list inside the question is not taken for them
    guard let start = marks.lastIndex(where: { $0.groups[1] == "A" }) else { return nil }
    let run = Array(marks[start...])
    var options = run.enumerated().map { i, mark in
        oneLine(asked.part(mark.range.upperBound, i + 1 < run.count ? run[i + 1].range.lowerBound : nil))
    }
    let letters = run.map { $0.groups[1] }
    guard letters.count >= 2, "ABCDEFGH".hasPrefix(letters.joined()), let answer = letters.firstIndex(of: explained.groups[1]),
          options.firstIndex(where: { $0.hasSuffix("correct") && !$0.hasSuffix(" correct") }) == answer else { return nil }
    options[answer] = String(options[answer].dropLast("correct".count)).trimmed()
    let number = Int(unit.groups[1]) ?? 0, title = oneLine(unit.groups[2])
    let section = bank == part2 ? ciaPart2.first { number <= $0.lastUnit }?.name : nil
    return Question(id: id, section: section ?? title, topic: topic, unit: "Study Unit \(unit.groups[1]): \(title)",
                    text: oneLine(asked.part(0, marks[start].range.lowerBound)), options: options, answer: answer,
                    explanation: oneLine(endPattern.replace(body.part(explained.range.upperBound), with: "")))
}

/// Whether a file is worth adding. HOCK's "Q only" PDFs do carry the answers to one or two of their questions.
public func checkFile(_ file: String, questions: Int, skipped: Int) -> (ok: Bool, problem: String?) {
    if questions + skipped == 0 { return (false, "\(file): no questions found") }
    if skipped >= questions { return (false, "\(file): the answers are not in this file. Choose the version that shows them") }
    return (true, skipped == 0 ? nil : "\(file): \(skipped) question\(skipped == 1 ? "" : "s") left out because \(skipped == 1 ? "its" : "their") answer was unclear")
}

/// Adds newly read questions to a bank. A question already there is replaced, so a PDF can be loaded twice.
public func addToBank(_ bank: Bank?, _ parsed: [Parsed]) -> Bank {
    var all = bank?.questions ?? []
    var place = Dictionary(all.enumerated().map { ($0.element.id, $0.offset) }, uniquingKeysWith: { a, _ in a })
    for q in parsed.flatMap(\.questions) {
        if let i = place[q.id] { all[i] = q } else { place[q.id] = all.count; all.append(q) }
    }
    let count = Dictionary(all.map { ($0.section, 1) }, uniquingKeysWith: +)
    let order = { (name: String) in ciaPart2.firstIndex { $0.name == name } ?? -1 }
    let sections = all.map(\.section).uniqued().map { name in
        Section(name: name, weight: ciaPart2.first { $0.name == name }?.weight ?? Double(count[name]!))
    }.stableSorted { order($0.name) < order($1.name) }
    return Bank(name: bank?.name ?? parsed.first?.name ?? "Question bank", sections: sections, questions: all)
}
