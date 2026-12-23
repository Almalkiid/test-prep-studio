import XCTest
@testable import PrepCore

private typealias Progress = PrepCore.Progress

/// Saving and loading, on real files in a folder of their own.
final class LibraryTests: XCTestCase {
    private var folder: URL!
    private let files = FileManager.default

    override func setUp() { folder = files.temporaryDirectory.appending(path: UUID().uuidString) }
    override func tearDown() {
        for path in files.enumerator(atPath: folder.path)?.allObjects as? [String] ?? [] {
            try? files.setAttributes([.posixPermissions: 0o700], ofItemAtPath: folder.appending(path: path).path)
        }
        try? files.setAttributes([.posixPermissions: 0o700], ofItemAtPath: folder.path)
        try? files.removeItem(at: folder)
    }

    private func made(_ prefix: String, _ count: Int = 12, section: String = "S") -> [Question] {
        (0..<count).map { Question(id: "\(prefix)\($0)", section: section, topic: "T", unit: "U", text: "Q", options: ["a", "b"], answer: 0, explanation: "") }
    }
    private func answer(_ id: String, _ at: Int = 1) -> Attempt { Attempt(id: id, at: at, chosen: 0, sure: true, right: true) }
    private func half(_ ids: [String]) -> CurrentSet {
        var set = CurrentSet(.new, ids)
        set.answers[0].chosen = 1
        return set
    }
    private func lock(_ id: String, _ file: String, _ locked: Bool = true) throws {
        try files.setAttributes([.posixPermissions: locked ? 0 : 0o600], ofItemAtPath: folder.appending(path: "\(id)/\(file).json").path)
    }

    func testEverythingIsThereAfterARestart() throws {
        let library = Library(folder: folder)
        let id = try library.add("Book", made("q"))[0]
        try library.change(id) { $0.attempts = [answer("q0")]; $0.current = half(["q1", "q2"]); $0.settings.target = 0.9 }
        XCTAssertEqual(Library(folder: folder).subjects, library.subjects)
        XCTAssertEqual(Library(folder: folder).subjects.first?.progress.current?.answers[0].chosen, 1)
    }

    func testAnUnfinishedSetInAQuestionFileIsKept() throws {
        var saved = Progress()
        saved.current = half(["q1", "q2"])
        saved.attempts = [answer("q0")]
        let library = Library(folder: folder)
        let id = try library.add("Book", made("q"), saved)[0]
        XCTAssertEqual(library.subjects[0].progress.current, saved.current)
        // A set already going here is not replaced by the file's
        try library.change(id) { $0.current = half(["q5"]) }
        _ = try library.add("Book", made("q"), saved)
        XCTAssertEqual(library.subjects[0].progress.current?.ids, ["q5"])
        XCTAssertEqual(library.subjects[0].progress.attempts.count, 1)
    }

    func testALockedSubjectIsNotDoubledAndComesBack() throws {
        let id = try Library(folder: folder).add("Book", made("q"))[0]
        try lock(id, "bank")
        let library = Library(folder: folder)
        XCTAssertTrue(library.subjects.isEmpty)
        XCTAssertThrowsError(try library.add("Book", made("q")))
        try lock(id, "bank", false)
        library.reload()
        XCTAssertEqual(library.subjects.map(\.id), [id])
        XCTAssertEqual(try library.add("Book", made("q")), [id])
    }

    func testAnUnreadableFolderIsNotTakenForAFreshStart() throws {
        _ = try Library(folder: folder).add("Book", made("q"))
        try files.setAttributes([.posixPermissions: 0], ofItemAtPath: folder.path)
        let library = Library(folder: folder)
        XCTAssertGreaterThan(library.unreadable, 0)
        XCTAssertThrowsError(try library.add("Book", made("q")))
    }

    func testADamagedSubjectIsLeftAloneAndDoesNotStopOthers() throws {
        let id = try Library(folder: folder).add("Book", made("q"))[0], url = folder.appending(path: "\(id)/bank.json")
        try Data("{half".utf8).write(to: url)
        let library = Library(folder: folder)
        XCTAssertEqual(library.unreadable, 1)
        XCTAssertNoThrow(try library.add("Other", made("x")))
        XCTAssertEqual(try Data(contentsOf: url), Data("{half".utf8))
    }

    func testAFailedSaveChangesNothing() throws {
        let library = Library(folder: folder), id = try library.add("Book", made("q"))[0]
        let own = folder.appending(path: id).path
        try files.setAttributes([.posixPermissions: 0o500], ofItemAtPath: own)
        XCTAssertThrowsError(try library.change(id) { $0.attempts = [answer("q0")] })
        XCTAssertTrue(library.subjects[0].progress.attempts.isEmpty)
        try files.setAttributes([.posixPermissions: 0o700], ofItemAtPath: own)
        XCTAssertNoThrow(try library.change(id) { $0.attempts = [answer("q0")] })
    }

    func testAIQuestionsNeverShareASubjectWithRealOnes() throws {
        let library = Library(folder: folder)
        // AI first under the exam's name, then the real bank
        _ = try library.add("cia part 2", made("ai ", section: "Engagement Planning"))
        _ = try library.add("CIA Part 2", made("CIA25 1.", section: "Engagement Planning"))
        // A web file that already mixes them
        var mixed = Progress()
        mixed.attempts = [answer("CIA25 1.0"), answer("ai 0", 2)]
        _ = try library.add("CIA Part 2", made("CIA25 1.", section: "Engagement Planning") + made("ai ", 14, section: "Engagement Planning"), mixed)
        XCTAssertEqual(library.subjects.count, 2)
        for s in library.subjects { XCTAssertEqual(Set(s.bank.questions.map { $0.id.hasPrefix("ai ") }).count, 1) }
        let real = try XCTUnwrap(library.subjects.first { !isCreated($0.bank) }), ai = try XCTUnwrap(library.subjects.first { isCreated($0.bank) })
        XCTAssertEqual(real.bank.name, "CIA Part 2")
        XCTAssertNotEqual(ai.bank.name.lowercased(), "cia part 2")
        XCTAssertEqual([real.progress.attempts.count, ai.progress.attempts.count], [1, 1])
        XCTAssertEqual(ai.bank.questions.count, 14)
    }

    func testAnAIQuestionInAnExamSectionDoesNotCount() {
        let names = ["Engagement Planning", "Information Gathering, Analysis, and Evaluation", "Engagement Supervision and Communication"]
        let real = names.enumerated().flatMap { made("\($0).", section: $1) }, ai = made("ai ", 40, section: names[0])
        let bank = addToBank(nil, [Parsed(name: "CIA Part 2", questions: real + ai)])
        let wrong = ai.map { Attempt(id: $0.id, at: 9, chosen: 1, sure: true, right: false) }
        XCTAssertEqual(examScore(bank, real.map { answer($0.id) } + wrong), .points(750))
    }

    func testTrueAndFalseStayWords() {
        let reply = #"[{"question":"Is it?","options":[true,false,1,0],"answer":"A"}]"#
        XCTAssertEqual(readCreated(reply).questions.first?.options, ["true", "false", "1", "0"])
    }

    /// What one tap on an option costs with a full bank and a long history.
    func testATapIsQuickWithALongHistory() throws {
        let library = Library(folder: folder), id = try library.add("Book", made("q", 1370))[0]
        try library.change(id) { p in p.attempts = (0..<5000).map { Attempt(id: "q\($0 % 1370)", at: 1_790_000_000_000 + $0 * 60_000, chosen: 0, sure: $0 % 3 > 0, right: $0 % 4 > 0) }; p.current = CurrentSet(.new, ["q1"]) }
        let start = ContinuousClock.now
        for i in 0..<10 { try library.change(id) { $0.current!.answers[0].chosen = i % 2 } }
        let tap = (ContinuousClock.now - start) / 10
        let s = library.subjects[0], now = 1_790_300_000_000, again = ContinuousClock.now
        for _ in 0..<10 {
            _ = scoreOf(s.bank.questions, s.progress.attempts); _ = pickRetest(s.bank, s.progress.attempts, 1370, now)
            _ = marksOf(s.bank.questions, s.progress.attempts); _ = answeredToday(s.progress.attempts, now); _ = streak(s.progress.attempts, now)
        }
        print("TIMING tap \(tap) home \((ContinuousClock.now - again) / 10)")
    }
}
