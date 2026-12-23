import PDFKit
import SwiftUI

enum Route: Hashable { case subject(String), topics(String, String), setup(String), settings(String), add, create(String?) }

/// The set on screen: its questions, and then its results.
struct Play: Identifiable { let id: String }

@MainActor @Observable
final class AppModel {
    private(set) var subjects: [Subject] = []
    var path: [Route] = []
    var play: Play? { didSet { if let play { last = play.id; if !Self.trial { UserDefaults.standard.set(play.id, forKey: "last") } } } }
    /// The subject whose set was opened last
    private(set) var last = UserDefaults.standard.string(forKey: "last")
    /// What the last job did, shown until the next one
    var notice = ""
    /// Something that needs attention until it is solved, such as a save that failed
    private var problem = ""
    var message: String { [problem, notice].filter { !$0.isEmpty }.joined(separator: "\n") }
    /// The job going on, such as "Reading file 2 of 16"
    private(set) var working: String?
    /// Moves on when the app comes back or a new day starts, so "today" is right
    private(set) var now = nowMillis()
    private let library: Library
    /// One for every main button, since the next screen's is in the same place
    @ObservationIgnored private var gate = TapGate()
    private static let full = "That could not be saved. Check the free space on this device."

    /// The UI tests start with an empty library and leave nothing behind
    private static let trial = ProcessInfo.processInfo.arguments.contains("-sampleOnly")

    init() {
        library = Library(folder: Self.trial ? FileManager.default.temporaryDirectory.appending(path: UUID().uuidString) : nil)
        refresh()
    }

    /// Shows what the library holds, and says when some of it could not be read.
    private func refresh() {
        subjects = library.subjects
        problem = library.locked > 0 ? "Some subjects could not be opened yet. Unlock the device and come back to the app."
            : library.damaged > 0 ? "\(library.damaged) subject\(library.damaged == 1 ? "" : "s") could not be read, and \(library.damaged == 1 ? "was" : "were") left as \(library.damaged == 1 ? "it is" : "they are")." : ""
    }

    func wake() {
        now = nowMillis()
        if library.locked > 0 { library.reload(); refresh() }
    }
    func subject(_ id: String) -> Subject? { subjects.first { $0.id == id } }

    /// Changes a subject's progress and saves it. When it cannot be saved, nothing changes and the screen says so.
    @discardableResult
    func change(_ id: String, _ work: (inout Progress) -> Void) -> Bool {
        do { try library.change(id, work) } catch { problem = Self.full; return false }
        refresh()
        return true
    }

    func remove(_ id: String) {
        do { try library.remove(id) } catch { notice = "That could not be removed."; return }
        refresh()
        notice = ""
        path = []
    }

    // MARK: Sets

    /// Starts a set and shows it. A set with answers is only replaced when that was said on screen first.
    func start(_ id: String, _ kind: CurrentSet.Kind, replacing: Bool = false) {
        guard gate.pass(), let subject = subject(id) else { return }
        now = nowMillis()
        notice = ""
        let saved = change(id) { p in
            if (p.current?.answered ?? 0) > 0, !replacing { return }
            let ids = kind == .new ? pickNext(subject.bank, p.attempts, p.settings) : pickRetest(subject.bank, p.attempts, p.settings.setSize, now)
            if !ids.isEmpty { p.current = CurrentSet(kind, ids) }
        }
        if saved, self.subject(id)?.progress.current != nil { play = Play(id: id) }
    }

    func edit(_ id: String, _ work: (inout CurrentSet) -> Void) {
        change(id) { p in if var set = p.current { work(&set); p.current = set } }
    }

    /// The question's main button: the next question, the first one left blank, or the results.
    func forward(_ id: String) {
        guard gate.pass(), let subject = subject(id), let set = subject.progress.current else { return }
        if set.index < set.ids.count - 1 { edit(id) { $0.index += 1 } }
        else if let blank = set.answers.firstIndex(where: { $0.chosen == nil }) { edit(id) { $0.index = blank } }
        else { now = nowMillis(); change(id) { $0 = finishSet($0, set, subject.bank, now) } }
    }

    /// Closes the set, unless this is the second half of a double tap.
    func close() { if gate.pass() { play = nil } }

    // MARK: Questions

    private func add(_ name: String, _ questions: [Question], _ progress: Progress = Progress()) throws -> [String] {
        defer { refresh() }
        return try library.add(name, questions, progress)
    }
    private func why(_ error: Error) -> String { error is LibraryError ? "Some subjects are still locked. Unlock the device and try again" : "could not be saved" }

    /// Reads question PDFs and Test Prep Studio question files. Each exam goes to its own subject, and nothing already here is lost.
    func open(_ files: [URL]) async {
        guard working == nil, !files.isEmpty else { return }
        defer { working = nil }
        var problems: [String] = [], banks: [(name: String, questions: [Question])] = [], ids: [String] = []
        for (i, url) in files.enumerated() {
            working = "Reading file \(i + 1) of \(files.count)"
            let file = url.lastPathComponent
            switch await Task.detached(priority: .userInitiated, operation: { Self.read(url) }).value {
            case .backup(let b):
                do { ids += try add(b.bank.name, b.bank.questions, b.progress) } catch { problems.append("\(file): \(why(error))") }
            case .pdf(let parsed):
                let (ok, problem) = checkFile(file, questions: parsed.questions.count, skipped: parsed.skipped.count)
                if let problem { problems.append(problem) }
                guard ok else { continue }
                if let at = banks.firstIndex(where: { $0.name == parsed.name }) { banks[at].questions += parsed.questions }
                else { banks.append((parsed.name, parsed.questions)) }
            case .failed(let why): problems.append("\(file): \(why)")
            }
        }
        var count = 0
        for bank in banks {
            do { ids += try add(bank.name, bank.questions); count += Set(bank.questions.map(\.id)).count }
            catch { problems.append("\(bank.name): \(why(error))") }
        }
        ids = ids.uniqued()
        let done = ids.isEmpty ? "Nothing was added." : count > 0 ? "\(questions(count)) loaded." : "Question file opened."
        notice = ([done] + problems).joined(separator: "\n")
        if ids.count == 1 { path = [.subject(ids[0])] } else if ids.count > 1 { path = [] }
    }

    private enum Read: Sendable { case backup(Backup), pdf(Parsed), failed(String) }
    nonisolated private static func read(_ url: URL) -> Read {
        let open = url.startAccessingSecurityScopedResource()
        defer { if open { url.stopAccessingSecurityScopedResource() } }
        guard let data = try? Data(contentsOf: url) else { return .failed("could not be opened") }
        if url.pathExtension.lowercased() == "json" { return readBackup(data).map(Read.backup) ?? .failed("not a Test Prep Studio question file") }
        guard let pdf = PDFDocument(data: data), !pdf.isLocked else { return .failed("could not be opened") }
        return .pdf(parseHock(pdfText(pdf)))
    }

    /// Whether AI questions can go under this name. They never join a real question bank, so its score stays its own.
    func canCreate(_ name: String) -> Bool { library.canCreate(name) }

    /// Adds the questions in an AI chat's reply.
    func create(_ name: String, _ reply: String) {
        let (found, skipped) = readCreated(reply)
        guard !found.isEmpty else { notice = "No questions found. Paste the whole reply."; return }
        do {
            let ids = try add(name, found)
            notice = "\(questions(found.count)) added.\(skipped > 0 ? " \(skipped) could not be read." : "")"
            path = ids.map(Route.subject)
        } catch { notice = error is LibraryError ? why(error) : Self.full }
    }

    func openSample() {
        notice = ""
        do { path = try add(Sample.name, Sample.questions).map(Route.subject) } catch { notice = error is LibraryError ? why(error) : Self.full }
    }
}

func questions(_ n: Int) -> String { "\(n.formatted()) question\(n == 1 ? "" : "s")" }

/// The question file, which the web app opens too.
struct QuestionFile: Transferable {
    let subject: Subject

    static var transferRepresentation: some TransferRepresentation {
        FileRepresentation(exportedContentType: .json) { file in
            let name = file.subject.bank.name.replacingOccurrences(of: "[/:]", with: " ", options: .regularExpression)
            let folder = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            let url = folder.appending(path: "\(name) backup.json")
            try JSONEncoder().encode(Backup(bank: file.subject.bank, progress: file.subject.progress)).write(to: url)
            return SentTransferredFile(url)
        }
    }
}
