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
        XCTAssertEqual([Theme.ground, Theme.ink, Theme.paper, Theme.accent, Theme.highlight].map(hex),
                       [0xDDD3BF, 0x1E1E1E, 0xF3EDE1, 0xFF6A3D, 0xF0C84B])
        XCTAssertEqual(Theme.muted, Color.primary.opacity(0.85))
        XCTAssertEqual(Theme.motion, .smooth(duration: 0.22))
    }

    func testSpacingRadiiAndTypeMatchDesign() {
        typealias S = Theme.Space
        XCTAssertEqual([S.hair, S.tight, S.snug, S.base, S.well, S.pane, S.rule, S.paneWide],
                       [6, 8, 10, 12, 14, 16, 18, 20])
        XCTAssertEqual([Theme.Radius.block, Theme.Radius.control], [8, 6])
        typealias T = Theme.Typo
        XCTAssertEqual([T.display, T.title, T.headline, T.button, T.body, T.bodyMono, T.callout, T.label],
                       [.system(size: 44, design: .serif).monospacedDigit(),
                        .system(.title2, design: .serif).monospacedDigit(), .headline, .callout.weight(.medium),
                        .body, .body.monospaced(), .callout, .caption.monospaced().weight(.medium)])
    }
}
