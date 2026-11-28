import AppKit
import SwiftUI
import XCTest
@testable import PromptForge

/// Design tokens: values match DESIGN.md and colours resolve per appearance.
final class TokenTests: XCTestCase {
    private func hex(_ color: NSColor, _ appearance: NSAppearance.Name) -> UInt32 {
        var out: UInt32 = 0
        NSAppearance(named: appearance)!.performAsCurrentDrawingAppearance {
            let c = color.usingColorSpace(.sRGB)!
            let byte = { (v: CGFloat) in UInt32((v * 255).rounded()) }
            out = byte(c.redComponent) << 16 | byte(c.greenComponent) << 8 | byte(c.blueComponent)
        }
        return out
    }

    func testDynamicColorResolvesPerAppearance() {
        let color = Theme.nsColor(light: 0x123456, dark: 0xABCDEF)
        XCTAssertEqual(hex(color, .aqua), 0x123456)
        XCTAssertEqual(hex(color, .darkAqua), 0xABCDEF)
    }

    func testSurfaceTokensMatchDesign() {
        let pairs: [(Color, UInt32, UInt32)] = [
            (Theme.ground, 0xF4F5F9, 0x1F1F23), (Theme.groundAlt, 0xECEEF4, 0x26262B),
            (Theme.fieldFill, 0xFFFFFF, 0x2E2E34), (Theme.inputFill, 0xF1F2F6, 0x27272C),
            (Theme.track, 0xD9DCE5, 0x3A3A41), (Theme.dot, 0x7C89F5, 0x8997FC),
        ]
        for (color, light, dark) in pairs {
            XCTAssertEqual(hex(NSColor(color), .aqua), light)
            XCTAssertEqual(hex(NSColor(color), .darkAqua), dark)
        }
        XCTAssertEqual(Theme.sunrise.stops.map(\.location), [0, 0.22, 0.42, 0.64, 0.82, 1])
        XCTAssertEqual(Theme.muted, Color.primary.opacity(0.74))
        XCTAssertEqual(Theme.hairline, Color.primary.opacity(0.09))
        XCTAssertEqual(Theme.motion, .smooth(duration: 0.22))
    }

    func testSpacingRadiiAndTypeMatchDesign() {
        typealias S = Theme.Space
        XCTAssertEqual([S.hair, S.tight, S.snug, S.base, S.well, S.pane, S.rule, S.paneWide],
                       [6, 8, 10, 12, 14, 16, 18, 20])
        XCTAssertEqual([Theme.Radius.handle, Theme.Radius.valueBox, Theme.Radius.field], [3, 9, 12])
        typealias T = Theme.Typo
        XCTAssertEqual([T.title, T.headline, T.body, T.bodyMono, T.callout, T.label],
                       [.title3.weight(.semibold).monospacedDigit(), .headline, .body, .body.monospaced(),
                        .callout, .caption])
    }
}
