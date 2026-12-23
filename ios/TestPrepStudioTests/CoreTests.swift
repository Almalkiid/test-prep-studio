import XCTest
import PDFKit
@testable import PrepCore

private typealias Progress = PrepCore.Progress

final class CoreTests: XCTestCase {
    private func bank(_ name: String = "CIA Part 2", perSection: Int = 20) -> Bank {
        let names = ["Engagement Planning", "Information Gathering, Analysis, and Evaluation", "Engagement Supervision and Communication"]
        let questions = names.enumerated().flatMap { s, section in
            (0..<perSection).map { Question(id: "\(s).\($0)", section: section, topic: "T\($0 % 5)", unit: "U", text: "Q", options: ["a", "b"], answer: 0, explanation: "") }
        }
        return addToBank(nil, [Parsed(name: name, questions: questions)])
    }
    private func answers(_ questions: [Question], right: Bool = true) -> [Attempt] {
        questions.enumerated().map { Attempt(id: $1.id, at: $0, chosen: right ? 0 : 1, sure: true, right: right) }
    }

    /// On the web, AI questions added to CIA Part 2 hide the estimate or pull it down.
    func testAIQuestionsDoNotChangeTheExamScore() {
        let real = bank()
        let ai = (0..<50).map { Question(id: "ai \($0)", section: "Chapter 3", topic: "T", unit: "U", text: "Q", options: ["a", "b"], answer: 0, explanation: "") }
        let mixed = addToBank(real, [Parsed(name: real.name, questions: ai)])
        XCTAssertEqual(examScore(real, answers(real.questions)), .points(750))
        XCTAssertEqual(examScore(mixed, answers(real.questions)), .points(750))
        XCTAssertEqual(examScore(mixed, answers(real.questions) + answers(ai, right: false)), .points(750))
        XCTAssertFalse(isCreated(mixed))
        XCTAssertTrue(isCreated(addToBank(nil, [Parsed(name: "Book", questions: ai)])))
    }

    func testTheWholeBankIsAskedOnce() {
        let all = bank(perSection: 47)
        var attempts: [Attempt] = [], sets = 0
        while true {
            let ids = pickNext(all, attempts, Settings())
            if ids.isEmpty { break }
            sets += 1
            attempts += ids.map { Attempt(id: $0, at: sets, chosen: 0, sure: true, right: Bool.random()) }
        }
        XCTAssertEqual(sets, 15)
        XCTAssertEqual(Set(attempts.map(\.id)).count, 141)
        XCTAssertEqual(attempts.count, 141)
    }

    /// The web app reads a missing answer as answered, so an empty one must be written as null.
    func testFilesForTheWebAppKeepNulls() throws {
        var p = Progress()
        p.current = CurrentSet(.new, ["0.0"])
        let data = try JSONEncoder().encode(Backup(bank: bank(), progress: p))
        let text = String(decoding: data, as: UTF8.self)
        XCTAssertTrue(text.contains("\"chosen\":null"))
        XCTAssertTrue(text.contains("\"last\":null"))
        XCTAssertEqual(readBackup(data)?.progress, p)
    }

    func testASetThatDoesNotFitTheBankIsDropped() {
        var p = Progress()
        p.current = CurrentSet(.new, ["gone"])
        p.last = CurrentSet(.new, ["0.0"]) // Never answered
        XCTAssertEqual(usable(p, bank()), Progress())
        p.current = CurrentSet(.new, ["0.0"])
        XCTAssertEqual(usable(p, bank()).current, p.current)
        p.current!.index = 4
        XCTAssertNil(usable(p, bank()).current)
    }

    func testMergingTwiceChangesNothing() {
        let a = Attempt(id: "a", at: 5, chosen: 0, sure: true, right: true), b = Attempt(id: "b", at: 2, chosen: 0, sure: true, right: true)
        XCTAssertEqual(mergeAttempts([a], [b, a]), [b, a])
        XCTAssertEqual(mergeAttempts([b, a], [b, a]), [b, a])
    }

    func testDaysFollowTheClockOnTheWall() {
        for zone in ["UTC", "Asia/Riyadh", "America/Los_Angeles", "Pacific/Kiritimati"] {
            useZone(zone)
            var calendar = Calendar(identifier: .gregorian)
            calendar.timeZone = TimeZone(identifier: zone)!
            for month in 1...12 {
                let start = calendar.date(from: DateComponents(year: 2026, month: month, day: 9))!
                let at = { (hour: Double) in Int((start.timeIntervalSince1970 + hour * 3600) * 1000) }
                XCTAssertEqual(dayOf(at(0)), dayOf(at(22.9)), zone)
                XCTAssertEqual(dayOf(at(-0.1)) + 1, dayOf(at(0)), zone)
            }
        }
        useZone(nil)
    }

    func testLinesAreReadFromTheTop() {
        let line = { (y: CGFloat, x: CGFloat, text: String) in (box: CGRect(x: x, y: y, width: 100, height: 13), text: text) }
        XCTAssertEqual(inOrder([line(72, 89, "third"), line(88, 89, "second"), line(105, 150, "st"), line(105.5, 89, "fir")]), ["first", "second", "third"])
    }

    /// Question banks are never in the repository: set HOCK_DIR to a folder of "Q & answer" PDFs, and HOCK_BANK to the web
    /// app's question file of the same PDFs, to run this.
    func testRealBank() throws {
        let env = ProcessInfo.processInfo.environment
        guard let folder = env["HOCK_DIR"], let file = env["HOCK_BANK"] else { throw XCTSkip("No question bank") }
        let files = FileManager.default.enumerator(at: URL(fileURLWithPath: folder), includingPropertiesForKeys: nil)!
            .compactMap { $0 as? URL }.filter { $0.path.lowercased().contains("hock") && $0.path.lowercased().hasSuffix("answer.pdf") }
        let parsed = files.map { url in
            parseHock(pdfText(PDFDocument(url: url)!))
        }
        let web = try XCTUnwrap(readBackup(Data(contentsOf: URL(fileURLWithPath: file)))).bank
        let read = addToBank(nil, parsed)
        XCTAssertEqual(parsed.flatMap(\.skipped), [])
        XCTAssertEqual(read.questions.count, web.questions.count)
        let byId = Dictionary(uniqueKeysWithValues: read.questions.map { ($0.id, $0) })
        let different = web.questions.filter { byId[$0.id] != $0 }
        for q in different.prefix(5) { print("WEB  \(q)\nPHONE \(String(describing: byId[q.id]))") }
        print("REAL files \(files.count) questions \(read.questions.count) different \(different.count)")
        XCTAssertEqual(different.count, 0)
    }
}
