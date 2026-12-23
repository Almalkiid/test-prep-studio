import XCTest
@testable import PrepCore

private typealias Progress = PrepCore.Progress

final class HomeTests: XCTestCase {
    private func made(_ name: String, last: Int? = nil) -> Subject {
        var progress = Progress()
        if let last { progress.attempts = [Attempt(id: "q", at: last, chosen: 0, sure: true, right: true)] }
        return Subject(id: name, bank: Bank(name: name, sections: [], questions: []), progress: progress)
    }
    private var five: [Subject] { ["CIA Part 1 Becker", "CIA Part 2", "CIA Part 2 Becker", "CIA Part 3", "CIA Part 3 mock exams"].map { made($0) } }

    func testPart2LeadsBeforeAnythingIsPractised() {
        XCTAssertEqual(homeOrder(five, last: nil).map(\.id), ["CIA Part 2", "CIA Part 2 Becker", "CIA Part 1 Becker", "CIA Part 3", "CIA Part 3 mock exams"])
        XCTAssertEqual(homeOrder([made("Law"), made("Maths")], last: nil).map(\.id), ["Law", "Maths"])
        XCTAssertEqual(homeOrder([], last: "gone"), [])
    }

    func testTheSubjectInUseLeads() {
        var some = five
        some[0] = made("CIA Part 1 Becker", last: 10)
        some[3] = made("CIA Part 3", last: 20)
        XCTAssertEqual(homeOrder(some, last: nil).map(\.id), ["CIA Part 3", "CIA Part 1 Becker", "CIA Part 3 mock exams", "CIA Part 2", "CIA Part 2 Becker"])
        // A set just started has no answers saved yet, so the subject opened last counts first
        XCTAssertEqual(homeOrder(some, last: "CIA Part 2 Becker").first?.id, "CIA Part 2 Becker")
        // One that was removed does not
        XCTAssertEqual(homeOrder(some, last: "gone").first?.id, "CIA Part 3")
    }

    func testExamPart() {
        XCTAssertEqual(["CIA Part 2", "cia part 3 mock exams", "Partners", "Law"].map(examPart), [2, 3, nil, nil])
    }

    func testTheWeek() {
        // Noon on Wednesday 23 December 2026, where the device is
        let now = Int(Calendar.current.date(from: DateComponents(year: 2026, month: 12, day: 23, hour: 12))!.timeIntervalSince1970) * 1000, day = 86_400_000
        let answers = [now, now - day, now - 3 * day, now - 4 * day].map { Attempt(id: "q", at: $0, chosen: 0, sure: true, right: true) }
        let week = weekOf(answers, now, firstWeekday: 1) // Sunday
        XCTAssertEqual(week.map(\.weekday), [1, 2, 3, 4, 5, 6, 7])
        XCTAssertEqual(week.map(\.practised), [true, false, true, true, false, false, false])
        XCTAssertEqual(week.firstIndex(where: \.isToday), 3)
        XCTAssertEqual(weekOf(answers, now, firstWeekday: 2).map(\.practised), [false, true, true, false, false, false, false]) // Monday
        XCTAssertEqual(weekOf(answers, now, firstWeekday: 7).map(\.practised), [true, true, false, true, true, false, false]) // Saturday
    }
}
