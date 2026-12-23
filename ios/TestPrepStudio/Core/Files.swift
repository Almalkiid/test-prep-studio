import Foundation

/// Finishes the set on screen. Nothing happens when it was already finished, or has blanks.
public func finishSet(_ progress: Progress, _ shown: CurrentSet, _ bank: Bank, _ now: Millis) -> Progress {
    guard let set = progress.current, set.ids == shown.ids, set.unanswered == 0 else { return progress }
    let answers = Dictionary(bank.questions.map { ($0.id, $0.answer) }, uniquingKeysWith: { _, last in last })
    var out = progress
    out.attempts += zip(set.ids, set.answers).map { id, answer in
        Attempt(id: id, at: now, chosen: answer.chosen!, sure: answer.sure, right: answers[id] == answer.chosen)
    }
    out.current = nil
    out.last = set
    return out
}

/// Reads a question file, or returns nil when it is not one.
public func readBackup(_ data: Data) -> Backup? {
    guard var b = try? JSONDecoder().decode(Backup.self, from: data), b.app == "test-prep-studio", b.version == 1,
          !b.bank.questions.isEmpty, b.bank.questions.allSatisfy({ $0.options.indices.contains($0.answer) }) else { return nil }
    b.bank = withFullNames(b.bank)
    b.progress = usable(b.progress, b.bank)
    return b
}

/// Drops a set that does not fit the bank, so a screen never opens on a question that is not there.
public func usable(_ progress: Progress, _ bank: Bank) -> Progress {
    let options = Dictionary(bank.questions.map { ($0.id, $0.options.count) }, uniquingKeysWith: { a, _ in a })
    let fits = { (set: CurrentSet) in
        set.isWhole && zip(set.ids, set.answers).allSatisfy { id, answer in
            guard let count = options[id] else { return false }
            return answer.chosen.map { (0..<count).contains($0) } ?? true
        }
    }
    var out = progress
    if let set = out.current, !fits(set) { out.current = nil }
    if let set = out.last, !fits(set) || set.unanswered > 0 { out.last = nil }
    return out
}

/// The answers of both, each one once, oldest first.
public func mergeAttempts(_ saved: [Attempt], _ others: [Attempt]) -> [Attempt] {
    let key = { (a: Attempt) in "\(a.id) \(a.at)" }
    let known = Set(saved.map(key))
    return (saved + others.filter { !known.contains(key($0)) }).stableSorted { $0.at < $1.at }
}

// MARK: Questions made by an AI chat

/// What to ask an AI chat that has the book attached.
public func instructions(_ name: String, _ count: Int) -> String {
    """
    Read the attached book and write \(count) multiple-choice practice questions from it for "\(name)".

    Rules:
    - Use only what the book says.
    - Give four options. Exactly one is correct, and the other three are believable.
    - Spread the questions over the chapters, and the correct answers over A, B, C and D.
    - Test understanding, not the wording of the book.
    - Explain in one or two sentences why the answer is correct.

    Reply with one JSON code block and nothing else, like this:
    [{"section": "Chapter name", "topic": "Topic in the chapter", "question": "...", "options": ["...", "...", "...", "..."], "answer": "B", "explanation": "..."}]
    """
}

/// AI questions keep a subject of their own, so their score never mixes with a real question bank's.
public func isCreated(_ bank: Bank) -> Bool { bank.questions.allSatisfy(\.isCreated) }

/// Reads the AI's reply. Each question is read on its own, so a reply that was cut off still gives the rest.
public func readCreated(_ reply: String) -> (questions: [Question], skipped: Int) {
    var questions: [Question] = [], place: [String: Int] = [:], skipped = 0
    for part in objectsIn(reply) {
        guard let q = toQuestion(part) else { skipped += 1; continue }
        if let i = place[q.id] { questions[i] = q } else { place[q.id] = questions.count; questions.append(q) }
    }
    return (questions, skipped)
}

private func objectsIn(_ text: String) -> [String] {
    let all = Array(text.unicodeScalars)
    let string = { (range: Range<Int>) in String(String.UnicodeScalarView(all[range])) }
    var out: [String] = [], start: Int?, quoted = false, i = 0
    while i < all.count {
        if start == nil { if all[i] == "{" { start = i } }
        else if quoted, all[i] == "\\" { i += 1 }
        else if all[i] == "\"" { quoted.toggle() }
        else if all[i] == "}", !quoted { out.append(string(start!..<i + 1)); start = nil }
        i += 1
    }
    if let start { out.append(string(start..<all.count)) }
    return out
}

/// An option as text. JSON's true and false would turn into 1 and 0.
private func words(_ option: Any) -> String {
    if let number = option as? NSNumber, CFGetTypeID(number) == CFBooleanGetTypeID() { return number.boolValue ? "true" : "false" }
    return option as? String ?? "\(option)"
}

private let optionLetter = Pattern("\\A[A-H][.)]\\s+", [])

private func toQuestion(_ json: String) -> Question? {
    guard let raw = try? JSONSerialization.jsonObject(with: Data(json.utf8)) as? [String: Any] else { return nil }
    let text = { (key: String) in (raw[key] as? String).map(oneLine) ?? "" }
    let options = (raw["options"] as? [Any] ?? []).map { optionLetter.replace(words($0), with: "").trimmed() }
    let letter = text("answer").uppercased(), asked = text("question")
    guard letter.count == 1, let answer = Array("ABCDEFGH").firstIndex(of: Character(letter)), options.indices.contains(answer),
          !asked.isEmpty, options.count >= 2, Set(options).count == options.count else { return nil }
    let section = text("section").isEmpty ? "All questions" : text("section")
    return Question(id: "ai \(hash(asked.lowercased()))", section: section, topic: text("topic").isEmpty ? section : text("topic"),
                    unit: section, text: asked, options: options, answer: answer, explanation: text("explanation"))
}

/// The same question always gets the same id, here and in the web app, so pasting a reply twice adds nothing.
private func hash(_ text: String) -> String {
    var a: UInt32 = 0xdeadbeef, b: UInt32 = 0x41c6ce57
    for u in text.unicodeScalars {
        a = (a ^ u.value) &* 2654435761
        b = (b ^ u.value) &* 1597334677
    }
    return String(a, radix: 36) + String(b, radix: 36)
}
