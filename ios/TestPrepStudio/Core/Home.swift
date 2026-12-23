import Foundation

/// The exam part in a subject's name, as in "CIA Part 2 Becker".
public func examPart(_ name: String) -> Int? {
    name.firstMatch(of: #/(?i)\bpart (\d)\b/#).flatMap { Int($0.1) }
}

/// The home page's subjects. The first is the one in use: opened last, else answered last, else CIA Part 2. Then the others,
/// most recently answered first, then those for the same exam part, then as they came.
public func homeOrder(_ subjects: [Subject], last: String?) -> [Subject] {
    let latest = { (s: Subject) in s.progress.attempts.map(\.at).max() ?? 0 }
    let used = subjects.filter { latest($0) > 0 }.max { latest($0) < latest($1) }
    guard let lead = subjects.first(where: { $0.id == last }) ?? used ?? subjects.first(where: { $0.bank.name == part2 }) ?? subjects.first else { return [] }
    let part = examPart(lead.bank.name)
    let others = subjects.filter { $0.id != lead.id }.map { (subject: $0, at: latest($0), same: part != nil && examPart($0.bank.name) == part) }
    return [lead] + others.stableSorted { a, b in a.at != b.at ? a.at > b.at : a.same && !b.same }.map(\.subject)
}

public struct WeekDay: Hashable, Sendable {
    /// 1 is Sunday, as in Calendar
    public var weekday: Int
    public var practised: Bool
    public var isToday: Bool
}

/// The seven days of this week, and whether there was an answer on each.
public func weekOf(_ attempts: [Attempt], _ now: Millis, firstWeekday: Int) -> [WeekDay] {
    let days = Set(attempts.map { dayOf($0.at) }), today = dayOf(now)
    let weekday = { (day: Int) in (day + 4) % 7 + 1 } // Day 0, 1 January 1970, was a Thursday
    let start = today - (weekday(today) - firstWeekday + 7) % 7
    return (start..<start + 7).map { WeekDay(weekday: weekday($0), practised: days.contains($0), isToday: $0 == today) }
}
