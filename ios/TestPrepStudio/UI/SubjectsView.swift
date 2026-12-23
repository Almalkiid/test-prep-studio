import SwiftUI

/// The first page: this week, the subject in use as a big card, and the others in a list.
struct SubjectsView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.book) private var book

    var body: some View {
        let order = homeOrder(model.subjects, last: model.last)
        if let lead = order.first {
            let others = Array(order.dropFirst())
            Pages {
                Text(greeting).heading(28).accessibilityAddTraits(.isHeader)
                NoteView(text: model.message)
                WeekStrip(attempts: model.subjects.flatMap(\.progress.attempts), goal: lead.progress.settings.dailyGoal)
                LeadCard(subject: lead)
            } right: {
                if others.isEmpty {
                    Button { add() } label: { Label("New subject", systemImage: "plus") }.buttonStyle(.soft)
                } else {
                    if book { Text("Other subjects").font(.headline).accessibilityAddTraits(.isHeader) }
                    VStack(spacing: 0) {
                        ForEach(Array(others.enumerated()), id: \.element.id) { i, subject in
                            if i > 0 { Divider() }
                            Button { model.notice = ""; model.path.append(.subject(subject.id)) } label: { SubjectRow(subject: subject) }.buttonStyle(.plain)
                        }
                    }
                    .cardStyle(padding: 0)
                }
            } actions: { }
            .page()
            .toolbar {
                if scoreOf(lead.bank.questions, lead.progress.attempts).total < lead.bank.questions.count {
                    Button { model.notice = ""; model.path.append(.setup(lead.id)) } label: { Label("Choose questions", systemImage: "slider.horizontal.3") }
                }
                if !others.isEmpty { Button { add() } label: { Label("New subject", systemImage: "plus") } }
            }
        } else { AddView() }
    }

    private func add() { model.notice = ""; model.path.append(.add) }

    private var greeting: String {
        let hour = Calendar.current.component(.hour, from: Date(timeIntervalSince1970: Double(model.now) / 1000))
        return "Good \(hour < 12 ? "morning" : hour < 18 ? "afternoon" : "evening")"
    }
}

/// A tick for each day with an answer, and today's answers against the goal.
private struct WeekStrip: View {
    let attempts: [Attempt]
    let goal: Int
    @Environment(AppModel.self) private var model
    @Environment(\.dynamicTypeSize) private var type

    var body: some View {
        let today = answeredToday(attempts, model.now)
        let week = weekOf(attempts, model.now, firstWeekday: Calendar.current.firstWeekday)
        let practised = week.filter(\.practised).map { Calendar.current.standaloneWeekdaySymbols[$0.weekday - 1] }
        HStack(alignment: .bottom, spacing: 7) {
            if !type.isAccessibilitySize {
                ForEach(week, id: \.weekday) { day in
                    VStack(spacing: 3) {
                        Text(Calendar.current.veryShortStandaloneWeekdaySymbols[day.weekday - 1]).font(.caption2).foregroundStyle(Palette.muted)
                        Circle().fill(day.practised ? Palette.accent : Palette.track)
                            .overlay { if day.practised { Image(systemName: "checkmark").font(.system(size: 12, weight: .bold)).foregroundStyle(.white) } }
                            .overlay { if day.isToday { Circle().inset(by: -2.5).strokeBorder(Palette.accent, lineWidth: 1.5) } }
                            .frame(width: 28, height: 28)
                    }
                }
                Spacer(minLength: 0)
            }
            VStack(alignment: type.isAccessibilitySize ? .leading : .trailing, spacing: 0) {
                Text("\(today.formatted()) of \(goal.formatted())").font(.subheadline.bold()).monospacedDigit()
                Text("today").font(.caption).foregroundStyle(Palette.muted)
            }
            .fixedSize()
        }
        .padding(.bottom, 2)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(today) of \(goal) today. Practised this week: \(practised.isEmpty ? "not yet" : practised.formatted())")
    }
}

/// The subject in use: where it stands, and its next questions in one tap.
private struct LeadCard: View {
    let subject: Subject
    @Environment(AppModel.self) private var model
    @Environment(\.book) private var book
    @Environment(\.foldX) private var foldX
    @Environment(\.dynamicTypeSize) private var type

    var body: some View {
        let bank = subject.bank, attempts = subject.progress.attempts, hue = Hue(bank.name)
        let score = scoreOf(bank.questions, attempts)
        NightPanel(hue: hue) {
            VStack(alignment: .leading, spacing: 14) {
                Button { model.notice = ""; model.path.append(.subject(subject.id)) } label: {
                    VStack(alignment: .leading, spacing: 12) {
                        HStack(alignment: .top, spacing: 10) {
                            VStack(alignment: .leading, spacing: 8) {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(attempts.isEmpty ? "Start here" : score.total == bank.questions.count ? "Bank finished" : "Keep going").topicLine()
                                    Text(bank.name).heading(book ? 30 : 24).multilineTextAlignment(.leading)
                                }
                                if !book { standing(bank, score) }
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                            if !type.isAccessibilitySize {
                                Bloom(total: bank.questions.count, marks: marksOf(bank.questions, attempts), hue: hue).frame(width: book ? min(210, (foldX - 88) * 0.55) : 106) // Leaves room for the name on a small screen
                            }
                        }
                        if book { standing(bank, score) }
                        scale(bank, score)
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(PressStyle())
                .accessibilityElement(children: .combine)
                actions(left: bank.questions.count - score.total)
            }
        }
        .overlay(RoundedRectangle(cornerRadius: 28, style: .continuous).strokeBorder(Color(light: 0x0a0e1a, dark: 0x323640), lineWidth: 1))
    }

    /// The number that matters most for this subject, and what it is.
    private func standing(_ bank: Bank, _ score: Score) -> some View {
        let (value, name) = switch examScore(bank, subject.progress.attempts) {
        case .points(let points)?: ("\(points)", "estimated\nexam score")
        case .more?: (score.total.formatted(), "of \(bank.questions.count.formatted())\nanswered")
        case nil: score.total == 0 ? (bank.questions.count.formatted(), "questions") : ("\(score.percent)%", "right of\n\(score.total.formatted()) answered")
        }
        return Row(spacing: 9) {
            Text(value).heading(book ? 52 : 38).lineLimit(1).minimumScaleFactor(0.6)
            Text(name).font(.caption).foregroundStyle(.white.opacity(0.75)).multilineTextAlignment(.leading)
        }
    }

    @ViewBuilder private func scale(_ bank: Bank, _ score: Score) -> some View {
        switch examScore(bank, subject.progress.attempts) {
        case .points(let points)?: ExamScale(points: points)
        case .more?:
            Bar(percent: score.total * 100 / max(bank.questions.count, 1), tint: .white)
            Text("Answer 10 in every section to see your exam score.").font(.caption).foregroundStyle(.white.opacity(0.7)).multilineTextAlignment(.leading)
        case nil: Bar(percent: score.total * 100 / max(bank.questions.count, 1), tint: .white)
        }
    }

    @ViewBuilder private func actions(left: Int) -> some View {
        if let open = subject.progress.current, open.answered > 0 {
            Button("Continue, \(open.answered) of \(open.ids.count) answered") { model.play = Play(id: subject.id) }.buttonStyle(.main)
        } else {
            // As many as the set will have. The subject's page says how many are waiting
            let mistakes = pickRetest(subject.bank, subject.progress.attempts, subject.progress.settings.setSize, model.now).count
            let layout = type.isAccessibilitySize ? AnyLayout(VStackLayout(spacing: 9)) : AnyLayout(HStackLayout(alignment: .top, spacing: 9))
            layout {
                if left > 0 { NextButton(subject: subject) }
                if mistakes > 0 {
                    Button { model.start(subject.id, .retest) } label: {
                        Text("Retest \(mistakes.formatted())").font(.headline).foregroundStyle(Palette.orangeInk)
                            .padding(.horizontal, 14).frame(maxWidth: left > 0 && !type.isAccessibilitySize ? nil : .infinity, minHeight: 54)
                            .background(.white.opacity(0.12), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
                    }
                    .buttonStyle(PressStyle())
                    .accessibilityLabel("Retest \(mistakes) mistake\(mistakes == 1 ? "" : "s")")
                }
            }
        }
    }
}

/// Where a score is between 250 and 750, with a line at the pass mark.
private struct ExamScale: View {
    let points: Int
    @Environment(\.dynamicTypeSize) private var type
    private static let pass = 0.7 // 600, between 250 and 750

    var body: some View {
        VStack(spacing: 6) {
            Bar(percent: (points - 250) / 5, tint: .white)
                .overlay { GeometryReader { geo in Capsule().fill(Palette.green).frame(width: 3, height: 17).position(x: geo.size.width * Self.pass, y: geo.size.height / 2) } }
            if !type.isAccessibilitySize {
                HStack { Text("250"); Spacer(); Text("750") }
                    .foregroundStyle(.white.opacity(0.65))
                    .overlay { GeometryReader { geo in Text("Pass 600").fontWeight(.semibold).foregroundStyle(Palette.greenInk).fixedSize().position(x: geo.size.width * Self.pass, y: geo.size.height / 2) } }
                    .font(.caption2)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(points >= 600 ? "Pass" : "Below the pass mark"). 600 of 750 passes")
    }
}

private struct SubjectRow: View {
    let subject: Subject

    var body: some View {
        let score = scoreOf(subject.bank.questions, subject.progress.attempts), count = subject.bank.questions.count
        Row {
            PartBadge(name: subject.bank.name, done: Double(score.total) / Double(max(count, 1)))
            VStack(alignment: .leading, spacing: 1) {
                Text(subject.bank.name).font(.subheadline.weight(.semibold)).multilineTextAlignment(.leading)
                Text(score.total == 0 ? questions(count) : "\(score.total.formatted()) of \(count.formatted()) done").font(.footnote).foregroundStyle(Palette.muted)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            if score.total == 0 { Text("New").font(.footnote).foregroundStyle(Palette.muted) }
            else { Text("\(score.percent)%").font(.callout.bold()).accessibilityLabel("\(score.percent)% right") }
            RowArrow()
        }
        .padding(.horizontal, 14).padding(.vertical, 9).contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }
}

/// The exam part, or the first letter, in a ring that fills as the bank is done.
private struct PartBadge: View {
    let name: String
    let done: Double

    var body: some View {
        let hue = Hue(name)
        Text(examPart(name).map(String.init) ?? String(name.prefix(1)).uppercased())
            .font(.system(size: 16, weight: .bold)).foregroundStyle(hue.ink)
            .frame(width: 38, height: 38)
            .background(hue.two.opacity(0.14), in: Circle())
            .overlay(Circle().inset(by: 1.5).stroke(Palette.track, lineWidth: 3))
            .overlay(Circle().inset(by: 1.5).trim(from: 0, to: done).stroke(hue.two, style: StrokeStyle(lineWidth: 3, lineCap: .round)).rotationEffect(.degrees(-90)))
            .accessibilityHidden(true)
    }
}
