import SwiftUI

/// The set on screen: its questions, and its results once it is submitted.
struct SetView: View {
    let id: String
    @Environment(AppModel.self) private var model

    var body: some View {
        NavigationStack {
            if let subject = model.subject(id) {
                if let set = subject.progress.current { QuestionView(subject: subject, set: set) }
                else if let set = subject.progress.last { ResultsView(subject: subject, set: set) }
            }
        }
        .tint(Palette.accentInk)
    }
}

private struct CloseButton: View {
    @Environment(AppModel.self) private var model
    var body: some View { Button { model.close() } label: { Label("Close", systemImage: "xmark") } }
}

/// A to Z. A question file could hold more options than the usual four
private func letter(_ i: Int) -> String { i < 26 ? String(UnicodeScalar(UInt8(65 + i))) : "\(i + 1)" }

private struct QuestionView: View {
    let subject: Subject
    let set: CurrentSet
    @Environment(AppModel.self) private var model
    @State private var jumping = false

    var body: some View {
        if let question = subject.bank.questions.first(where: { $0.id == set.ids[set.index] }) {
            let answer = set.answers[set.index]
            Pages(side: side) {
                steps
                NoteView(text: model.message)
                Text(question.section).font(.caption.weight(.semibold)).foregroundStyle(Palette.accentInk)
                    .padding(.horizontal, 10).padding(.vertical, 5).background(Palette.accentSoft, in: Capsule())
                Text(question.text).font(.title3.weight(.semibold)).fixedSize(horizontal: false, vertical: true).textSelection(.enabled)
            } right: {
                ForEach(Array(question.options.enumerated()), id: \.offset) { i, text in
                    Button { model.edit(subject.id) { $0.answers[$0.index].chosen = i } } label: { option(i, text, answer.chosen == i) }
                        .buttonStyle(PressStyle())
                        .accessibilityLabel("\(letter(i)). \(text)").accessibilityAddTraits(answer.chosen == i ? .isSelected : [])
                }
                Row(spacing: 10) {
                    sureness("Sure", true, answer.sure, Palette.green, Palette.greenSoft, Palette.greenInk)
                    sureness("Unsure", false, !answer.sure, Palette.orange, Palette.orangeSoft, Palette.orangeInk)
                }
                .padding(.top, 4)
            } actions: {
                Button(label) { forward() }.buttonStyle(.main)
            }
            .id(set.index)
            .sensoryFeedback(.selection, trigger: answer.chosen)
            .page("\(set.index + 1) of \(set.ids.count)")
            .sheet(isPresented: $jumping) { overview.tint(Palette.accentInk) }
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { CloseButton() }
                ToolbarItem(placement: .principal) {
                    Button { jumping = true } label: {
                        HStack(spacing: 5) { Text("\(set.index + 1) of \(set.ids.count)").monospacedDigit(); Image(systemName: "chevron.down").font(.caption2.weight(.bold)) }
                            .font(.headline).foregroundStyle(Palette.text).frame(minHeight: 44)
                    }
                    .accessibilityLabel("Question \(set.index + 1) of \(set.ids.count)").accessibilityHint("Shows every question")
                }
                ToolbarItem(placement: .primaryAction) {
                    Button { model.edit(subject.id) { $0.index = max(0, $0.index - 1) } } label: { Label("Previous question", systemImage: "chevron.left") }
                        .disabled(set.index == 0)
                }
            }
        }
    }

    private var last: Bool { self.set.index == self.set.ids.count - 1 }
    private var label: String { !last ? "Next" : set.unanswered > 0 ? "\(set.unanswered) left to answer" : "Submit \(set.ids.count) answer\(set.ids.count == 1 ? "" : "s")" }
    private var side: SideAction {
        SideAction(symbol: !last ? "arrow.right" : set.unanswered > 0 ? "arrow.uturn.left" : "checkmark", label: label) { forward() }
    }

    private func forward() { model.forward(subject.id) }

    /// Every question of the set, to go to any of them.
    private var overview: some View {
        NavigationStack {
            ScrollView {
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 56), spacing: 10)], spacing: 10) {
                    ForEach(set.ids.indices, id: \.self) { i in
                        let done = set.answers[i].chosen != nil
                        Button { model.edit(subject.id) { $0.index = i }; jumping = false } label: {
                            Text("\(i + 1)").font(.headline).frame(maxWidth: .infinity, minHeight: 52)
                                .foregroundStyle(done ? Palette.accentInk : Palette.text)
                                .background(done ? Palette.accentSoft : Palette.card, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                                .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(i == set.index ? Palette.accent : Palette.edge, lineWidth: i == set.index ? 2.5 : 1.5))
                        }
                        .buttonStyle(PressStyle())
                        .accessibilityLabel("Question \(i + 1), \(done ? "answered" : "not answered")")
                    }
                }
                .padding(18)
            }
            .page("\(set.answered) of \(set.ids.count) answered")
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { jumping = false } } }
        }
        .presentationDetents([.medium, .large])
    }

    private var steps: some View {
        HStack(spacing: set.ids.count > 20 ? 1 : 4) {
            ForEach(set.ids.indices, id: \.self) { i in
                Capsule().fill(i == set.index ? Palette.accent : set.answers[i].chosen != nil ? Palette.accent.opacity(0.45) : Palette.edge).frame(height: 5)
            }
        }
        .accessibilityElement().accessibilityLabel("\(set.answered) of \(set.ids.count) answered")
    }

    private func option(_ i: Int, _ text: String, _ chosen: Bool) -> some View {
        HStack(spacing: 12) {
            Text(letter(i)).font(.footnote.bold()).foregroundStyle(chosen ? .white : Palette.muted).frame(width: 30, height: 30)
                .background(chosen ? Palette.accent : Palette.track, in: RoundedRectangle(cornerRadius: 9, style: .continuous))
            Text(text).multilineTextAlignment(.leading).frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.horizontal, 14).padding(.vertical, 11).frame(minHeight: 60)
        .background(chosen ? Palette.accentSoft : Palette.card, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(chosen ? Palette.accent : Palette.edge, lineWidth: 1.5))
    }

    private func sureness(_ name: String, _ value: Bool, _ on: Bool, _ tint: Color, _ soft: Color, _ ink: Color) -> some View {
        Button { model.edit(subject.id) { $0.answers[$0.index].sure = value } } label: {
            Text(name).font(.headline).frame(maxWidth: .infinity, minHeight: 48).foregroundStyle(on ? ink : Palette.muted)
                .background(on ? soft : Palette.card, in: RoundedRectangle(cornerRadius: 15, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 15, style: .continuous).strokeBorder(on ? tint : Palette.edge, lineWidth: 1.5))
        }
        .buttonStyle(PressStyle()).accessibilityAddTraits(on ? .isSelected : [])
    }
}

private struct ResultsView: View {
    let subject: Subject
    let set: CurrentSet
    @Environment(AppModel.self) private var model

    private struct Item: Identifiable {
        let question: Question, answer: Answer
        var id: String { question.id }
        var right: Bool { answer.chosen == question.answer }
    }

    var body: some View {
        let bank = subject.bank, progress = subject.progress, hue = Hue(bank.name)
        let byId = Dictionary(bank.questions.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
        let items = zip(set.ids, set.answers).compactMap { id, answer in byId[id].map { Item(question: $0, answer: answer) } }
        let score = Score(right: items.filter(\.right).count, total: items.count)
        let unsure = items.filter { $0.right && !$0.answer.sure }, review = items.filter { !$0.right } + unsure
        let overall = scoreOf(bank.questions, progress.attempts)
        let more = bank.questions.count > overall.total
        let retest = pickRetest(bank, progress.attempts, 1, model.now).count > 0
        Pages(side: more ? NextButton.side(subject, model) : SideAction(symbol: retest ? "arrow.counterclockwise" : "checkmark", label: retest ? "Retest my mistakes" : "Done") { finish(retest) }) {
            NoteView(text: model.message)
            NightPanel(hue: hue) {
                VStack(alignment: .leading, spacing: 8) {
                    Row {
                        Text("\(score.percent)%").heading(60)
                        Spacer(minLength: 0)
                        Bloom(total: items.count, marks: items.map(\.right), hue: hue).frame(width: 110, height: 110)
                    }
                    Text("\(score.right) of \(score.total) right").font(.title3.bold())
                    Text("\(score.total - score.right) wrong, \(unsure.count) right but unsure").font(.footnote).foregroundStyle(.white.opacity(0.7))
                    // A set like the exam can be big enough for a score of its own
                    if set.kind == .new, case .points(let points)? = examScore(bank, items.map { Attempt(id: $0.id, at: 0, chosen: 0, sure: true, right: $0.right) }) {
                        ExamScoreView(points: points)
                    }
                }
            }
            VStack(alignment: .leading, spacing: 13) {
                HStack { Text("Your score now"); Spacer(); Text("\(overall.percent)% of \(overall.total.formatted())") }.font(.headline)
                if set.kind == .retest { Text("A retest does not change your score.").font(.footnote).foregroundStyle(Palette.muted) }
                ForEach(bank.sections, id: \.name) { section in
                    let own = scoreOf(bank.questions.filter { $0.section == section.name }, progress.attempts)
                    if own.total > 0 {
                        VStack(alignment: .leading, spacing: 6) {
                            HStack { Text(section.name); Spacer(); Text("\(own.percent)%").bold() }.font(.subheadline)
                            Bar(percent: own.percent, tint: verdict(own, progress.settings.target).tint)
                        }
                        .accessibilityElement(children: .combine)
                    }
                }
            }
            .cardStyle()
        } right: {
            if review.isEmpty { NoteView(text: "Everything right and sure. Nothing to review.", ink: Palette.greenInk, soft: Palette.greenSoft) }
            else { Text("To review").font(.headline).accessibilityAddTraits(.isHeader) }
            ForEach(review) { item in
                let q = item.question
                VStack(alignment: .leading, spacing: 11) {
                    Text(q.text).font(.subheadline.weight(.semibold))
                    if !item.right, let chosen = item.answer.chosen {
                        NoteView(text: "You chose \(letter(chosen)). \(q.options[chosen])", ink: Palette.redInk, soft: Palette.redSoft)
                    }
                    NoteView(text: "Correct: \(letter(q.answer)). \(q.options[q.answer])", ink: Palette.greenInk, soft: Palette.greenSoft)
                    Text(q.explanation).font(.subheadline)
                    Text(q.unit).font(.footnote).foregroundStyle(Palette.muted)
                }
                .cardStyle().textSelection(.enabled)
            }
        } actions: {
            if more { NextButton(subject: subject) } else { Button(retest ? "Retest my mistakes" : "Done") { finish(retest) }.buttonStyle(.main) }
        }
        .page("Results")
        .toolbar { ToolbarItem(placement: .cancellationAction) { CloseButton() } }
    }

    private func finish(_ retest: Bool) { if retest { model.start(subject.id, .retest) } else { model.close() } }
}
