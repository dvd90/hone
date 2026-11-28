import SwiftUI

extension View {
    /// A colour block: the round-cornered card a group of content sits in. Everything inside renders
    /// as light mode (ink on colour), whatever the ground around it. Callers add their own padding.
    func block(_ fill: Color = Theme.fieldFill) -> some View {
        background(fill, in: RoundedRectangle(cornerRadius: Theme.Radius.block, style: .continuous))
            .environment(\.colorScheme, .light)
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

/// Every button is a pill: an outline capsule, or a filled one for the primary action of its area.
/// On the black ground the fill is the orange accent; inside a block it is ink.
struct PillButtonStyle: ButtonStyle {
    var prominent = false

    func makeBody(configuration: Configuration) -> some View {
        Pill(configuration: configuration, prominent: prominent)
    }

    private struct Pill: View {
        let configuration: Configuration
        let prominent: Bool
        @Environment(\.isEnabled) private var isEnabled
        @Environment(\.colorScheme) private var scheme
        @Environment(\.controlSize) private var size

        var body: some View {
            let onGround = scheme == .dark
            configuration.label
                .font(Theme.Typo.tag)
                .lineLimit(1)
                .padding(.horizontal, size == .small ? 10 : size == .large ? 18 : 14)
                .padding(.vertical, size == .small ? 3 : size == .large ? 9 : 6)
                .foregroundStyle(prominent ? (onGround ? Theme.ink : Theme.paper) : Color.primary)
                .background {
                    if prominent { Capsule().fill(onGround ? Theme.accent : Theme.ink) }
                    else { Capsule().strokeBorder(Color.primary) }
                }
                .contentShape(Capsule())
                .opacity(!isEnabled ? 0.4 : configuration.isPressed ? 0.7 : 1)
        }
    }
}

extension ButtonStyle where Self == PillButtonStyle {
    static var pill: PillButtonStyle { PillButtonStyle() }
    static var pillProminent: PillButtonStyle { PillButtonStyle(prominent: true) }
}

/// A toggle drawn as a pill: outline when off, filled when on.
struct PillToggleStyle: ToggleStyle {
    func makeBody(configuration: Configuration) -> some View {
        Button { configuration.isOn.toggle() } label: { configuration.label }
            .buttonStyle(PillButtonStyle(prominent: configuration.isOn))
            .accessibilityAddTraits(configuration.isOn ? .isSelected : [])
    }
}

extension ToggleStyle where Self == PillToggleStyle {
    static var pill: PillToggleStyle { PillToggleStyle() }
}

/// A section title in an outline capsule.
struct Tag: View {
    let title: String

    init(_ title: String) { self.title = title }

    var body: some View {
        Text(title).font(Theme.Typo.tag).lineLimit(1).fixedSize()
            .padding(.horizontal, Theme.Space.base).padding(.vertical, 4)
            .overlay(Capsule().strokeBorder(Color.primary))
            .accessibilityAddTraits(.isHeader)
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

/// Hone's wordmark: the orange marker beside the name.
struct BrandMark: View {
    var body: some View {
        HStack(spacing: 7) {
            Circle().fill(Theme.accent).frame(width: 8, height: 8)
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
        .overlay(Capsule().strokeBorder(Color.primary))
        .help(title)
    }
}

/// Hone's signature: the prompt score as a yellow block with a display number over a bar. While the
/// model works the bar holds the "before" score dimmed; when the "after" score lands, the bar sweeps
/// to it and a tick keeps the starting point.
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
        VStack(alignment: .leading, spacing: compact ? Theme.Space.tight : Theme.Space.base) {
            HStack(alignment: .firstTextBaseline, spacing: Theme.Space.tight) {
                Tag("Score")
                if isRunning { ProgressView().controlSize(.small) }
                Spacer()
                if compact { deltaText; value }
            }
            if !compact {
                value
                deltaText
            }
            bar.frame(height: compact ? 6 : 10).padding(.vertical, 4)
        }
        .padding(compact ? Theme.Space.base : Theme.Space.pane)
        .block(Theme.score)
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

    private var bar: some View {
        GeometryReader { geo in
            let w = geo.size.width, h = geo.size.height
            ZStack(alignment: .leading) {
                Rectangle().fill(Color.primary).frame(height: 1)
                if after != nil || before != nil {
                    Capsule().fill(Color.primary)
                        .frame(width: max(w * fraction(after ?? before), h), height: h)
                        .opacity(after == nil ? 0.45 : 1)
                }
                if let b = before, after != nil {
                    Rectangle().fill(Color.primary).frame(width: 2, height: h + 8)
                        .position(x: w * fraction(b), y: h / 2)
                }
            }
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
                Button("Pill") {}.buttonStyle(.pill)
                Button("Primary") {}.buttonStyle(.pillProminent)
                Toggle("Toggle", isOn: .constant(true)).toggleStyle(.pill)
                ContextChip(title: "notes.md", icon: "doc.text") {}
            }
            VStack(alignment: .leading, spacing: Theme.Space.base) {
                Tag("Tag")
                OptionRow(label: "Label") { Text("Value") }
                TextField("", text: .constant("")).textFieldStyle(.roundedBorder)
                    .placeholder("Drawn placeholder", when: true)
                HStack {
                    Button("Pill") {}.buttonStyle(.pill)
                    Button("Primary") {}.buttonStyle(.pillProminent)
                    Toggle("Toggle", isOn: .constant(true)).toggleStyle(.pill)
                    ContextChip(title: "notes.md", icon: "doc.text") {}
                }
            }
            .padding(Theme.Space.pane)
            .block()
            HStack(spacing: Theme.Space.tight) {
                ForEach([Theme.inputFill, Theme.note, Theme.accent], id: \.self) { fill in
                    Tag("Block").padding(Theme.Space.pane).frame(maxWidth: .infinity, alignment: .leading).block(fill)
                }
            }
            ScoreMeter(before: nil, after: nil)
            ScoreMeter(before: 12, after: nil, isRunning: true)
            ScoreMeter(before: 12, after: 80)
            ScoreMeter(before: 12, after: 80, compact: true)
        }
        .padding(Theme.Space.pane)
        .frame(width: 420)
        .background(Theme.ground)
        .preferredColorScheme(.dark)
    }
}
#endif
