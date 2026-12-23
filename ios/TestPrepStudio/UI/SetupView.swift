import SwiftUI

/// The choices for the next set: how many, from where, and how they are mixed.
struct SetupView: View {
    let subject: Subject
    @Environment(AppModel.self) private var model
    @State private var size: Int
    @State private var mix: Mix
    @State private var ticked: Set<String>
    @State private var open: Set<String>

    init(subject: Subject) {
        self.subject = subject
        let settings = subject.progress.settings, all = Set(subject.bank.questions.map(\.topicKey)), known = all.intersection(settings.topics)
        _size = State(initialValue: settings.setSize)
        _mix = State(initialValue: settings.mix)
        _ticked = State(initialValue: known.isEmpty ? all : known)
        _open = State(initialValue: Set(subject.bank.sections.map(\.name)))
    }

    var body: some View {
        let bank = subject.bank, all = Set(bank.questions.map(\.topicKey))
        let unseen = unseenIn(bank, subject.progress.attempts, [])
        let left = Dictionary(unseen.map { ($0.topicKey, 1) }, uniquingKeysWith: +)
        let ready = min(size, ticked.reduce(0) { $0 + (left[$1] ?? 0) })
        let dropped = subject.progress.current?.answered ?? 0
        let label = ready > 0 ? "Start \(questions(ready))" : ticked.isEmpty ? "Choose a topic" : "No new questions left here"
        Pages(side: SideAction(symbol: "play.fill", label: label, enabled: ready > 0) { begin(all) }) {
            Text("Choose questions").heading(30).accessibilityAddTraits(.isHeader)
            VStack(alignment: .leading, spacing: 16) {
                Choices(label: "How many questions", value: $size, options: [5, 10, 20, 50, 100].map { ($0, "\($0)") })
                Choices(label: "Mix", value: $mix, options: [(.exam, "Like the exam"), (.equal, "Equal"), (.random, "Random")])
                Text(hint).font(.footnote).foregroundStyle(Palette.muted)
            }
            .cardStyle()
            if dropped > 0 {
                NoteView(text: "This replaces your unfinished set. Its \(dropped) answer\(dropped == 1 ? "" : "s") will not count.", ink: Palette.orangeInk, soft: Palette.orangeSoft)
            }
        } right: {
            HStack {
                Text("Topics").font(.headline).accessibilityAddTraits(.isHeader)
                Spacer()
                Button(ticked == all ? "Clear all" : "Select all") { ticked = ticked == all ? [] : all }.font(.subheadline.weight(.semibold)).frame(minHeight: 44)
            }
            VStack(spacing: 0) {
                ForEach(Array(bank.sections.enumerated()), id: \.element.name) { i, section in
                    if i > 0 { Divider() }
                    let inside = bank.questions.filter { $0.section == section.name }
                    let units = inside.map(\.unit).uniqued().sorted { $0.localizedStandardCompare($1) == .orderedAscending }
                    row(section.name, section.name, inside, left, 0, opens: true)
                    if open.contains(section.name) {
                        if units.count == 1 { topics(inside, left, 1) } else {
                            ForEach(units, id: \.self) { unit in
                                let inUnit = inside.filter { $0.unit == unit }, id = "\(section.name)\n\(unit)"
                                row(id, unit.replacingOccurrences(of: "Study Unit", with: "Unit"), inUnit, left, 1, opens: true)
                                if open.contains(id) { topics(inUnit, left, 2) }
                            }
                        }
                    }
                }
            }
            .cardStyle(padding: 14)
        } actions: {
            Button(label) { begin(all) }.buttonStyle(.main).disabled(ready == 0)
        }
        .page()
    }

    private var hint: String {
        switch mix {
        case .exam: "Bigger exam sections give more questions."
        case .equal: "The same number from each one you tick."
        case .random: "Any questions from what you tick."
        }
    }

    private func begin(_ all: Set<String>) {
        let topics = ticked == all ? [] : subject.bank.questions.map(\.topicKey).uniqued().filter(ticked.contains)
        guard model.change(subject.id, { $0.settings.setSize = size; $0.settings.mix = mix; $0.settings.topics = topics }) else { return }
        model.notice = ""
        model.start(subject.id, .new, replacing: true)
        // Closing the set goes back to the subject
        model.path = [.subject(subject.id)]
    }

    private func topics(_ inside: [Question], _ left: [String: Int], _ level: Int) -> some View {
        ForEach(inside.map(\.topic).uniqued(), id: \.self) { topic in
            row(topic, topic, inside.filter { $0.topic == topic }, left, level, opens: false)
        }
    }

    /// A tick for a section, unit or topic, which can open to show what is inside it.
    private func row(_ id: String, _ name: String, _ inside: [Question], _ left: [String: Int], _ level: Int, opens: Bool) -> some View {
        let keys = Set(inside.map(\.topicKey)), on = keys.intersection(ticked).count
        return HStack(spacing: 8) {
            Button { if on == keys.count { ticked.subtract(keys) } else { ticked.formUnion(keys) } } label: {
                HStack(spacing: 12) {
                    Image(systemName: on == 0 ? "square" : on == keys.count ? "checkmark.square.fill" : "minus.square.fill")
                        .font(.title3).foregroundStyle(on == 0 ? Palette.muted : Palette.accent)
                    VStack(alignment: .leading, spacing: 1) {
                        Text(name).font(level == 0 ? .subheadline.weight(.bold) : .subheadline).multilineTextAlignment(.leading)
                        Text("\(keys.reduce(0) { $0 + (left[$1] ?? 0) }.formatted()) left").font(.caption).foregroundStyle(Palette.muted)
                    }
                    Spacer(minLength: 0)
                }
                .frame(minHeight: 52).contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityValue(on == 0 ? "Not ticked" : on == keys.count ? "Ticked" : "Partly ticked")
            if opens {
                let shown = open.contains(id)
                Button { withAnimation(.snappy) { if shown { open.remove(id) } else { open.insert(id) } } } label: {
                    Image(systemName: "chevron.down").font(.caption.weight(.bold)).foregroundStyle(Palette.muted)
                        .rotationEffect(.degrees(shown ? 180 : 0)).frame(width: 44, height: 44).contentShape(Rectangle())
                }
                .buttonStyle(.plain).accessibilityLabel("\(shown ? "Hide" : "Show") what is in \(name)")
            }
        }
        .padding(.leading, CGFloat(level) * 18)
    }
}
