import SwiftUI

extension View {
    /// A block: the flat, ink-outlined card a group of content sits in, cream unless it is the score
    /// or needs attention. Callers add their own padding.
    func block(_ fill: Color = Theme.paper) -> some View {
        let shape = RoundedRectangle(cornerRadius: Theme.Radius.block, style: .continuous)
        return background(fill, in: shape)
            .overlay(shape.strokeBorder(Color.primary).allowsHitTesting(false))
            .transition(.offset(y: 10).combined(with: .opacity))
    }

    /// macOS draws text-field placeholders in a grey below WCAG AA and ignores styling them,
    /// so the hint is drawn in `Theme.muted` over an empty field instead.
    func placeholder(_ text: String, when isEmpty: Bool) -> some View {
        overlay(alignment: .leading) {
            if isEmpty {
                Text(text).foregroundStyle(Theme.muted).lineLimit(1)
                    .padding(.leading, 6).allowsHitTesting(false).accessibilityHidden(true)
            }
        }
    }

    /// Animates layout changes keyed on `value`, or not at all when Reduce Motion is on.
    func motion<V: Equatable>(_ value: V) -> some View {
        modifier(MotionModifier(value: value))
    }
}

private struct MotionModifier<V: Equatable>: ViewModifier {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let value: V

    func body(content: Content) -> some View {
        content.animation(reduceMotion ? nil : Theme.motion, value: value)
    }
}

/// Every button is a small rounded rectangle: outlined, filled with the orange accent for the one
/// primary action of its area, or filled solid for a toggle that is on. It tints on hover, dips on
/// press and cross-fades between kinds; none of that moves under Reduce Motion.
struct KitButtonStyle: ButtonStyle {
    enum Kind { case outline, prominent, on }
    var kind = Kind.outline

    func makeBody(configuration: Configuration) -> some View {
        Face(configuration: configuration, kind: kind)
    }

    private struct Face: View {
        let configuration: Configuration
        let kind: Kind
        @Environment(\.isEnabled) private var isEnabled
        @Environment(\.controlSize) private var size
        @Environment(\.accessibilityReduceMotion) private var reduceMotion
        @State private var hovering = false

        var body: some View {
            let shape = RoundedRectangle(cornerRadius: Theme.Radius.control, style: .continuous)
            let lit = hovering && isEnabled
            configuration.label
                .font(Theme.Typo.button)
                .lineLimit(1)
                .padding(.horizontal, size == .small ? 8 : size == .large ? 16 : 12)
                .padding(.vertical, size == .small ? 3 : size == .large ? 9 : 6)
                .foregroundStyle(kind == .prominent ? Theme.ink : kind == .on ? Theme.paper : Color.primary)
                .background {
                    // Always the same two layers, so a change of kind or hover animates as colour.
                    shape.fill(kind == .prominent ? Theme.accent : Color.primary.opacity(kind == .on ? 1 : lit ? 0.12 : 0))
                    shape.strokeBorder(kind == .prominent ? Theme.accent : Color.primary)
                }
                .brightness(kind != .outline && lit ? (kind == .prominent ? 0.06 : -0.08) : 0)
                .contentShape(shape)
                .opacity(isEnabled ? 1 : 0.4)
                .scaleEffect(configuration.isPressed && !reduceMotion ? 0.96 : 1)
                .onHover { hovering = $0 }
                .animation(reduceMotion ? nil : .snappy(duration: 0.18), value: lit)
                .animation(reduceMotion ? nil : .snappy(duration: 0.18), value: configuration.isPressed)
                .animation(reduceMotion ? nil : .snappy(duration: 0.18), value: kind)
        }
    }
}

extension ButtonStyle where Self == KitButtonStyle {
    static var kit: KitButtonStyle { KitButtonStyle() }
    static var kitProminent: KitButtonStyle { KitButtonStyle(kind: .prominent) }
}

/// A toggle drawn as a kit button: outlined when off, solid when on.
struct KitToggleStyle: ToggleStyle {
    func makeBody(configuration: Configuration) -> some View {
        Button { configuration.isOn.toggle() } label: { configuration.label }
            .buttonStyle(KitButtonStyle(kind: configuration.isOn ? .on : .outline))
            .accessibilityAddTraits(configuration.isOn ? .isSelected : [])
    }
}

extension ToggleStyle where Self == KitToggleStyle {
    static var kit: KitToggleStyle { KitToggleStyle() }
}

/// The slider track every slider and the score share: a hairline, a thick filled part and a round
/// paper knob. `mark` leaves a tick at another position (the score before improving).
struct SliderTrack: View {
    let fraction: CGFloat
    var mark: CGFloat? = nil
    var dimmed = false
    var grabbed = false

    var body: some View {
        GeometryReader { geo in
            let knob: CGFloat = 14, travel = geo.size.width - knob, y = geo.size.height / 2
            let x = knob / 2 + travel * fraction
            ZStack(alignment: .leading) {
                Rectangle().fill(Color.primary.opacity(0.4)).frame(height: 1)
                Capsule().fill(Color.primary).frame(width: x, height: 3).opacity(dimmed ? 0.45 : 1)
                if let mark {
                    Rectangle().fill(Color.primary).frame(width: 1.5, height: 12)
                        .position(x: knob / 2 + travel * mark, y: y)
                }
                Circle().fill(Theme.paper).overlay(Circle().strokeBorder(Color.primary, lineWidth: 1.5))
                    .frame(width: knob, height: knob)
                    .scaleEffect(grabbed ? 1.25 : 1)
                    .position(x: x, y: y)
            }
        }
        .frame(height: 18)
    }
}

/// A slider in the kit's look. Drag anywhere on the track, or focus it and use the arrow keys.
/// VoiceOver sees a standard slider.
struct KitSlider: View {
    @Binding var value: Double
    var range: ClosedRange<Double> = 0...1
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var dragging = false

    var body: some View {
        GeometryReader { geo in
            SliderTrack(fraction: Self.fraction(of: value, in: range), grabbed: dragging)
                .contentShape(Rectangle())
                .gesture(DragGesture(minimumDistance: 0)
                    .onChanged { dragging = true; value = Self.value(at: $0.location.x, width: geo.size.width, in: range) }
                    .onEnded { _ in dragging = false })
        }
        .frame(height: 18)
        .focusable()
        .onMoveCommand { direction in
            let step = (range.upperBound - range.lowerBound) / 20
            if direction == .left { value = max(range.lowerBound, value - step) }
            if direction == .right { value = min(range.upperBound, value + step) }
        }
        .animation(reduceMotion ? nil : .snappy(duration: 0.18), value: dragging)
        .accessibilityRepresentation { Slider(value: $value, in: range) }
    }
}

/// A dotted hairline that fills the available width.
struct DottedRule: View {
    var body: some View {
        Line().stroke(Color.primary, style: StrokeStyle(lineWidth: 1, dash: [1, 3]))
            .frame(height: 1)
            .accessibilityHidden(true)
    }

    private struct Line: Shape {
        func path(in rect: CGRect) -> Path {
            Path { $0.move(to: CGPoint(x: rect.minX, y: rect.midY)); $0.addLine(to: CGPoint(x: rect.maxX, y: rect.midY)) }
        }
    }
}

/// A section title: a diamond, a mono label and a dotted rule running to the trailing edge.
struct SectionHeader: View {
    let title: String

    init(_ title: String) { self.title = title }

    var body: some View {
        HStack(spacing: Theme.Space.tight) {
            Image(systemName: "diamond").font(.system(size: 8, weight: .medium)).accessibilityHidden(true)
            Text(title).font(Theme.Typo.label).lineLimit(1).fixedSize()
            DottedRule()
        }
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isHeader)
    }
}

/// A settings page: sections stacked on the ground, scrolling.
struct KitForm<Content: View>: View {
    @ViewBuilder let content: Content

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Theme.Space.base) { content }.padding(Theme.Space.pane)
        }
        .background(Theme.ground)
    }
}

/// One group of settings: a section header over its rows in a block, with an optional footnote
/// under a dotted rule.
struct KitSection<Content: View>: View {
    let title: String
    var footer: String?
    @ViewBuilder let content: Content

    init(_ title: String, footer: String? = nil, @ViewBuilder content: () -> Content) {
        self.title = title
        self.footer = footer
        self.content = content()
    }

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.Space.base) {
            SectionHeader(title)
            content
            if let footer {
                DottedRule()
                Text(footer).font(.caption).foregroundStyle(Theme.muted).fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(Theme.Space.pane)
        .frame(maxWidth: .infinity, alignment: .leading)
        .block()
    }
}

/// A row: muted label on the left, its value or control on the right.
struct OptionRow<Content: View>: View {
    let label: String
    @ViewBuilder let content: Content

    var body: some View {
        HStack(alignment: .firstTextBaseline) {
            Text(label).foregroundStyle(Theme.muted)
            Spacer(minLength: Theme.Space.base)
            content
        }
    }
}

/// Hone's wordmark: the orange diamond beside the name.
struct BrandMark: View {
    var body: some View {
        HStack(spacing: 7) {
            Rectangle().fill(Theme.accent).frame(width: 7, height: 7).rotationEffect(.degrees(45))
            Text("Hone").font(Theme.Typo.headline)
        }
    }
}

/// A removable context item: a file, a vault note or the app the user came from.
struct ContextChip: View {
    let title: String
    let icon: String
    let onRemove: () -> Void

    var body: some View {
        HStack(spacing: 4) {
            Image(systemName: icon)
            Text(title).lineLimit(1).truncationMode(.middle)
            Button(action: onRemove) { Image(systemName: "xmark.circle.fill") }
                .buttonStyle(.borderless)
                .foregroundStyle(Color.primary)
                .accessibilityLabel("Remove \(title)")
        }
        .font(.caption)
        .padding(.horizontal, Theme.Space.tight).padding(.vertical, 3)
        .frame(maxWidth: 280, alignment: .leading)
        .overlay(RoundedRectangle(cornerRadius: Theme.Radius.control, style: .continuous).strokeBorder(Color.primary))
        .help(title)
    }
}

/// Hone's signature: the prompt score as an orange block with a serif number beside nested rings
/// that share a base point, over a slider track. The outer ring is 100; the solid inner ring is the
/// score. While the model works the "before" ring and track wait dimmed; when the "after" score lands,
/// ring and knob sweep to it and the "before" position stays behind as a dashed ring and a tick.
struct ScoreMeter: View {
    let before: Int?
    let after: Int?
    var isRunning = false
    var compact = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private func fraction(_ v: Int?) -> CGFloat { CGFloat(min(max(v ?? 0, 0), 100)) / 100 }

    private var delta: String? {
        guard let b = before else { return nil }
        guard let a = after else { return "from \(b)" }
        return "from \(b), \(a >= b ? "+" : "−")\(abs(a - b))"
    }

    var body: some View {
        VStack(spacing: Theme.Space.tight) {
          HStack(alignment: .center, spacing: Theme.Space.base) {
            if compact {
                SectionHeader("Score")
                if isRunning { ProgressView().controlSize(.small) }
                deltaText
                value
            } else {
                VStack(alignment: .leading, spacing: Theme.Space.hair) {
                    HStack(spacing: Theme.Space.tight) {
                        SectionHeader("Score")
                        if isRunning { ProgressView().controlSize(.small) }
                    }
                    value
                    deltaText
                }
            }
            rings.frame(width: compact ? 30 : 92, height: compact ? 30 : 92)
          }
          if !compact {
              SliderTrack(fraction: fraction(after ?? before), mark: after == nil ? nil : before.map { fraction($0) },
                          dimmed: after == nil)
          }
        }
        .padding(compact ? Theme.Space.base : Theme.Space.pane)
        .block(Theme.accent)
        .animation(reduceMotion ? nil : .smooth(duration: 0.7), value: after)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Prompt score")
        .accessibilityValue(after.map { a in "\(a) out of 100" + (before.map { ", up from \($0)" } ?? "") }
                            ?? before.map { "\($0) out of 100 before improving" } ?? "Pending")
    }

    private var value: some View {
        Text(after.map(String.init) ?? "–")
            .font(compact ? Theme.Typo.title : Theme.Typo.display)
            .contentTransition(.numericText())
    }

    @ViewBuilder private var deltaText: some View {
        if let d = delta { Text(d).font(Theme.Typo.callout.monospacedDigit()) }
    }

    private var rings: some View {
        GeometryReader { geo in
            let d = min(geo.size.width, geo.size.height)
            ZStack(alignment: .bottom) {
                Circle().strokeBorder(Color.primary, lineWidth: 1)
                if let b = before {
                    Circle().strokeBorder(Color.primary, style: StrokeStyle(lineWidth: 1, dash: after == nil ? [] : [2, 3]))
                        .frame(width: d * fraction(b), height: d * fraction(b))
                        .opacity(after == nil ? 0.45 : 1)
                }
                if let a = after {
                    Circle().fill(Color.primary.opacity(0.12))
                        .overlay(Circle().strokeBorder(Color.primary, lineWidth: 1.5))
                        .frame(width: d * fraction(a), height: d * fraction(a))
                }
            }
            .frame(width: d, height: d)
        }
    }
}

#if DEBUG
/// The kit catalog: every component, on the ground and on a block. `PreviewProvider` instead of
/// `#Preview` so a Command Line Tools build (no Xcode macro plugins) still compiles.
struct KitCatalog_Previews: PreviewProvider {
    static var previews: some View {
        VStack(alignment: .leading, spacing: Theme.Space.base) {
            BrandMark()
            HStack {
                Button("Button") {}.buttonStyle(.kit)
                Button("Primary") {}.buttonStyle(.kitProminent)
                Toggle("Toggle", isOn: .constant(true)).toggleStyle(.kit)
                ContextChip(title: "notes.md", icon: "doc.text") {}
            }
            VStack(alignment: .leading, spacing: Theme.Space.base) {
                SectionHeader("Section")
                OptionRow(label: "Label") { Text("Value") }
                TextField("", text: .constant("")).textFieldStyle(.roundedBorder)
                    .placeholder("Drawn placeholder", when: true)
                HStack {
                    Button("Button") {}.buttonStyle(.kit)
                    Button("Primary") {}.buttonStyle(.kitProminent)
                    Toggle("Toggle", isOn: .constant(true)).toggleStyle(.kit)
                    ContextChip(title: "notes.md", icon: "doc.text") {}
                }
            }
            .padding(Theme.Space.pane)
            .block()
            SectionHeader("Attention").padding(Theme.Space.pane).block(Theme.highlight)
            DottedRule()
            ScoreMeter(before: nil, after: nil)
            ScoreMeter(before: 12, after: nil, isRunning: true)
            ScoreMeter(before: 12, after: 80)
            ScoreMeter(before: 12, after: 80, compact: true)
            KitSlider(value: .constant(0.4))
        }
        .padding(Theme.Space.pane)
        .frame(width: 420)
        .background(Theme.ground)
        .preferredColorScheme(.light)
    }
}
#endif
