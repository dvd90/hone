import SwiftUI

/// Hone's design tokens (values and rules: DESIGN.md). The look is colour blocks on a black ground:
/// every group of content sits in a flat, saturated, round-cornered block with ink text; actions are
/// pills; section titles are outline tags. The app is always dark; blocks read as light inside.
enum Theme {
    /// The black everything sits on.
    static let ground = rgb(0x0C0C0C)
    /// Text and fills on blocks.
    static let ink = ground
    /// Text on ink fills.
    static let paper = rgb(0xF2F2EC)
    /// Result blocks (mint): the palest surface, for what the user came for and for neutral groups.
    static let fieldFill = rgb(0xDCE6DC)
    /// Input blocks (lavender).
    static let inputFill = rgb(0xA59CC4)
    /// The score block (yellow).
    static let score = rgb(0xF7EA3B)
    /// Diagnosis blocks (olive). Too dark for `muted`: full-strength text only.
    static let note = rgb(0x8B8215)
    /// Orange: the primary action on the ground, and blocks that ask the user to act.
    /// Ink text on it passes WCAG AA; white does not, so the AccentColor asset (native selection) is darker.
    static let accent = rgb(0xFF5126)
    /// Secondary text, on the ground and on every block except `note`. A fixed opacity instead of
    /// `.secondary` keeps it above WCAG AA (lowest: about 4.6:1 on `accent`, 5.5:1 on `inputFill`).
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

    /// Corner radii for continuous rounded rectangles. Pills and tags are `Capsule()`.
    enum Radius {
        static let block: CGFloat = 22
    }

    /// Type styles: the system grotesk, medium weight for display and tags.
    enum Typo {
        static let display = Font.system(size: 44, weight: .medium).monospacedDigit()
        static let title = Font.title2.weight(.medium).monospacedDigit()
        static let headline = Font.headline
        static let tag = Font.callout.weight(.medium)
        static let body = Font.body
        static let bodyMono = Font.body.monospaced()
        static let callout = Font.callout
        static let label = Font.caption
    }

    private static func rgb(_ hex: UInt32) -> Color {
        Color(.sRGB, red: Double(hex >> 16 & 0xFF) / 255, green: Double(hex >> 8 & 0xFF) / 255,
              blue: Double(hex & 0xFF) / 255)
    }
}
