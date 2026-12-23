import Foundation
import XCTest
@testable import PrepCore

/// Moves the device to a time zone, or back to its own with nil
func useZone(_ name: String?) {
    if let name { setenv("TZ", name, 1) } else { unsetenv("TZ") }
    tzset()
    NSTimeZone.resetSystemTimeZone()
}

/// The Swift rules must give the web app's answers. test/ios-parity.test.ts writes them, from made-up questions.
final class ParityTests: XCTestCase {
    private struct Row: Decodable { let topic: String, right: Int, total: Int }
    private struct SectionCase: Decodable { let right: Int, total: Int, percent: Int, low: Double, verdict: String, rows: [Row] }
    private struct PickCase: Decodable { let mix: Mix, topics: [String], setSize: Int, ids: [String], numbers: [Double] }
    private enum Exam: Decodable, Equatable {
        case none, more, points(Int)
        init(from decoder: Decoder) throws {
            let c = try decoder.singleValueContainer()
            if c.decodeNil() { self = .none } else if let n = try? c.decode(Int.self) { self = .points(n) } else { self = .more }
        }
    }
    private struct Case: Decodable {
        let bank: Bank, attempts: [Attempt], target: Double, picks: [PickCase], current: CurrentSet, finished: [Attempt]
        let sections: [SectionCase], exam: Exam, mistakes: [String], retest: [String], today: Int, streak: Int
        // A missing or null exam score both mean none
        enum Keys: String, CodingKey { case bank, attempts, target, picks, current, finished, sections, exam, mistakes, retest, today, streak }
        init(from decoder: Decoder) throws {
            let c = try decoder.container(keyedBy: Keys.self)
            bank = try c.decode(Bank.self, forKey: .bank); attempts = try c.decode([Attempt].self, forKey: .attempts)
            target = try c.decode(Double.self, forKey: .target); picks = try c.decode([PickCase].self, forKey: .picks)
            current = try c.decode(CurrentSet.self, forKey: .current); finished = try c.decode([Attempt].self, forKey: .finished)
            sections = try c.decode([SectionCase].self, forKey: .sections); exam = try c.decodeIfPresent(Exam.self, forKey: .exam) ?? .none
            mistakes = try c.decode([String].self, forKey: .mistakes); retest = try c.decode([String].self, forKey: .retest)
            today = try c.decode(Int.self, forKey: .today); streak = try c.decode(Int.self, forKey: .streak)
        }
    }
    private struct Share: Decodable { let weights: [Double], available: [Int], size: Int, out: [Int], numbers: [Double] }
    private struct FileCase: Decodable { let text: String, ok: Bool }
    private struct ParsedCase: Decodable { let name: String, questions: [Question], skipped: [String] }
    private struct HockCase: Decodable { let text: String, parsed: ParsedCase, bank: Bank }
    private struct CreatedCase: Decodable { let reply: String, questions: [Question], skipped: Int }
    private struct Names: Decodable { let bank: Bank, full: Bank, progress: PrepCore.Progress, settings: Settings }
    private struct Fixture: Decodable {
        let now: Millis, cases: [Case], shares: [Share], files: [FileCase], hock: [HockCase], created: [CreatedCase], names: Names
    }
    private static let fixture = try! JSONDecoder().decode(Fixture.self, from: Data(contentsOf:
        URL(fileURLWithPath: #filePath).deletingLastPathComponent().appendingPathComponent("Fixtures/parity.json")))

    // Calendar days are local, and the answers were written in UTC
    override class func setUp() { useZone("UTC") }
    override class func tearDown() { useZone(nil) }

    /// Replays the web app's draw, and fails when more or fewer numbers are drawn.
    private func replay<T>(_ numbers: [Double], _ work: (@escaping PrepCore.Random) -> T) -> T {
        var i = 0
        let out = work { defer { i += 1 }; return i < numbers.count ? numbers[i] : 0 }
        XCTAssertEqual(i, numbers.count)
        return out
    }

    func testPicks() {
        for c in Self.fixture.cases {
            for p in c.picks {
                let settings = Settings(setSize: p.setSize, mix: p.mix, topics: p.topics)
                XCTAssertEqual(replay(p.numbers) { pickNext(c.bank, c.attempts, settings, $0) }, p.ids)
            }
            XCTAssertEqual(pickRetest(c.bank, c.attempts, 10, Self.fixture.now), c.retest)
        }
        for s in Self.fixture.shares { XCTAssertEqual(replay(s.numbers) { quotas(s.weights, s.available, s.size, $0) }, s.out) }
    }

    func testScores() {
        for c in Self.fixture.cases {
            for (section, want) in zip(c.bank.sections, c.sections) {
                let score = scoreOf(c.bank.questions.filter { $0.section == section.name }, c.attempts)
                XCTAssertEqual(score, Score(right: want.right, total: want.total))
                XCTAssertEqual(score.percent, want.percent)
                XCTAssertEqual(lowEnd(score), want.low, accuracy: 1e-12)
                XCTAssertEqual(verdict(score, c.target).rawValue, want.verdict)
                XCTAssertEqual(topicRows(c.bank, section.name, c.attempts), want.rows.map { TopicRow(topic: $0.topic, score: Score(right: $0.right, total: $0.total)) })
            }
            let exam: Exam
            switch examScore(c.bank, c.attempts) { case nil: exam = .none; case .more: exam = .more; case .points(let n): exam = .points(n) }
            XCTAssertEqual(exam, c.exam)
            XCTAssertEqual(openMistakes(c.attempts, Self.fixture.now), c.mistakes)
            XCTAssertEqual(answeredToday(c.attempts, Self.fixture.now), c.today)
            XCTAssertEqual(streak(c.attempts, Self.fixture.now), c.streak)
        }
    }

    func testFinishedSets() {
        for c in Self.fixture.cases {
            var p = PrepCore.Progress()
            p.attempts = c.attempts
            p.current = c.current
            let done = finishSet(p, c.current, c.bank, Self.fixture.now)
            XCTAssertEqual(done.attempts, c.finished)
            XCTAssertEqual(finishSet(done, c.current, c.bank, Self.fixture.now), done, "a second submit must not count twice")
        }
    }

    func testReading() {
        for h in Self.fixture.hock {
            let parsed = parseHock(h.text)
            XCTAssertEqual(parsed.name, h.parsed.name)
            XCTAssertEqual(parsed.questions, h.parsed.questions)
            XCTAssertEqual(parsed.skipped, h.parsed.skipped)
            XCTAssertEqual(addToBank(nil, [parsed]), h.bank)
        }
        for c in Self.fixture.created {
            let (questions, skipped) = readCreated(c.reply)
            XCTAssertEqual(questions, c.questions)
            XCTAssertEqual(skipped, c.skipped)
        }
        for f in Self.fixture.files { XCTAssertEqual(readBackup(Data(f.text.utf8)) != nil, f.ok, String(f.text.prefix(80))) }
        XCTAssertEqual(withFullNames(Self.fixture.names.bank), Self.fixture.names.full)
        XCTAssertEqual(Self.fixture.names.progress.settings, Self.fixture.names.settings)
    }
}
