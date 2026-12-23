import Foundation

public enum LibraryError: Error { case locked }

/// The subjects on this device, in memory and in storage. Memory changes only when the change was saved.
public final class Library {
    public private(set) var subjects: [Subject] = []
    /// Subjects the device would not open yet. Until it does, nothing is added, or a subject could be there twice
    public private(set) var locked = 0
    public private(set) var damaged = 0
    public var unreadable: Int { locked + damaged }
    private let storage: Storage

    public init(folder: URL? = nil) {
        storage = Storage(folder: folder)
        reload()
    }

    public func reload() {
        let found = storage.load()
        (subjects, locked, damaged) = (found.subjects, found.locked, found.damaged)
        sort()
    }

    private func named(_ name: String, created: Bool) -> Subject? {
        subjects.first { $0.bank.name.lowercased() == name.lowercased() && isCreated($0.bank) == created }
    }
    /// Whether AI questions can go under this name: not a real bank's, nor one kept for a real exam.
    public func canCreate(_ name: String) -> Bool { name.lowercased() != part2.lowercased() && named(name, created: false) == nil }
    private func sort() { subjects.sort { $0.bank.name.localizedStandardCompare($1.bank.name) == .orderedAscending } }

    public func change(_ id: String, _ work: (inout Progress) -> Void) throws {
        guard let i = subjects.firstIndex(where: { $0.id == id }) else { return }
        var next = subjects[i]
        work(&next.progress)
        guard next.progress != subjects[i].progress else { return }
        try storage.saveProgress(next)
        subjects[i] = next
    }

    /// Adds questions, and the progress of a question file, to the subject with this name, or starts it. Returns the ids.
    /// AI questions go to a subject of their own, also out of a web file that mixed them with real ones.
    public func add(_ name: String, _ questions: [Question], _ progress: Progress = Progress()) throws -> [String] {
        if locked > 0 { throw LibraryError.locked }
        let created = questions.filter(\.isCreated), real = questions.filter { !$0.isCreated }
        var ids: [String] = []
        if !real.isEmpty { ids.append(try add(name, real, progress, created: false)) }
        if !created.isEmpty { ids.append(try add(canCreate(name) ? name : "\(name) (AI)", created, progress, created: true)) }
        return ids
    }

    private func add(_ name: String, _ questions: [Question], _ progress: Progress, created: Bool) throws -> String {
        var subject = named(name, created: created) ?? Subject(id: UUID().uuidString, bank: Bank(name: name, sections: [], questions: []), progress: Progress())
        let isNew = subject.bank.questions.isEmpty
        subject.bank = addToBank(isNew ? nil : subject.bank, [Parsed(name: name, questions: questions)])
        let known = Set(subject.bank.questions.map(\.id))
        let answers = mergeAttempts(subject.progress.attempts, progress.attempts.filter { known.contains($0.id) })
        if isNew { subject.progress = progress }
        subject.progress.attempts = answers
        // An unfinished set comes along, unless one is going on here
        if (subject.progress.current?.answered ?? 0) == 0, let set = progress.current { subject.progress.current = set }
        subject.progress = usable(subject.progress, subject.bank)
        try storage.save(subject)
        subjects.removeAll { $0.id == subject.id }
        subjects.append(subject)
        sort()
        return subject.id
    }

    public func remove(_ id: String) throws {
        try storage.remove(id)
        subjects.removeAll { $0.id == id }
    }
}
