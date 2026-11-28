import SwiftUI

/// Hone's design tokens (values and rules: DESIGN.md). The look is paper cards on a beige ground:
/// content sits in flat cream blocks outlined in ink, one orange block carries the score, yellow asks
/// for attention, and thin line art, dotted rules and mono labels do the detailing.
/// The app is always light.
enum Theme {
    /// The beige everything sits on.
    static let ground = rgb(0xDDD3BF)
    /// Text on blocks and on the accent.
    static let ink = rgb(0x1E1E1E)
    /// The cream of every ordinary block, one step lighter than the ground.
    static let paper = rgb(0xF3EDE1)
    /// Orange: the score block, the primary action and the brand marker. Text on it is ink (passes
    /// WCAG AA); white does not, so the AccentColor asset (native selection) is darker.
    static let accent = rgb(0xFF6A3D)
    /// Yellow: blocks that need the user's attention (assumptions, errors).
    static let highlight = rgb(0xF0C84B)
    /// Secondary text, on the ground and on paper. A fixed opacity instead of `.secondary` keeps it
    /// above WCAG AA. On `accent` and `highlight` use the primary colour instead.
    static let muted = Color.primary.opacity(0.85)
    static let motion = Animation.smooth(duration: 0.22)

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
        static let block: CGFloat = 8
        static let control: CGFloat = 6
    }

    /// Type styles: the system grotesk for text, the system serif for display numbers, and mono for
    /// the small labels of section headers.
    enum Typo {
        static let display = Font.system(size: 44, design: .serif).monospacedDigit()
        static let title = Font.system(.title2, design: .serif).monospacedDigit()
        static let headline = Font.headline
        static let button = Font.callout.weight(.medium)
        static let body = Font.body
        static let bodyMono = Font.body.monospaced()
        static let callout = Font.callout
        static let label = Font.caption.monospaced().weight(.medium)
    }

    private static func rgb(_ hex: UInt32) -> Color {
        Color(.sRGB, red: Double(hex >> 16 & 0xFF) / 255, green: Double(hex >> 8 & 0xFF) / 255,
              blue: Double(hex & 0xFF) / 255)
    }
}
