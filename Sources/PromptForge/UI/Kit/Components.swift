import AppKit
import SwiftUI

/// The window ground: whatever is behind the window, blurred, under the dusk gradient.
/// macOS makes the blur opaque when Reduce Transparency is on.
struct GlassGround: View {
    var body: some View {
        ZStack {
            Blur()
            LinearGradient(gradient: Theme.sky, startPoint: .topLeading, endPoint: .bottomTrailing).opacity(0.55)
        }
        .ignoresSafeArea()
    }

    private struct Blur: NSViewRepresentable {
        func makeNSView(context: Context) -> NSVisualEffectView {
            let view = NSVisualEffectView()
            view.material = .hudWindow
            view.blendingMode = .behindWindow
            view.state = .active
            return view
        }

        func updateNSView(_ view: NSVisualEffectView, context: Context) {}
    }
}

extension View {
    /// A block: the frosted card a group of content sits in, with a faint light edge. `tint` washes
    /// it with a colour (yellow for attention). Callers add their own padding.
    func block(_ tint: Color? = nil) -> some View {
        let shape = RoundedRectangle(cornerRadius: Theme.Radius.block, style: .continuous)
        return background {
            shape.fill(.ultraThinMaterial)
            if let tint { shape.fill(tint.opacity(0.22)) }
        }
        .overlay(shape.strokeBorder(Theme.line(0.14)).allowsHitTesting(false))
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

/// Every button is a rounded glass chip: a faint fill and edge, the orange accent for the one
/// primary action of its area, or solid white for a toggle that is on. It brightens on hover, dips on
/// press and cross-fades between kinds; none of that moves under Reduce Motion.
struct KitButtonStyle: ButtonStyle {
    enum Kind { case glass, prominent, on }
    var kind = Kind.glass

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
                .foregroundStyle(kind == .glass ? Color.primary : Theme.ink)
                .background {
                    // Always the same two layers, so a change of kind or hover animates as colour.
                    shape.fill(kind == .prominent ? Theme.accent : Color.white.opacity(kind == .on ? 0.92 : lit ? 0.22 : 0.1))
                    shape.strokeBorder(Theme.line(0.18)).opacity(kind == .glass ? 1 : 0)
                }
                .brightness(kind != .glass && lit ? 0.06 : 0)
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

/// A toggle drawn as a kit button: glass when off, solid when on.
struct KitToggleStyle: ToggleStyle {
    func makeBody(configuration: Configuration) -> some View {
        Button { configuration.isOn.toggle() } label: { configuration.label }
            .buttonStyle(KitButtonStyle(kind: configuration.isOn ? .on : .glass))
            .accessibilityAddTraits(configuration.isOn ? .isSelected : [])
    }
}

extension ToggleStyle where Self == KitToggleStyle {
    static var kit: KitToggleStyle { KitToggleStyle() }
}

/// The track every slider and the score share: a dim capsule, a heat-gradient part up to the value
/// (coloured by position) and a white dot. `mark` leaves a tick at another position (the score before
/// improving).
struct SliderTrack: View {
    let fraction: CGFloat
    var mark: CGFloat? = nil
    var dimmed = false
    var grabbed = false

    var body: some View {
        GeometryReader { geo in
            let knob: CGFloat = 12, travel = geo.size.width - knob, y = geo.size.height / 2
            let x = knob / 2 + travel * fraction
            ZStack(alignment: .leading) {
                Capsule().fill(Theme.line(0.16, .primary)).frame(height: 6)
                LinearGradient(gradient: Theme.heat, startPoint: .leading, endPoint: .trailing)
                    .mask(alignment: .leading) { Rectangle().frame(width: x) }
                    .frame(height: 6)
                    .clipShape(Capsule())
                    .opacity(dimmed ? 0.45 : 1)
                if let mark {
                    Capsule().fill(Color.white).frame(width: 2, height: 12)
                        .position(x: knob / 2 + travel * mark, y: y)
                }
                Circle().fill(Color.white).overlay(Circle().strokeBorder(Color.black.opacity(0.35), lineWidth: 2))
                    .frame(width: knob, height: knob)
                    .shadow(color: .black.opacity(0.3), radius: 2, y: 1)
                    .scaleEffect(grabbed ? 1.25 : 1)
                    .position(x: x, y: y)
            }
        }
        .frame(height: 18)
    }
}

/// A slider in the kit's look. Drag anywhere on the track, or focus it and use the arrow keys.
/// VoiceOver sees a standard slider named `label` that speaks `valueLabel`.
struct KitSlider: View {
    let label: String
    @Binding var value: Double
    var range: ClosedRange<Double> = 0...1
    let valueLabel: String
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var dragging = false

    var body: some View {
        GeometryReader { geo in
            SliderTrack(fraction: Self.fraction(of: value, in: range), grabbed: dragging)
                .contentShape(Rectangle())
                // The dot travels inset by its radius (6), so the pointer maps to the same span.
                .gesture(DragGesture(minimumDistance: 0)
                    .onChanged { dragging = true; value = Self.value(at: $0.location.x - 6, width: geo.size.width - 12, in: range) }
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
        .accessibilityRepresentation {
            Slider(value: $value, in: range) { Text(label) }.accessibilityValue(valueLabel)
        }
    }
}

/// A faint rule that fills the available width.
struct Hairline: View {
    var body: some View {
        Rectangle().fill(Theme.line(0.15, .primary)).frame(height: 1).accessibilityHidden(true)
    }
}

/// A section title: a small capitalised label, with an optional symbol, that pushes whatever follows
/// it in a row to the trailing edge.
struct SectionHeader: View {
    let title: String
    var icon: String?

    init(_ title: String, icon: String? = nil) {
        self.title = title
        self.icon = icon
    }

    var body: some View {
        HStack(spacing: Theme.Space.hair) {
            if let icon { Image(systemName: icon).accessibilityHidden(true) }
            Text(title.uppercased()).lineLimit(1).fixedSize()
            Spacer(minLength: 0)
        }
        .font(Theme.Typo.label)
        .foregroundStyle(Theme.muted)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(title)
        .accessibilityAddTraits(.isHeader)
    }
}

/// A keyboard key hint.
struct KeyCap: View {
    let key: String

    init(_ key: String) { self.key = key }

    var body: some View {
        Text(key).font(.caption.monospaced().weight(.medium)).foregroundStyle(Theme.muted)
            .frame(minWidth: 18, minHeight: 18)
            .background(Color.white.opacity(0.12), in: RoundedRectangle(cornerRadius: 5, style: .continuous))
    }
}

/// A settings page: sections stacked on the glass ground, scrolling.
struct KitForm<Content: View>: View {
    @ViewBuilder let content: Content

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Theme.Space.base) { content }.padding(Theme.Space.pane)
        }
        .background(GlassGround())
    }
}

/// One group of settings: a section header over its rows in a block, with an optional footnote
/// under a hairline.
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
                Hairline()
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
        .background(Color.white.opacity(0.1), in: Capsule())
        .overlay(Capsule().strokeBorder(Theme.line(0.18)))
        .help(title)
    }
}

/// Hone's signature: the prompt score as a frosted block with a large thin number beside nested
/// rings that share a base point, over the heat bar. The outer ring is 100; the gradient ring is the
/// score. While the model works the "before" ring and bar wait dimmed; when the "after" score lands,
/// ring and dot sweep to it and the "before" position stays behind as a dashed ring and a tick.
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
                    SectionHeader("Score", icon: "gauge.medium")
                    if isRunning { ProgressView().controlSize(.small) }
                    deltaText
                    value
                } else {
                    VStack(alignment: .leading, spacing: 2) {
                        HStack(spacing: Theme.Space.tight) {
                            SectionHeader("Score", icon: "gauge.medium")
                            if isRunning { ProgressView().controlSize(.small) }
                        }
                        value
                        deltaText
                    }
                    rings.frame(width: 92, height: 92)
                }
            }
            SliderTrack(fraction: fraction(after ?? before), mark: after == nil ? nil : before.map { fraction($0) },
                        dimmed: after == nil)
        }
        .padding(compact ? Theme.Space.base : Theme.Space.pane)
        .block()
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
        if let d = delta { Text(d).font(Theme.Typo.callout.monospacedDigit()).foregroundStyle(Theme.muted) }
    }

    private var rings: some View {
        GeometryReader { geo in
            let d = min(geo.size.width, geo.size.height)
            ZStack(alignment: .bottom) {
                Circle().strokeBorder(Theme.line(0.25, .primary), lineWidth: 1)
                if let b = before {
                    Circle().strokeBorder(Color.primary.opacity(0.6), style: StrokeStyle(lineWidth: 1, dash: after == nil ? [] : [2, 3]))
                        .frame(width: d * fraction(b), height: d * fraction(b))
                }
                if let a = after {
                    Circle().fill(Color.white.opacity(0.08))
                        .overlay(Circle().strokeBorder(LinearGradient(gradient: Theme.heat, startPoint: .bottomLeading,
                                                                      endPoint: .topTrailing), lineWidth: 3))
                        .frame(width: d * fraction(a), height: d * fraction(a))
                }
            }
            .frame(width: d, height: d)
        }
    }
}

#if DEBUG
/// The kit catalog: every component on the glass ground. `PreviewProvider` instead of `#Preview` so a
/// Command Line Tools build (no Xcode macro plugins) still compiles.
struct KitCatalog_Previews: PreviewProvider {
    static var previews: some View {
        VStack(alignment: .leading, spacing: Theme.Space.base) {
            BrandMark()
            HStack {
                Button("Button") {}.buttonStyle(.kit)
                Button("Primary") {}.buttonStyle(.kitProminent)
                Toggle("Toggle", isOn: .constant(true)).toggleStyle(.kit)
                ContextChip(title: "notes.md", icon: "doc.text") {}
                KeyCap("1")
            }
            KitSection("Section", footer: "A footnote under a hairline.") {
                OptionRow(label: "Label") { Text("Value") }
                TextField("", text: .constant("")).textFieldStyle(.roundedBorder)
                    .placeholder("Drawn placeholder", when: true)
                KitSlider(label: "Slider", value: .constant(0.4), valueLabel: "40%")
            }
            SectionHeader("Attention", icon: "exclamationmark.triangle").padding(Theme.Space.pane).block(Theme.highlight)
            ScoreMeter(before: nil, after: nil)
            ScoreMeter(before: 12, after: nil, isRunning: true)
            ScoreMeter(before: 12, after: 80)
            ScoreMeter(before: 12, after: 80, compact: true)
        }
        .padding(Theme.Space.pane)
        .frame(width: 420)
        .background(GlassGround())
        .preferredColorScheme(.dark)
    }
}
#endif
