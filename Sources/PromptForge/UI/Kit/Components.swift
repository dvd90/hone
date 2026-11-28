import AppKit
import SwiftUI

extension View {
    /// Text well; results use the default bright fill, inputs pass `Theme.inputFill`.
    func field(_ fill: Color = Theme.fieldFill) -> some View {
        let shape = RoundedRectangle(cornerRadius: Theme.Radius.field, style: .continuous)
        return self.background(fill, in: shape)
            .overlay(shape.strokeBorder(Theme.hairline))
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

/// Section rule: the hairline between Dial-style sections.
struct SectionRule: View {
    var body: some View { Divider().padding(.vertical, Theme.Space.rule) }
}

/// A Dial row: muted label on the left, its value or control on the right.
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

/// Hone's wordmark: the periwinkle marker beside the name.
struct BrandMark: View {
    var body: some View {
        HStack(spacing: 7) {
            Circle().fill(Theme.dot).frame(width: 8, height: 8)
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
            Image(systemName: icon).foregroundStyle(Theme.muted)
            Text(title).lineLimit(1).truncationMode(.middle)
            Button(action: onRemove) { Image(systemName: "xmark.circle.fill") }
                .buttonStyle(.borderless)
                .foregroundStyle(Theme.muted)
                .accessibilityLabel("Remove \(title)")
        }
        .font(.caption)
        .padding(.horizontal, Theme.Space.tight).padding(.vertical, 3)
        .frame(maxWidth: 280, alignment: .leading)
        .background(Theme.fieldFill, in: Capsule())
        .overlay(Capsule().strokeBorder(Theme.hairline))
        .help(title)
    }
}

/// Hone's signature: the prompt score as Dial's sunrise track. While the model works the track holds the
/// "before" score dimmed; when the "after" score lands, it sweeps up to it and a tick keeps the starting point.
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
            HStack(alignment: .center, spacing: Theme.Space.tight) {
                if compact { Text("Score").foregroundStyle(Theme.muted) } else { Text("Score").font(Theme.Typo.headline) }
                Spacer()
                if isRunning { ProgressView().controlSize(.small) }
                if let d = delta { Text(d).font(Theme.Typo.callout.monospacedDigit()).foregroundStyle(Theme.muted) }
                Text(after.map(String.init) ?? "–")
                    .font(compact ? Theme.Typo.body.weight(.semibold).monospacedDigit() : Theme.Typo.title)
                    .contentTransition(.numericText())
                    .frame(minWidth: compact ? 30 : 40)
                    .padding(.horizontal, Theme.Space.snug).padding(.vertical, compact ? 2 : 4)
                    .background(Theme.fieldFill, in: RoundedRectangle(cornerRadius: Theme.Radius.valueBox, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: Theme.Radius.valueBox, style: .continuous).strokeBorder(Theme.hairline))
            }
            track.frame(height: compact ? 12 : 20)
        }
        .animation(reduceMotion ? nil : .smooth(duration: 0.7), value: after)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Prompt score")
        .accessibilityValue(after.map { a in "\(a) out of 100" + (before.map { ", up from \($0)" } ?? "") }
                            ?? before.map { "\($0) out of 100 before improving" } ?? "Pending")
    }

    private var track: some View {
        GeometryReader { geo in
            let w = geo.size.width, h = geo.size.height
            let fill = fraction(after ?? before)
            ZStack(alignment: .leading) {
                ZStack(alignment: .leading) {
                    Capsule().fill(Theme.track)
                    ForEach(1..<10) { i in
                        if CGFloat(i) / 10 > fill + 0.02 {
                            Circle().fill(Theme.muted.opacity(0.4)).frame(width: 4, height: 4)
                                .position(x: w * CGFloat(i) / 10, y: h / 2)
                        }
                    }
                    LinearGradient(gradient: Theme.sunrise, startPoint: .leading, endPoint: .trailing)
                        .mask(alignment: .leading) { Rectangle().frame(width: w * fill) }
                        .opacity(after == nil ? 0.45 : 1)
                    if let b = before, after != nil {
                        Capsule().fill(Color.black.opacity(0.32)).frame(width: 2, height: h * 0.5)
                            .position(x: w * fraction(b), y: h / 2)
                    }
                }
                .clipShape(Capsule())
                .overlay(Capsule().strokeBorder(Theme.hairline))
                if after != nil || before != nil {
                    RoundedRectangle(cornerRadius: Theme.Radius.handle, style: .continuous)
                        .fill(Color.white)
                        .frame(width: 7, height: h + 6)
                        .shadow(color: .black.opacity(0.25), radius: 1.5, y: 0.5)
                        .position(x: min(max(w * fill, 3.5), w - 3.5), y: h / 2)
                }
            }
        }
    }
}

#if DEBUG
/// The kit catalog: every component in both appearances. `PreviewProvider` instead of `#Preview` so a
/// Command Line Tools build (no Xcode macro plugins) still compiles.
struct KitCatalog_Previews: PreviewProvider {
    static var previews: some View {
        ForEach(ColorScheme.allCases, id: \.self) { scheme in
            VStack(alignment: .leading, spacing: 0) {
                BrandMark()
                SectionRule()
                Text("Result well").padding(Theme.Space.well).frame(maxWidth: .infinity, alignment: .leading).field()
                SectionRule()
                TextField("", text: .constant("")).textFieldStyle(.plain)
                    .placeholder("Drawn placeholder", when: true)
                    .padding(Theme.Space.tight).field(Theme.inputFill)
                SectionRule()
                OptionRow(label: "Label") { Text("Value") }
                SectionRule()
                ContextChip(title: "notes.md", icon: "doc.text") {}
                SectionRule()
                VStack(spacing: Theme.Space.pane) {
                    ScoreMeter(before: nil, after: nil)
                    ScoreMeter(before: 12, after: nil, isRunning: true)
                    ScoreMeter(before: 12, after: 80)
                    ScoreMeter(before: 12, after: 80, compact: true)
                }
            }
            .padding(Theme.Space.pane)
            .frame(width: 320)
            .background(Theme.ground)
            .preferredColorScheme(scheme)
            .previewDisplayName("\(scheme)")
        }
    }
}
#endif
