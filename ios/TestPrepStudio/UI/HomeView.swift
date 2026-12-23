import SwiftUI

/// One subject: how far it is, and the next set.
struct HomeView: View {
    let subject: Subject
    @Environment(AppModel.self) private var model
    @Environment(\.dynamicTypeSize) private var type

    var body: some View {
        let bank = subject.bank, progress = subject.progress, hue = Hue(bank.name)
        let score = scoreOf(bank.questions, progress.attempts), left = bank.questions.count - score.total
        let mistakes = pickRetest(bank, progress.attempts, bank.questions.count, model.now).count
        // A set with no answers yet has nothing to continue
        let open = progress.current.flatMap { $0.answered > 0 ? $0 : nil }
        Pages(side: side(open, left)) {
            NoteView(text: model.message)
            NightPanel(hue: hue) {
                VStack(alignment: .leading, spacing: 14) {
                    Bloom(total: bank.questions.count, marks: marksOf(bank.questions, progress.attempts), hue: hue).frame(maxWidth: 220).frame(maxWidth: .infinity)
                    VStack(alignment: .leading, spacing: 3) {
                        Text(bank.name).heading(28).accessibilityAddTraits(.isHeader)
                        Text(left == 0 ? "Bank finished" : "\(questions(left)) left").foregroundStyle(.white.opacity(0.7))
                    }
                    if score.total > 0 {
                        Row(spacing: 16) {
                            Label("\(score.right.formatted()) right", systemImage: "circle.fill").foregroundStyle(hue.lit)
                            Label("\((score.total - score.right).formatted()) wrong", systemImage: "xmark").foregroundStyle(Palette.miss)
                        }
                        .font(.footnote.weight(.semibold))
                    }
                    switch examScore(bank, progress.attempts) {
                    case .points(let points)?: ExamScoreView(points: points)
                    case .more?: Text("Answer 10 questions in every section to see your estimated exam score.").font(.footnote).foregroundStyle(.white.opacity(0.7))
                    case nil: EmptyView()
                    }
                }
            }
        } right: {
            let layout = type.isAccessibilitySize ? AnyLayout(VStackLayout(spacing: 10)) : AnyLayout(HStackLayout(spacing: 10))
            layout {
                tile(score.total == 0 ? "–" : "\(score.percent)%", "score")
                tile("\(answeredToday(progress.attempts, model.now)) / \(progress.settings.dailyGoal)", "today")
                tile("\(streak(progress.attempts, model.now))", "day streak")
            }
            if open == nil, mistakes > 0 {
                Button { model.start(subject.id, .retest) } label: {
                    HStack(spacing: 12) {
                        Image(systemName: "arrow.counterclockwise").font(.title3.weight(.semibold)).foregroundStyle(Palette.orangeInk)
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Retest my mistakes").font(.headline)
                            Text("\(mistakes.formatted()) waiting").font(.footnote).foregroundStyle(Palette.muted)
                        }
                        Spacer(minLength: 0)
                        RowArrow()
                    }
                    .cardStyle(padding: 16)
                }
                .buttonStyle(PressStyle())
            }
            Text("Sections").font(.headline).accessibilityAddTraits(.isHeader)
            VStack(spacing: 0) {
                ForEach(Array(bank.sections.enumerated()), id: \.element.name) { i, section in
                    if i > 0 { Divider() }
                    let own = scoreOf(bank.questions.filter { $0.section == section.name }, progress.attempts)
                    Button { model.path.append(.topics(subject.id, section.name)) } label: {
                        Row {
                            VStack(alignment: .leading, spacing: 3) {
                                Text(section.name).font(.subheadline.weight(.semibold)).multilineTextAlignment(.leading)
                                Text(own.total == 0 ? "Not started" : "\(own.percent)% of \(own.total.formatted())").font(.footnote).foregroundStyle(Palette.muted)
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                            VerdictPill(verdict: verdict(own, progress.settings.target))
                            RowArrow()
                        }
                        .padding(.vertical, 14).contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
            }
            .cardStyle(padding: 16)
        } actions: {
            if let open { Button("Continue, \(open.answered) of \(open.ids.count) answered") { model.play = Play(id: subject.id) }.buttonStyle(.main) }
            else if left > 0 { NextButton(subject: subject) }
        }
        .page()
        .toolbar {
            if left > 0 { Button { model.path.append(.setup(subject.id)) } label: { Label("Choose questions", systemImage: "slider.horizontal.3") } }
            Button { model.path.append(.settings(subject.id)) } label: { Label("Settings", systemImage: "gearshape") }
        }
    }

    private func tile(_ value: String, _ name: String) -> some View {
        VStack(spacing: 3) {
            Text(value).font(.title3.bold()).lineLimit(1).minimumScaleFactor(0.6)
            Text(name).font(.footnote).foregroundStyle(Palette.muted)
        }
        .frame(maxWidth: .infinity).cardStyle(padding: 12, radius: 18).accessibilityElement(children: .combine)
    }

    private func side(_ open: CurrentSet?, _ left: Int) -> SideAction? {
        if open != nil { return SideAction(symbol: "play.fill", label: "Continue") { model.play = Play(id: subject.id) } }
        return left > 0 ? NextButton.side(subject, model) : nil
    }
}

/// Starts the next set in one tap with the choices made last time, or asks when there are none to use.
struct NextButton: View {
    let subject: Subject
    @Environment(AppModel.self) private var model

    private static func next(_ s: Subject) -> Int {
        s.progress.attempts.isEmpty ? 0 : min(s.progress.settings.setSize, unseenIn(s.bank, s.progress.attempts, s.progress.settings.topics).count)
    }
    private static func go(_ s: Subject, _ model: AppModel) {
        if next(s) > 0 { model.start(s.id, .new) } else { model.play = nil; model.path = [.subject(s.id), .setup(s.id)] }
    }
    static func side(_ s: Subject, _ model: AppModel) -> SideAction {
        SideAction(symbol: "play.fill", label: next(s) > 0 ? "Next \(questions(next(s)))" : "Choose questions") { go(s, model) }
    }

    var body: some View {
        let next = Self.next(subject)
        Button(next > 0 ? "Next \(questions(next))" : "Choose questions") { Self.go(subject, model) }.buttonStyle(.main)
    }
}

struct TopicsView: View {
    let subject: Subject
    let section: String

    var body: some View {
        let target = subject.progress.settings.target
        let own = scoreOf(subject.bank.questions.filter { $0.section == section }, subject.progress.attempts)
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                Text(section).heading(26).accessibilityAddTraits(.isHeader)
                Row {
                    Text("\(own.percent)% of \(own.total.formatted()). Target \(jsRound(target * 100))%").font(.subheadline).foregroundStyle(Palette.muted)
                    VerdictPill(verdict: verdict(own, target))
                }
                VStack(spacing: 0) {
                    ForEach(Array(topicRows(subject.bank, section, subject.progress.attempts).enumerated()), id: \.element.topic) { i, row in
                        if i > 0 { Divider() }
                        let v = verdict(row.score, target)
                        VStack(alignment: .leading, spacing: 8) {
                            Row {
                                Text(row.topic).font(.subheadline.weight(.semibold)).frame(maxWidth: .infinity, alignment: .leading)
                                Text(v == .few ? v.rawValue : "\(row.score.percent)%").font(.subheadline).foregroundStyle(v == .few ? Palette.muted : Palette.text)
                            }
                            Bar(percent: v == .few ? 0 : row.score.percent, tint: v.tint)
                            Text(row.score.total == 0 ? "Not started" : "\(row.score.right) right of \(row.score.total)").font(.footnote).foregroundStyle(Palette.muted)
                        }
                        .padding(.vertical, 14).accessibilityElement(children: .combine)
                    }
                }
                .cardStyle(padding: 16)
            }
            .padding(18).frame(maxWidth: 600).frame(maxWidth: .infinity)
        }
        .page()
    }
}

struct SettingsView: View {
    let subject: Subject
    @Environment(AppModel.self) private var model
    @State private var removing = false

    var body: some View {
        let settings = subject.progress.settings
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                Text("Settings").heading(30).accessibilityAddTraits(.isHeader)
                NoteView(text: model.message)
                VStack(spacing: 8) {
                    choice("Daily target", settings.dailyGoal, [10, 20, 30, 50, 100], { "\($0)" }) { p, v in p.settings.dailyGoal = v }
                    Divider()
                    choice("Score target", settings.target, [0.7, 0.75, 0.8, 0.85, 0.9], { "\(jsRound($0 * 100))%" }) { p, v in p.settings.target = v }
                }
                .cardStyle()
                Text("Add questions").font(.headline)
                if isCreated(subject.bank) { Button("Create from a book") { model.notice = ""; model.path.append(.create(subject.bank.name)) }.buttonStyle(.soft) }
                else { FilesButton(label: "Add files").buttonStyle(.soft) }
                Text("Backup").font(.headline)
                Text("One file with this subject's questions and progress. Open it here or in the web app with New subject, and it adds to what is there.").font(.subheadline).foregroundStyle(Palette.muted)
                ShareLink(item: QuestionFile(subject: subject), preview: SharePreview("\(subject.bank.name) backup")) { Text("Save a backup") }.buttonStyle(.soft)
                Button("Remove this subject", role: .destructive) { removing = true }
                    .foregroundStyle(Palette.redInk).frame(maxWidth: .infinity, minHeight: 50)
                    .confirmationDialog("Remove \(subject.bank.name)?", isPresented: $removing, titleVisibility: .visible) {
                        Button("Remove", role: .destructive) { model.remove(subject.id) }
                    } message: { Text("Its questions and your \(subject.progress.attempts.count.formatted()) answers go from this device. This cannot be undone.") }
            }
            .padding(18).frame(maxWidth: 600).frame(maxWidth: .infinity)
        }
        .page()
    }

    private func choice<T: Hashable>(_ label: String, _ value: T, _ values: [T], _ show: @escaping (T) -> String, _ set: @escaping (inout Progress, T) -> Void) -> some View {
        HStack {
            Text(label)
            Spacer()
            Picker(label, selection: Binding(get: { value }, set: { v in model.change(subject.id) { set(&$0, v) } })) {
                ForEach(values.contains(value) ? values : [value] + values, id: \.self) { Text(show($0)).tag($0) }
            }
            .labelsHidden()
            .fixedSize()
        }
        .frame(minHeight: 44)
    }
}
