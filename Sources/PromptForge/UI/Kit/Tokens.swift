import SwiftUI

/// Hone's design tokens (values and rules: DESIGN.md). The look is glass: windows blur what is behind
/// them under a dusk gradient, content sits in frosted blocks with a faint light edge, numerals are
/// large and thin, and the score runs along a heat-gradient bar with a white dot.
/// The app is always dark.
enum Theme {
    /// The dusk wash over the blurred window ground, top-leading to bottom-trailing.
    static let sky = Gradient(colors: [rgb(0x1B2A49), rgb(0x4A2C5E), rgb(0xC2553A)])
    /// Cool to hot across 0–100: the score bar, the score ring.
    static let heat = Gradient(colors: [rgb(0x5AC8FA), rgb(0x63D471), rgb(0xFFD60A), rgb(0xFF9F0A), rgb(0xFF6A3D)])
    /// Text on the accent.
    static let ink = rgb(0x1E1E1E)
    /// Orange: the primary action, action icons and the brand marker. Text on it is ink (passes
    /// WCAG AA); white does not, so the AccentColor asset (native selection) is darker.
    static let accent = rgb(0xFF6A3D)
    /// Yellow: the wash on blocks that need the user's attention (assumptions, errors).
    static let highlight = rgb(0xF0C84B)
    /// Secondary text. A fixed opacity instead of `.secondary` keeps it above WCAG AA on glass; full
    /// strength with Increase Contrast.
    static let muted = Contrasting(color: .primary, opacity: 0.85, strong: 1)
    /// Edges and rules on glass (block and chip edges, hairlines, the empty track): faint, and solid
    /// enough to see with Increase Contrast.
    static func line(_ opacity: Double, _ color: Color = .white) -> Contrasting {
        Contrasting(color: color, opacity: opacity, strong: 0.5)
    }
    static let motion = Animation.smooth(duration: 0.22)

    /// A colour at `opacity` that rises to `strong` when the user turns on Increase Contrast.
    struct Contrasting: ShapeStyle {
        let color: Color
        let opacity: Double
        let strong: Double

        func resolve(in environment: EnvironmentValues) -> Color {
            color.opacity(Self.opacity(opacity, strong: strong, increased: environment.colorSchemeContrast == .increased))
        }

        static func opacity(_ base: Double, strong: Double, increased: Bool) -> Double {
            increased ? max(base, strong) : base
        }
    }

    /// Spacing scale, in points.
    enum Space {
        static let hair: CGFloat = 6
        static let tight: CGFloat = 8
        static let snug: CGFloat = 10
        static let base: CGFloat = 12
        static let well: CGFloat = 14
        static let pane: CGFloat = 16
        static let rule: CGFloat = 18
        static let paneWide: CGFloat = 20
    }

    /// Corner radii for continuous rounded rectangles.
    enum Radius {
        static let block: CGFloat = 16
        static let control: CGFloat = 10
    }

    /// Type styles: the system face; display numerals are large and thin.
    enum Typo {
        static let display = Font.system(size: 52, weight: .thin).monospacedDigit()
        static let title = Font.title2.weight(.light).monospacedDigit()
        static let headline = Font.headline
        static let button = Font.callout.weight(.medium)
        static let body = Font.body
        static let bodyMono = Font.body.monospaced()
        static let callout = Font.callout
        static let label = Font.caption.weight(.semibold)
    }

    private static func rgb(_ hex: UInt32) -> Color {
        Color(.sRGB, red: Double(hex >> 16 & 0xFF) / 255, green: Double(hex >> 8 & 0xFF) / 255,
              blue: Double(hex & 0xFF) / 255)
    }
}
