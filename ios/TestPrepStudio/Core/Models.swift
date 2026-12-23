import Foundation

/// Times are milliseconds since 1970, as the web app stores them, so question files move between the two unchanged.
public typealias Millis = Int

public func nowMillis() -> Millis { Int((Date().timeIntervalSince1970 * 1000).rounded()) }

/// A source of numbers in [0, 1), so tests can fix the draw.
public typealias Random = () -> Double

public let systemRandom: Random = { Double.random(in: 0..<1) }

public struct Question: Codable, Hashable, Identifiable, Sendable {
    public var id: String
    public var section: String
    public var topic: String
    public var unit: String
    public var text: String
    public var options: [String]
    /// Index of the correct option
    public var answer: Int
    public var explanation: String

    public init(id: String, section: String, topic: String, unit: String, text: String, options: [String], answer: Int, explanation: String) {
        self.id = id; self.section = section; self.topic = topic; self.unit = unit
        self.text = text; self.options = options; self.answer = answer; self.explanation = explanation
    }

    /// Made by an AI chat from a book, not from a question bank
    public var isCreated: Bool { id.hasPrefix("ai ") }
    public var topicKey: String { "\(section)\n\(topic)" }
}

public struct Section: Codable, Hashable, Sendable {
    public var name: String
    /// Share of the real exam; only the proportions matter
    public var weight: Double

    public init(name: String, weight: Double) { self.name = name; self.weight = weight }
}

public struct Bank: Codable, Hashable, Sendable {
    public var name: String
    public var sections: [Section]
    public var questions: [Question]

    public init(name: String, sections: [Section], questions: [Question]) {
        self.name = name; self.sections = sections; self.questions = questions
    }
}

public struct Attempt: Codable, Hashable, Sendable {
    public var id: String
    public var at: Millis
    public var chosen: Int
    public var sure: Bool
    public var right: Bool

    public init(id: String, at: Millis, chosen: Int, sure: Bool, right: Bool) {
        self.id = id; self.at = at; self.chosen = chosen; self.sure = sure; self.right = right
    }
}

public struct Answer: Codable, Hashable, Sendable {
    public var chosen: Int?
    public var sure: Bool

    public init(chosen: Int? = nil, sure: Bool = true) { self.chosen = chosen; self.sure = sure }

    /// The web app tells an empty answer by null, so it is written and not left out.
    public func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(chosen, forKey: .chosen)
        try c.encode(sure, forKey: .sure)
    }
}

public struct CurrentSet: Codable, Hashable, Sendable {
    public enum Kind: String, Codable, Sendable { case new, retest }
    public var kind: Kind
    public var ids: [String]
    public var answers: [Answer]
    public var index: Int

    public init(_ kind: Kind, _ ids: [String]) {
        self.kind = kind; self.ids = ids; answers = ids.map { _ in Answer() }; index = 0
    }

    public var unanswered: Int { answers.filter { $0.chosen == nil }.count }
    public var answered: Int { ids.count - unanswered }
    /// Whether every question has an answer beside it and the place is inside the set
    var isWhole: Bool { !ids.isEmpty && ids.count == answers.count && ids.indices.contains(index) }
}

/// How a set is shared out: by exam share, the same from each, or any questions
public enum Mix: String, Codable, CaseIterable, Sendable { case exam, equal, random }

public struct Settings: Codable, Hashable, Sendable {
    public var setSize = 10
    public var mix = Mix.exam
    /// The chosen topics, as topicKey gives them. Empty means all
    public var topics: [String] = []
    public var dailyGoal = 50
    /// 0 to 1
    public var target = 0.8

    public init(setSize: Int = 10, mix: Mix = .exam, topics: [String] = []) { self.setSize = setSize; self.mix = mix; self.topics = topics }

    /// Progress saved by an older version gets the settings it did not have, and the full section names.
    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        setSize = try c.decode(Int.self, forKey: .setSize)
        mix = try c.decodeIfPresent(Mix.self, forKey: .mix) ?? .exam
        topics = (try c.decodeIfPresent([String].self, forKey: .topics) ?? []).map { key in
            let parts = key.components(separatedBy: "\n")
            return parts.count < 2 ? key : "\(fullName(parts[0]))\n\(parts[1])"
        }
        dailyGoal = try c.decodeIfPresent(Int.self, forKey: .dailyGoal) ?? 50
        target = try c.decodeIfPresent(Double.self, forKey: .target) ?? 0.8
    }
}

public struct Progress: Codable, Hashable, Sendable {
    public var version = 1
    public var attempts: [Attempt] = []
    public var current: CurrentSet?
    /// The last finished set, shown on the results screen
    public var last: CurrentSet?
    public var settings = Settings()

    public init() {}

    public func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(version, forKey: .version)
        try c.encode(attempts, forKey: .attempts)
        try c.encode(current, forKey: .current)
        try c.encode(last, forKey: .last)
        try c.encode(settings, forKey: .settings)
    }
}

/// A Test Prep Studio question file: a subject's questions and progress, the same file as in the web app.
public struct Backup: Codable, Hashable, Sendable {
    public var app = "test-prep-studio"
    public var version = 1
    public var bank: Bank
    public var progress: Progress

    public init(bank: Bank, progress: Progress) { self.bank = bank; self.progress = progress }
}

// MARK: Small helpers that match the web app

/// Fisher–Yates with the given source, matching the web app's draw.
func shuffled<T>(_ items: [T], _ random: Random) -> [T] {
    var out = items
    var i = out.count - 1
    while i > 0 {
        out.swapAt(i, min(Int(random() * Double(i + 1)), i))
        i -= 1
    }
    return out
}

extension Array {
    /// A sort that keeps equal items in their order, as JavaScript's does.
    func stableSorted(by less: (Element, Element) -> Bool) -> [Element] {
        enumerated().sorted { a, b in
            if less(a.element, b.element) { return true }
            if less(b.element, a.element) { return false }
            return a.offset < b.offset
        }.map(\.element)
    }
}

public extension Sequence where Element: Hashable {
    /// Each item once, in the order first seen.
    func uniqued() -> [Element] {
        var seen = Set<Element>()
        return filter { seen.insert($0).inserted }
    }
}

/// JavaScript's Math.round: halves go up.
func jsRound(_ x: Double) -> Int { Int((x + 0.5).rounded(.down)) }

/// A regular expression whose ^ and $ match at every line.
struct Pattern {
    private let regex: NSRegularExpression

    init(_ pattern: String, _ options: NSRegularExpression.Options = [.anchorsMatchLines]) {
        regex = try! NSRegularExpression(pattern: pattern, options: options)
    }
    struct Match {
        let range: Range<Int>
        /// The whole match, then its groups
        let groups: [String]
    }
    func all(_ text: String) -> [Match] {
        let ns = text as NSString
        return regex.matches(in: text, range: NSRange(location: 0, length: ns.length)).map { m in
            Match(range: m.range.location..<(m.range.location + m.range.length), groups: (0..<m.numberOfRanges).map {
                let r = m.range(at: $0)
                return r.location == NSNotFound ? "" : ns.substring(with: r)
            })
        }
    }
    func first(_ text: String) -> Match? { all(text).first }
    func replace(_ text: String, with other: String) -> String {
        regex.stringByReplacingMatches(in: text, range: NSRange(location: 0, length: (text as NSString).length),
                                       withTemplate: NSRegularExpression.escapedTemplate(for: other))
    }
}

extension String {
    func trimmed() -> String { trimmingCharacters(in: .whitespacesAndNewlines) }
    /// UTF-16 places, as the patterns above give them
    func part(_ from: Int, _ to: Int? = nil) -> String {
        let ns = self as NSString
        return ns.substring(with: NSRange(location: from, length: (to ?? ns.length) - from))
    }
}

private let spaces = Pattern("\\s+")
func oneLine(_ text: String) -> String { spaces.replace(text, with: " ").trimmed() }
