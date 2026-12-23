import SwiftUI

/// Every dot is a question. Answered ones light up from the centre, in the order they were answered. A miss is a cross,
/// so it does not rely on colour.
struct Bloom: View {
    let total: Int
    let marks: [Bool]
    let hue: Hue
    @Environment(\.accessibilityReduceMotion) private var still
    @State private var shown = false

    var body: some View {
        Canvas { ctx, size in
            let gap = 94 / sqrt(Double(max(total, 1)))
            let wide = min(gap, gap * 0.6 + 2) * 1.2
            let outer = gap * sqrt(Double(max(total, 1)) - 0.5) + wide // The outermost dot with its glow
            let scale = min(size.width, size.height) / (outer * 2)
            let dot = wide * scale
            let middle = CGPoint(x: size.width / 2, y: size.height / 2)
            for i in 0..<total {
                let far = gap * sqrt(Double(i) + 0.5) * scale
                let turn = Double(i) * 2.399963 // The golden angle, which spaces the dots evenly
                let rect = CGRect(x: middle.x + far * cos(turn) - dot / 2, y: middle.y + far * sin(turn) - dot / 2, width: dot, height: dot)
                switch i < marks.count ? marks[i] : nil {
                case true?:
                    ctx.fill(Path(ellipseIn: rect.insetBy(dx: -dot * 0.5, dy: -dot * 0.5)), with: .color(hue.lit.opacity(0.16)))
                    ctx.fill(Path(ellipseIn: rect), with: .color(hue.lit))
                case false?:
                    let arm = rect.insetBy(dx: dot * 0.18, dy: dot * 0.18)
                    var cross = Path()
                    cross.move(to: arm.origin); cross.addLine(to: CGPoint(x: arm.maxX, y: arm.maxY))
                    cross.move(to: CGPoint(x: arm.maxX, y: arm.minY)); cross.addLine(to: CGPoint(x: arm.minX, y: arm.maxY))
                    ctx.stroke(cross, with: .color(Palette.miss), style: StrokeStyle(lineWidth: dot * 0.26, lineCap: .round))
                case nil:
                    ctx.fill(Path(ellipseIn: rect.insetBy(dx: dot * 0.08, dy: dot * 0.08)), with: .radialGradient(
                        Gradient(colors: [hue.one, hue.two]), center: middle, startRadius: 0, endRadius: 100 * scale))
                }
            }
        }
        .aspectRatio(1, contentMode: .fit)
        .rotationEffect(.degrees(shown || still ? 0 : -40))
        .scaleEffect(shown || still ? 1 : 0.8)
        .opacity(shown ? 1 : 0)
        .onAppear { withAnimation(.spring(duration: 1)) { shown = true } }
        .accessibilityHidden(true)
    }
}

/// The dark panel behind a subject.
struct NightPanel<Content: View>: View {
    let hue: Hue
    @ViewBuilder var content: Content

    var body: some View {
        content
            .padding(20)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background {
                Palette.night.overlay(RadialGradient(colors: [hue.two.opacity(0.34), .clear], center: UnitPoint(x: 0.7, y: 0), startRadius: 0, endRadius: 320))
            }
            .clipShape(RoundedRectangle(cornerRadius: 28, style: .continuous))
            .foregroundStyle(.white)
            .environment(\.colorScheme, .dark)
    }
}

extension Verdict {
    var tint: Color { switch self { case .ready: Palette.green; case .almost: Palette.accent; case .notYet: Palette.orange; case .few: Palette.muted } }
    var soft: Color { switch self { case .ready: Palette.greenSoft; case .almost: Palette.accentSoft; case .notYet: Palette.orangeSoft; case .few: Palette.track } }
    var ink: Color { switch self { case .ready: Palette.greenInk; case .almost: Palette.accentInk; case .notYet: Palette.orangeInk; case .few: Palette.muted } }
}

struct VerdictPill: View {
    let verdict: Verdict
    var body: some View {
        Text(verdict.rawValue).font(.caption.weight(.semibold)).foregroundStyle(verdict.ink)
            .padding(.horizontal, 10).padding(.vertical, 5).background(verdict.soft, in: Capsule()).fixedSize()
    }
}

struct Bar: View {
    let percent: Int
    let tint: Color
    var body: some View {
        GeometryReader { geo in
            Capsule().fill(Palette.track).overlay(alignment: .leading) {
                Capsule().fill(tint).frame(width: geo.size.width * Double(percent) / 100)
            }
        }
        .frame(height: 7).accessibilityHidden(true)
    }
}

/// A line about what just happened. Nothing when there is nothing to say.
struct NoteView: View {
    let text: String
    var ink = Palette.text
    var soft = Palette.track
    var body: some View {
        if !text.isEmpty {
            Text(text).font(.subheadline).foregroundStyle(ink)
                .padding(.horizontal, 14).padding(.vertical, 11).frame(maxWidth: .infinity, alignment: .leading)
                .background(soft, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        }
    }
}

struct ExamScoreView: View {
    let points: Int
    var body: some View {
        Row(spacing: 14) {
            Text("\(points)").heading(44)
            Text("Estimated exam score\n\(points >= 600 ? "Pass" : "Below the pass mark"). 600 of 750 passes").font(.footnote).foregroundStyle(.white.opacity(0.75))
        }
        .accessibilityElement(children: .combine)
    }
}

/// One choice out of a few, as buttons in a line.
struct Choices<T: Hashable>: View {
    let label: String
    @Binding var value: T
    let options: [(T, String)]
    @Environment(\.dynamicTypeSize) private var type

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(label).font(.headline)
            let layout = type.isAccessibilitySize ? AnyLayout(VStackLayout(spacing: 4)) : AnyLayout(HStackLayout(spacing: 4))
            layout {
                ForEach(options, id: \.0) { option, name in
                    Button { value = option } label: {
                        Text(name).font(.subheadline.weight(.semibold)).lineLimit(1).minimumScaleFactor(0.7)
                            .frame(maxWidth: .infinity, minHeight: 44)
                            .foregroundStyle(option == value ? Palette.mainInk : Palette.muted)
                            .background(option == value ? Palette.main : .clear, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("\(label): \(name)")
                    .accessibilityAddTraits(option == value ? .isSelected : [])
                }
            }
            .padding(4).background(Palette.track, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        }
    }
}
