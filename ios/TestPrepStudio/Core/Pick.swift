import Foundation

private let perTopic = 2

/// How many questions each group gives, by weight. Groups that have run out are filled from the others. Parts of a
/// question are drawn by chance, so a small share still gets its turn over several small sets.
public func quotas(_ weights: [Double], _ available: [Int], _ size: Int, _ random: Random = systemRandom) -> [Int] {
    var out = weights.map { _ in 0 }
    var left = min(size, available.reduce(0, +))
    while left > 0 {
        let room = zip(available, out).map { $0 - $1 }
        let known = zip(weights, room).reduce(0.0) { $0 + ($1.1 > 0 ? $1.0 : 0) }
        // Only weightless groups are left: they share alike
        let own = known > 0 ? weights : weights.map { _ in 1 }
        let total = zip(own, room).reduce(0.0) { $0 + ($1.1 > 0 ? $1.0 : 0) }
        let share = zip(own, room).map { $1 > 0 ? ($0 / total) * Double(left) : 0 }
        var give = zip(share, room).map { min(Int($0), $1) }
        var rest = share.indices.map { give[$0] < room[$0] ? share[$0].truncatingRemainder(dividingBy: 1) : 0 }
        var extra = jsRound(share.reduce(0) { $0 + $1.truncatingRemainder(dividingBy: 1) })
        while extra > 0, rest.contains(where: { $0 > 0 }) {
            extra -= 1
            var at = random() * rest.reduce(0, +)
            var drawn: Int?
            for i in rest.indices where rest[i] > 0 {
                at -= rest[i]
                if at < 0 { drawn = i; break }
            }
            let i = drawn ?? rest.firstIndex { $0 > 0 }!
            give[i] += 1
            rest[i] = 0
        }
        for i in out.indices { out[i] += give[i] }
        left -= give.reduce(0, +)
    }
    return out
}

/// The questions never answered, in the chosen topics.
public func unseenIn(_ bank: Bank, _ attempts: [Attempt], _ topics: [String]) -> [Question] {
    let first = firstAnswers(attempts), chosen = Set(topics)
    return bank.questions.filter { first[$0.id] == nil && (chosen.isEmpty || chosen.contains($0.topicKey)) }
}

/// The next set: only questions never answered. Untried topics come first, then the weakest, unless it is random.
public func pickNext(_ bank: Bank, _ attempts: [Attempt], _ choice: Settings, _ random: Random = systemRandom) -> [String] {
    let unseen = unseenIn(bank, attempts, choice.topics)
    if choice.mix == .random { return shuffled(unseen, random).prefix(choice.setSize).map(\.id) }

    let chosen = Set(choice.topics)
    let whole = { (questions: [Question]) in chosen.isEmpty || questions.allSatisfy { chosen.contains($0.topicKey) } }
    // Equal shares go to what was ticked: a whole section counts once, and so does a whole unit, or a topic on its own
    let groups: [(weight: Double, pool: [Question])] = bank.sections.flatMap { s -> [(weight: Double, pool: [Question])] in
        let pool = unseen.filter { $0.section == s.name }
        let inSection = bank.questions.filter { $0.section == s.name }
        if choice.mix == .exam || whole(inSection) { return [(choice.mix == .equal ? 1 : s.weight, pool)] }
        let wholeUnits = Set(Dictionary(grouping: inSection, by: \.unit).filter { whole($0.value) }.keys)
        let part = { (q: Question) in wholeUnits.contains(q.unit) ? q.unit : q.topicKey }
        return pool.map(part).uniqued().map { key in (1, pool.filter { part($0) == key }) }
    }
    let counts = quotas(groups.map(\.weight), groups.map(\.pool.count), choice.setSize, random)

    let first = firstAnswers(attempts)
    var tally: [String: Score] = [:]
    for q in bank.questions {
        guard let answer = first[q.id] else { continue }
        tally[q.topicKey, default: Score(right: 0, total: 0)].total += 1
        if answer.right { tally[q.topicKey]!.right += 1 }
    }
    // Untried topics come before every tried one; the +1/+2 keeps one lucky answer from looking like mastery
    let strength = { (key: String) in tally[key].map { Double($0.right + 1) / Double($0.total + 2) } ?? -1 }
    let picked = zip(groups, counts).flatMap { fromTopics($0.pool, $1, strength, random) }
    return shuffled(picked, random).map(\.id)
}

private func fromTopics(_ pool: [Question], _ count: Int, _ strength: (String) -> Double, _ random: Random) -> [Question] {
    let mixed = shuffled(pool, random)
    let topics = Dictionary(grouping: mixed, by: \.topicKey)
    let order = mixed.map(\.topicKey).uniqued().stableSorted { strength($0) < strength($1) }
    var out: [Question] = [], round = 0
    // One from each topic in turn. Past two each, only when the section has too few topics left to fill the set
    while out.count < count {
        for key in order where round < topics[key]!.count && out.count < count { out.append(topics[key]![round]) }
        if round >= perTopic - 1, order.allSatisfy({ topics[$0]!.count <= round + 1 }) { break }
        round += 1
    }
    return out
}

/// The mistakes waiting the longest.
public func pickRetest(_ bank: Bank, _ attempts: [Attempt], _ size: Int, _ now: Millis) -> [String] {
    let known = Set(bank.questions.map(\.id))
    return Array(openMistakes(attempts, now).filter(known.contains).prefix(size))
}
