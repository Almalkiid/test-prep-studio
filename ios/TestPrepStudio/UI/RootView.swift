import SwiftUI
import UniformTypeIdentifiers

struct RootView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        @Bindable var model = model
        NavigationStack(path: $model.path) {
            SubjectsView().navigationDestination(for: Route.self) { route in
                switch route {
                case .subject(let id): with(id) { HomeView(subject: $0) }
                case .topics(let id, let section): with(id) { TopicsView(subject: $0, section: section) }
                case .setup(let id): with(id) { SetupView(subject: $0) }
                case .settings(let id): with(id) { SettingsView(subject: $0) }
                case .add: AddView()
                case .create(let name): CreateView(fixed: name)
                }
            }
        }
        .accessibilityHidden(model.working != nil)
        .fullScreenCover(item: $model.play) { SetView(id: $0.id) }
        .overlay {
            if let working = model.working {
                VStack(spacing: 14) { ProgressView().controlSize(.large); Text(working).font(.headline).monospacedDigit() }
                    .padding(28).background(.regularMaterial, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
                    .frame(maxWidth: .infinity, maxHeight: .infinity).background(.black.opacity(0.2)).ignoresSafeArea()
                    .onAppear { AccessibilityNotification.Announcement("Reading files").post() }
            }
        }
    }

    @ViewBuilder private func with(_ id: String, @ViewBuilder _ content: (Subject) -> some View) -> some View {
        if let subject = model.subject(id) { content(subject) }
    }
}

/// The page behind every screen.
extension View {
    func page(_ title: String = "") -> some View {
        foregroundStyle(Palette.text).background(Palette.bg.ignoresSafeArea())
            .navigationTitle(title).navigationBarTitleDisplayMode(.inline)
    }
}

struct SubjectsView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.book) private var book
    @Environment(\.foldX) private var foldX

    /// On two pages, the left column ends before the fold
    private var column: CGFloat? { book ? foldX - 18 - Book.gutter : nil }

    var body: some View {
        if model.subjects.isEmpty { AddView() } else {
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    Text(greeting).heading(30).accessibilityAddTraits(.isHeader)
                    NoteView(text: model.message)
                    LazyVGrid(columns: column.map { [GridItem(.fixed($0), spacing: Book.gutter * 2), GridItem(.flexible())] } ?? [GridItem(.flexible())], spacing: 14) {
                        ForEach(model.subjects) { subject in
                            Button { model.notice = ""; model.path.append(.subject(subject.id)) } label: { SubjectCard(subject: subject) }.buttonStyle(PressStyle())
                        }
                    }
                    Button { model.notice = ""; model.path.append(.add) } label: { Label("New subject", systemImage: "plus") }.buttonStyle(.soft).frame(width: column)
                }
                .padding(18).frame(maxWidth: book ? .infinity : 600).frame(maxWidth: .infinity)
            }
            .page()
        }
    }

    private var greeting: String {
        let hour = Calendar.current.component(.hour, from: Date(timeIntervalSince1970: Double(model.now) / 1000))
        return "Good \(hour < 12 ? "morning" : hour < 18 ? "afternoon" : "evening")"
    }
}

private struct SubjectCard: View {
    let subject: Subject

    var body: some View {
        let hue = Hue(subject.bank.name), score = scoreOf(subject.bank.questions, subject.progress.attempts)
        NightPanel(hue: hue) {
            VStack(alignment: .leading, spacing: 4) {
                Text(subject.bank.name).heading(24).multilineTextAlignment(.leading)
                Spacer(minLength: 40)
                Text(score.total == 0 ? "Not started" : "Score \(score.percent)%").font(.headline)
                Text("\(score.total.formatted()) of \(questions(subject.bank.questions.count))").font(.footnote).foregroundStyle(.white.opacity(0.7))
            }
            .frame(maxWidth: .infinity, minHeight: 148, alignment: .leading)
            .padding(.trailing, 90)
            .background(alignment: .trailing) {
                Bloom(total: subject.bank.questions.count, marks: marksOf(subject.bank.questions, subject.progress.attempts), hue: hue)
                    .frame(width: 230, height: 230).offset(x: 74)
            }
        }
        .accessibilityElement(children: .combine)
    }
}

/// A new subject: from files, or from a book with an AI chat. Also the first screen, when there is nothing yet.
struct AddView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        Pages {
            Text(model.subjects.isEmpty ? "Test Prep Studio" : "New subject").heading(30).accessibilityAddTraits(.isHeader)
            NoteView(text: model.message)
            VStack(alignment: .leading, spacing: 14) {
                Emblem(symbol: "doc.text")
                Text("Load questions").font(.title3.bold())
                Text("HOCK PDFs that show the answers, or a Test Prep Studio question file.").font(.subheadline).foregroundStyle(Palette.muted)
                FilesButton(label: "Choose files").buttonStyle(.main)
            }
            .cardStyle()
        } right: {
            VStack(alignment: .leading, spacing: 14) {
                Emblem(symbol: "sparkles")
                Text("Create questions").font(.title3.bold())
                Text("From any book, with ChatGPT or Claude.").font(.subheadline).foregroundStyle(Palette.muted)
                Button("Create from a book") { model.notice = ""; model.path.append(.create(nil)) }.buttonStyle(.soft)
            }
            .cardStyle()
            if model.subjects.isEmpty { Button("Try a sample first") { model.openSample() }.buttonStyle(.soft) }
        } actions: { EmptyView() }
        .page()
    }
}

private struct Emblem: View {
    let symbol: String
    var body: some View {
        Image(systemName: symbol).font(.title3.weight(.semibold)).foregroundStyle(Color(hex: 0x8df0ff)).frame(width: 46, height: 46)
            .background(Palette.night, in: RoundedRectangle(cornerRadius: 14, style: .continuous)).accessibilityHidden(true)
    }
}

/// Picks question PDFs and question files, several at once.
struct FilesButton: View {
    let label: String
    @Environment(AppModel.self) private var model
    @State private var choosing = false

    var body: some View {
        Button(label) { choosing = true }
            .disabled(model.working != nil)
            .fileImporter(isPresented: $choosing, allowedContentTypes: [.pdf, .json], allowsMultipleSelection: true) { result in
                switch result {
                case .success(let files): Task { await model.open(files) }
                case .failure: model.notice = "The files could not be opened."
                }
            }
    }
}

struct CreateView: View {
    /// The subject to add to, or nil for a new one
    let fixed: String?
    @Environment(AppModel.self) private var model
    @State private var name = ""
    @State private var count = 20
    @State private var copied = false
    @State private var reply = ""

    private var title: String { String((fixed ?? name).trimmingCharacters(in: .whitespacesAndNewlines).prefix(80)) }
    private var taken: Bool { !model.canCreate(title) }

    var body: some View {
        Pages {
            Text("Create questions").heading(30).accessibilityAddTraits(.isHeader)
            NoteView(text: model.message)
            VStack(alignment: .leading, spacing: 16) {
                VStack(alignment: .leading, spacing: 8) {
                    Text("Subject name").font(.headline)
                    if let fixed { Text(fixed) } else {
                        TextField("For example, CFA Level 1", text: $name).modifier(Field()).onChange(of: name) { copied = false }
                    }
                    if taken { NoteView(text: "\(title) is the name of a real question bank. Give AI questions a name of their own, so its score stays true.", ink: Palette.orangeInk, soft: Palette.orangeSoft) }
                }
                Choices(label: "How many questions", value: $count, options: [10, 20, 30, 50].map { ($0, "\($0)") }).onChange(of: count) { copied = false }
                Button(copied ? "Copied" : "1. Copy the instructions") { UIPasteboard.general.string = instructions(title, count); copied = true }
                    .buttonStyle(.main).disabled(title.isEmpty || taken)
            }
            .cardStyle()
        } right: {
            VStack(alignment: .leading, spacing: 14) {
                Text("**2. Open ChatGPT or Claude.** Attach your book, paste the instructions and send.")
                Text("3. Paste the reply here").font(.headline)
                TextField("The whole reply", text: $reply, axis: .vertical).lineLimit(4...8).modifier(Field())
                    .autocorrectionDisabled().textInputAutocapitalization(.never)
                PasteButton(payloadType: String.self) { reply = $0.joined(separator: "\n") }
                Button("Add questions") { model.create(title, reply) }.buttonStyle(.main)
                    .disabled(title.isEmpty || taken || reply.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }
            .cardStyle()
        } actions: { EmptyView() }
        .scrollDismissesKeyboard(.interactively)
        .page()
    }
}

private struct Field: ViewModifier {
    func body(content: Content) -> some View {
        content.padding(13).background(Palette.bg, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(Palette.edge, lineWidth: 1.5))
    }
}
