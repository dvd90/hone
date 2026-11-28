import AppKit
import SwiftUI

/// Hone's design tokens (values and rules: DESIGN.md). The look is adopted from the Dial reference:
/// cool graphite grounds (mist in light mode), a lighter tone for text wells, hairline-ruled sections,
/// periwinkle markers, and one accent (AccentColor asset) for selection and each area's primary action.
/// Controls and navigation stay native; the signature move is `ScoreMeter`.
enum Theme {
    static let ground = dynamic(light: 0xF4F5F9, dark: 0x1F1F23)
    /// Second neutral layer, for the output side.
    static let groundAlt = dynamic(light: 0xECEEF4, dark: 0x26262B)
    /// Result wells: the brightest surface on screen.
    static let fieldFill = dynamic(light: 0xFFFFFF, dark: 0x2E2E34)
    /// Input wells, one step quieter than results.
    static let inputFill = dynamic(light: 0xF1F2F6, dark: 0x27272C)
    static let track = dynamic(light: 0xD9DCE5, dark: 0x3A3A41)
    static let hairline = Color.primary.opacity(0.09)
    /// Periwinkle markers (list dots, header dot). Decorative, never text.
    static let dot = dynamic(light: 0x7C89F5, dark: 0x8997FC)
    /// Secondary text. A fixed opacity instead of `.secondary` keeps captions above WCAG AA:
    /// primary is labelColor (85% alpha), so this lands near #5B5B5B on mist and #ACACAC on graphite,
    /// about 5.8:1 or better on every ground here (`.secondary` is about 4:1).
    static let muted = Color.primary.opacity(0.74)
    static let motion = Animation.smooth(duration: 0.22)
    /// Dial's sunrise, spread across the whole 0–100 range so a higher score reaches warmer light.
    static let sunrise = Gradient(stops: [
        .init(color: dynamic(light: 0xD6E4F6, dark: 0xEEF1F7), location: 0),
        .init(color: rgb(0xC5E3FB), location: 0.22),
        .init(color: rgb(0x86C3F9), location: 0.42),
        .init(color: rgb(0xF6D35A), location: 0.64),
        .init(color: rgb(0xF4B04F), location: 0.82),
        .init(color: rgb(0xF08C4B), location: 1),
    ])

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

    /// Corner radii for continuous rounded rectangles. Pills are `Capsule()`.
    enum Radius {
        static let handle: CGFloat = 3
        static let valueBox: CGFloat = 9
        static let field: CGFloat = 12
    }

    /// Type styles: the system face at native sizes; hierarchy comes from weight and muted colour.
    enum Typo {
        static let title = Font.title3.weight(.semibold).monospacedDigit()
        static let headline = Font.headline
        static let body = Font.body
        static let bodyMono = Font.body.monospaced()
        static let callout = Font.callout
        static let label = Font.caption
    }

    static func nsColor(light: UInt32, dark: UInt32) -> NSColor {
        NSColor(name: nil) { appearance in
            nsColor(appearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua ? dark : light)
        }
    }

    private static func nsColor(_ hex: UInt32) -> NSColor {
        NSColor(srgbRed: CGFloat(hex >> 16 & 0xFF) / 255, green: CGFloat(hex >> 8 & 0xFF) / 255,
                blue: CGFloat(hex & 0xFF) / 255, alpha: 1)
    }

    private static func rgb(_ hex: UInt32) -> Color { Color(nsColor: nsColor(hex)) }

    private static func dynamic(light: UInt32, dark: UInt32) -> Color {
        Color(nsColor: nsColor(light: light, dark: dark))
    }
}
