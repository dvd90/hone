import AppKit
import SwiftUI
import XCTest
@testable import PromptForge

/// Design tokens: values match DESIGN.md.
final class TokenTests: XCTestCase {
    private func hex(_ color: Color) -> UInt32 {
        let c = NSColor(color).usingColorSpace(.sRGB)!
        let byte = { (v: CGFloat) in UInt32((v * 255).rounded()) }
        return byte(c.redComponent) << 16 | byte(c.greenComponent) << 8 | byte(c.blueComponent)
    }

    func testPaletteMatchesDesign() {
        XCTAssertEqual([Theme.ground, Theme.ink, Theme.paper, Theme.fieldFill, Theme.inputFill, Theme.score,
                        Theme.note, Theme.accent].map(hex),
                       [0x0C0C0C, 0x0C0C0C, 0xF2F2EC, 0xDCE6DC, 0xA59CC4, 0xF7EA3B, 0x8B8215, 0xFF5126])
        XCTAssertEqual(Theme.muted, Color.primary.opacity(0.85))
        XCTAssertEqual(Theme.motion, .smooth(duration: 0.22))
    }

    func testSpacingRadiiAndTypeMatchDesign() {
        typealias S = Theme.Space
        XCTAssertEqual([S.hair, S.tight, S.snug, S.base, S.well, S.pane, S.rule, S.paneWide],
                       [6, 8, 10, 12, 14, 16, 18, 20])
        XCTAssertEqual(Theme.Radius.block, 22)
        typealias T = Theme.Typo
        XCTAssertEqual([T.display, T.title, T.headline, T.tag, T.body, T.bodyMono, T.callout, T.label],
                       [.system(size: 44, weight: .medium).monospacedDigit(), .title2.weight(.medium).monospacedDigit(),
                        .headline, .callout.weight(.medium), .body, .body.monospaced(), .callout, .caption])
    }
}
