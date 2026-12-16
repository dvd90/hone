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
        XCTAssertEqual([Theme.ink, Theme.accent, Theme.highlight].map(hex), [0x1E1E1E, 0xFF6A3D, 0xF0C84B])
        XCTAssertEqual(Theme.sky.stops.map { hex($0.color) }, [0x1B2A49, 0x4A2C5E, 0xC2553A])
        XCTAssertEqual(Theme.heat.stops.map { hex($0.color) }, [0x5AC8FA, 0x63D471, 0xFFD60A, 0xFF9F0A, 0xFF6A3D])
        XCTAssertEqual(Theme.muted.resolve(in: EnvironmentValues()), Color.primary.opacity(0.85))
        XCTAssertEqual(Theme.line(0.14).resolve(in: EnvironmentValues()), Color.white.opacity(0.14))
        XCTAssertEqual(Theme.motion, .smooth(duration: 0.22))
    }

    func testIncreaseContrastStrengthensMutedTextAndLines() {
        typealias C = Theme.Contrasting
        XCTAssertEqual(C.opacity(0.14, strong: 0.5, increased: false), 0.14)
        XCTAssertEqual(C.opacity(0.14, strong: 0.5, increased: true), 0.5)
        XCTAssertEqual(C.opacity(0.85, strong: 1, increased: true), 1)
        XCTAssertEqual(C.opacity(0.6, strong: 0.5, increased: true), 0.6)   // never weaker than normal
    }

    func testSpacingRadiiAndTypeMatchDesign() {
        typealias S = Theme.Space
        XCTAssertEqual([S.hair, S.tight, S.snug, S.base, S.well, S.pane, S.rule, S.paneWide],
                       [6, 8, 10, 12, 14, 16, 18, 20])
        XCTAssertEqual([Theme.Radius.block, Theme.Radius.control], [16, 10])
        typealias T = Theme.Typo
        XCTAssertEqual([T.display, T.title, T.headline, T.button, T.body, T.bodyMono, T.callout, T.label],
                       [.system(size: 52, weight: .thin).monospacedDigit(), .title2.weight(.light).monospacedDigit(),
                        .headline, .callout.weight(.medium), .body, .body.monospaced(), .callout,
                        .caption.weight(.semibold)])
    }
}
