import Foundation

/// A question bank with the answers given to it.
public struct Subject: Identifiable, Hashable, Sendable {
    public let id: String
    public var bank: Bank
    public var progress: Progress

    public init(id: String, bank: Bank, progress: Progress) { self.id = id; self.bank = bank; self.progress = progress }
}

/// Each subject is a folder with its questions and its progress. A subject that cannot be read is left alone, so nothing is
/// ever saved over a record that might still be rescued.
final class Storage {
    struct Loaded {
        var subjects: [Subject] = []
        /// There, but the device would not open them, as before it is first unlocked. They can be read later
        var locked = 0
        /// Opened, but not a subject any more
        var damaged = 0
    }

    private let folder: URL
    private let files = FileManager.default

    init(folder: URL? = nil) { self.folder = folder ?? URL.applicationSupportDirectory.appending(path: "Subjects", directoryHint: .isDirectory) }

    private func url(_ id: String, _ name: String) -> URL { folder.appending(path: id).appending(path: "\(name).json") }

    func load() -> Loaded {
        var out = Loaded()
        guard files.fileExists(atPath: folder.path) else { return out }
        guard let ids = try? files.contentsOfDirectory(atPath: folder.path) else { out.locked = 1; return out }
        for id in ids {
            // Without questions there is no subject: the questions are written last
            guard files.fileExists(atPath: url(id, "bank").path) else { continue }
            guard files.fileExists(atPath: url(id, "progress").path) else { out.damaged += 1; continue }
            guard let bankData = try? Data(contentsOf: url(id, "bank")), let progressData = try? Data(contentsOf: url(id, "progress")) else { out.locked += 1; continue }
            guard let bank = try? JSONDecoder().decode(Bank.self, from: bankData), let progress = try? JSONDecoder().decode(Progress.self, from: progressData)
            else { out.damaged += 1; continue }
            out.subjects.append(Subject(id: id, bank: withFullNames(bank), progress: usable(progress, withFullNames(bank))))
        }
        return out
    }

    private func write<T: Encodable>(_ value: T, _ id: String, _ name: String) throws {
        try files.createDirectory(at: folder.appending(path: id), withIntermediateDirectories: true)
        try JSONEncoder().encode(value).write(to: url(id, name), options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
    }
    func saveProgress(_ subject: Subject) throws { try write(subject.progress, subject.id, "progress") }
    func save(_ subject: Subject) throws {
        try write(subject.progress, subject.id, "progress")
        try write(subject.bank, subject.id, "bank")
    }
    func remove(_ id: String) throws { try files.removeItem(at: folder.appending(path: id)) }
}
