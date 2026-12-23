import Foundation

public struct Score: Hashable, Sendable {
    public var right: Int
    public var total: Int
    public init(right: Int, total: Int) { self.right = right; self.total = total }
    public var percent: Int { total == 0 ? 0 : jsRound(Double(right) / Double(total) * 100) }
}

public enum Verdict: String, Sendable { case ready = "Ready", almost = "Almost", notYet = "Not yet", few = "Not enough yet" }

private let enough = 10

/// Only the first answer to a question counts towards a score.
public func firstAnswers(_ attempts: [Attempt]) -> [String: Attempt] {
    Dictionary(attempts.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
}

public func scoreOf(_ questions: [Question], _ attempts: [Attempt]) -> Score { scoreOf(questions, first: firstAnswers(attempts)) }

public func scoreOf(_ questions: [Question], first: [String: Attempt]) -> Score {
    let answered = questions.compactMap { first[$0.id] }
    return Score(right: answered.filter(\.right).count, total: answered.count)
}

/// Right or wrong for each question answered, oldest first.
public func marksOf(_ questions: [Question], _ attempts: [Attempt]) -> [Bool] {
    let ids = Set(questions.map(\.id))
    var seen = Set<String>()
    return attempts.filter { ids.contains($0.id) && seen.insert($0.id).inserted }.map(\.right)
}

public enum ExamScore: Hashable, Sendable {
    case points(Int)
    /// A section has too few answers
    case more
}

/// An estimate on the CIA exam's scale, where 600 of 750 passes: each section counts as much as it does in the exam.
/// The IIA does not publish how right answers become a score. This takes 75% right as 600, and rounds down to a ten.
/// nil when the exam's section weights are not known. AI questions are left out: they are not the exam's.
public func examScore(_ bank: Bank, _ attempts: [Attempt]) -> ExamScore? {
    guard bank.name == part2 else { return nil }
    let first = firstAnswers(attempts)
    var sum = 0.0, weights = 0.0
    for section in bank.sections where isExamSection(section.name) {
        let score = scoreOf(bank.questions.filter { $0.section == section.name && !$0.isCreated }, first: first)
        if score.total < enough { return .more }
        sum += section.weight * Double(score.right) / Double(score.total)
        weights += section.weight
    }
    if weights == 0 { return nil }
    let share = sum / weights
    let points = share < 0.75 ? 250 + (share / 0.75) * 350 : 600 + ((share - 0.75) / 0.25) * 150
    return .points(Int((points / 10 + 1e-9).rounded(.down)) * 10)
}

/// The low end of the range the true score is in (Wilson, 95% one-sided).
public func lowEnd(_ score: Score) -> Double {
    if score.total == 0 { return 0 }
    let z = 1.645, total = Double(score.total), p = Double(score.right) / total
    let spread = z * ((p * (1 - p)) / total + (z * z) / (4 * total * total)).squareRoot()
    return (p + (z * z) / (2 * total) - spread) / (1 + (z * z) / total)
}

public func verdict(_ score: Score, _ target: Double) -> Verdict {
    if score.total < enough { return .few }
    if lowEnd(score) >= target { return .ready }
    return Double(score.right) / Double(score.total) >= target ? .almost : .notYet
}

public struct TopicRow: Hashable, Sendable {
    public var topic: String
    public var score: Score
}

/// Every topic of a section, weakest first, then those with too few answers.
public func topicRows(_ bank: Bank, _ section: String, _ attempts: [Attempt]) -> [TopicRow] {
    let own = bank.questions.filter { $0.section == section }, first = firstAnswers(attempts)
    let topics = Dictionary(grouping: own, by: \.topic)
    let rank = { (s: Score) in s.total >= enough ? Double(s.right) / Double(s.total) : 2 - Double(s.total) / 100 }
    return own.map(\.topic).uniqued().map { TopicRow(topic: $0, score: scoreOf(topics[$0]!, first: first)) }.stableSorted { a, b in
        let x = rank(a.score), y = rank(b.score)
        return x != y ? x < y : a.topic.compare(b.topic, locale: Locale(identifier: "en")) == .orderedAscending
    }
}

/// The local calendar day, as a number that goes up by one each day.
public func dayOf(_ at: Millis) -> Int {
    let seconds = Double(at) / 1000
    return Int(((seconds + Double(TimeZone.current.secondsFromGMT(for: Date(timeIntervalSince1970: seconds)))) / 86_400).rounded(.down))
}

/// Questions to retest, oldest first. A wrong or unsure answer opens one; right and sure on two different days closes
/// it. One answered right and sure today waits until tomorrow.
public func openMistakes(_ attempts: [Attempt], _ now: Millis) -> [String] {
    var open: [String: (opened: Int, days: Set<Int>)] = [:]
    for (i, a) in attempts.enumerated() {
        if !a.right || !a.sure { open[a.id] = (i, []); continue }
        guard open[a.id] != nil else { continue }
        open[a.id]!.days.insert(dayOf(a.at))
        if open[a.id]!.days.count >= 2 { open[a.id] = nil }
    }
    let today = dayOf(now)
    return open.filter { !$0.value.days.contains(today) }.sorted { $0.value.opened < $1.value.opened }.map(\.key)
}

public func answeredToday(_ attempts: [Attempt], _ now: Millis) -> Int {
    let today = dayOf(now)
    return attempts.filter { dayOf($0.at) == today }.count
}

/// Days in a row with an answer. Today does not break it until it is over.
public func streak(_ attempts: [Attempt], _ now: Millis) -> Int {
    let days = Set(attempts.map { dayOf($0.at) })
    var day = dayOf(now), count = 0
    if !days.contains(day) { day -= 1 }
    while days.contains(day) { count += 1; day -= 1 }
    return count
}
