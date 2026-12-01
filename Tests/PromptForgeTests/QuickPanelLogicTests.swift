import CoreGraphics
import XCTest
@testable import PromptForge

final class QuickPanelLogicTests: XCTestCase {
    private func historyItem(actionID: String, secondsAgo: TimeInterval) -> HistoryItem {
        HistoryItem(
            id: UUID(),
            date: Date(timeIntervalSince1970: 1_800_000_000 - secondsAgo),
            actionID: actionID,
            actionName: actionID,
            draft: "d",
            goal: "",
            target: .claude,
            provider: "Claude",
            raw: "r",
            conversation: []
        )
    }

    func testRankedActionsUsesFrequencyStatsFirst() {
        let actions = Array(AIAction.builtIns.prefix(5)) // improve-prompt, rewrite, proofread, concise, professional
        let counts = ["concise": 5, "rewrite": 12, "proofread": 5]
        let history = [
            historyItem(actionID: "proofread", secondsAgo: 10),   // more recent than concise -> breaks tie
            historyItem(actionID: "concise", secondsAgo: 200),
            historyItem(actionID: "professional", secondsAgo: 1), // newest in history, but count 0
        ]

        let ranked = QuickPanelLogic.rankedActions(actions, usageCounts: counts, history: history)
        XCTAssertEqual(
            ranked.map(\.id),
            ["rewrite", "proofread", "concise", "professional", "improve-prompt"]
        )
    }

    func testRankedActionsFallsBackToMostRecentWhenNoUsageStats() {
        let actions = Array(AIAction.builtIns.prefix(4)) // improve-prompt, rewrite, proofread, concise
        let history = [
            historyItem(actionID: "concise", secondsAgo: 500),
            historyItem(actionID: "proofread", secondsAgo: 30),
            historyItem(actionID: "concise", secondsAgo: 10),   // latest entry for concise wins
            historyItem(actionID: "concise", secondsAgo: 900),
        ]

        let ranked = QuickPanelLogic.rankedActions(actions, usageCounts: [:], history: history)
        XCTAssertEqual(ranked.map(\.id), ["concise", "proofread", "improve-prompt", "rewrite"])
    }

    func testRankedActionsPreservesOriginalOrderWhenNoStatsOrHistory() {
        let actions = Array(AIAction.builtIns.prefix(5)) // includes "professional"
        let ranked = QuickPanelLogic.rankedActions(actions, usageCounts: [:], history: [])
        XCTAssertEqual(ranked.first?.id, "professional")
        XCTAssertEqual(Array(ranked.dropFirst().map(\.id)), ["improve-prompt", "rewrite", "proofread", "concise"])
    }

    func testPinnedPrimaryActionAlwaysRanksFirst() {
        let refine = AIAction(id: "custom-refine", name: "AI回复提炼", icon: "sparkles", instruction: "refine")
        let actions = Array(AIAction.builtIns.prefix(3)) + [refine]
        let ranked = QuickPanelLogic.rankedActions(actions, usageCounts: ["rewrite": 99], history: [])
        XCTAssertEqual(ranked.first?.id, "custom-refine")
        XCTAssertEqual(ranked[1].id, "rewrite")
    }

    func testCustomOrderOverridesAutomaticRanking() {
        let actions = Array(AIAction.builtIns.prefix(4)) // improve-prompt, rewrite, proofread, concise
        let ranked = QuickPanelLogic.rankedActions(actions, usageCounts: ["rewrite": 50], history: [],
                                                   customOrder: ["concise", "proofread"])
        XCTAssertEqual(ranked.map(\.id), ["concise", "proofread", "rewrite", "improve-prompt"])
        XCTAssertEqual(QuickPanelLogic.reordered(["a", "b", "c"], moving: "b", by: -1), ["b", "a", "c"])
        XCTAssertEqual(QuickPanelLogic.reordered(["a", "b", "c"], moving: "b", by: 1), ["a", "c", "b"])
        XCTAssertEqual(QuickPanelLogic.pinnedToTop(["a", "b", "c"], id: "c"), ["c", "a", "b"])
    }

    func testDisplayOutputFallsBackToRawWhenTagsMissing() {
        XCTAssertEqual(
            QuickPanelLogic.displayOutput(action: .improvePrompt, raw: "<improved_prompt>\nTagged\n</improved_prompt>"),
            "Tagged"
        )
        XCTAssertEqual(
            QuickPanelLogic.displayOutput(action: .improvePrompt, raw: "  Plain reply without XML tags  "),
            "Plain reply without XML tags"
        )
    }

    func testSplitActionsNeverPadsWhenFewerThanThree() {
        let zero = QuickPanelLogic.splitActions([])
        XCTAssertTrue(zero.pinned.isEmpty)
        XCTAssertTrue(zero.others.isEmpty)

        let two = QuickPanelLogic.splitActions(Array(AIAction.builtIns.prefix(2)))
        XCTAssertEqual(two.pinned.count, 2)
        XCTAssertTrue(two.others.isEmpty)

        let five = QuickPanelLogic.splitActions(Array(AIAction.builtIns.prefix(5)))
        XCTAssertEqual(five.pinned.count, 3)
        XCTAssertEqual(five.others.count, 2)
    }

    func testSnippetsCollapseWhitespaceAndTruncateSafely() {
        XCTAssertEqual(QuickPanelLogic.oneLineSnippet("  hello\n\t world  "), "hello world")
        XCTAssertEqual(QuickPanelLogic.oneLineSnippet("abcdef", maxChars: 4), "abc…")
        XCTAssertEqual(QuickPanelLogic.previewSnippet("  short  ", maxChars: 20), "short")
        XCTAssertEqual(QuickPanelLogic.previewSnippet("0123456789", maxChars: 6), "01234…")
    }

    func testPanelFramePositionsNearMouseAndClampsOnResize() {
        let screen = CGRect(x: 0, y: 0, width: 1200, height: 800)

        // Initial placement near middle of screen, below cursor.
        let initial = QuickPanelLogic.panelFrame(
            current: nil,
            anchorTopY: nil,
            mouse: CGPoint(x: 600, y: 500),
            visibleFrame: screen,
            contentHeight: 260
        )
        XCTAssertEqual(initial.width, QuickPanelLogic.defaultWidth)
        XCTAssertEqual(initial.height, 260)
        XCTAssertEqual(initial.minX, 600 - QuickPanelLogic.defaultWidth / 2)
        XCTAssertEqual(initial.maxY, 484)

        // Near bottom edge flips above cursor.
        let nearBottom = QuickPanelLogic.panelFrame(
            current: nil,
            anchorTopY: nil,
            mouse: CGPoint(x: 10, y: 20),
            visibleFrame: screen,
            contentHeight: 200
        )
        XCTAssertEqual(nearBottom.minX, 8)
        XCTAssertEqual(nearBottom.minY, 36)

        // Adaptive resize keeps top edge anchored and clamps huge height to maxHeightRatio.
        let grown = QuickPanelLogic.panelFrame(
            current: initial,
            anchorTopY: initial.maxY,
            mouse: CGPoint(x: 0, y: 0),
            visibleFrame: screen,
            contentHeight: 2000
        )
        XCTAssertEqual(grown.height, floor(800 * QuickPanelLogic.maxHeightRatio))
        XCTAssertEqual(grown.minX, initial.minX)
        XCTAssertGreaterThanOrEqual(grown.minY, screen.minY + 8)
    }

    func testAppVersionFormatting() {
        XCTAssertEqual(AppVersion.format(shortVersion: "1.1.0", build: "2"),
                       AppVersion(short: "v1.1.0", full: "v1.1.0 (2)"))
        XCTAssertEqual(AppVersion.format(shortVersion: "1.1.0", build: nil),
                       AppVersion(short: "v1.1.0", full: "v1.1.0"))
        XCTAssertEqual(AppVersion.format(shortVersion: nil, build: nil),
                       AppVersion(short: "dev", full: "dev"))
    }

    func testAppearanceSettingsDefaultsClampingAndRoundTrip() throws {
        let def = AppearanceSettings.default
        XCTAssertEqual(def.mainWindow.colorHex, "#0A0A0D")
        XCTAssertEqual(def.mainWindow.opacity, 1.0)
        XCTAssertFalse(def.mainWindow.useBlur)
        XCTAssertEqual(def.quickPanel.colorHex, "#121218")
        XCTAssertEqual(def.quickPanel.opacity, 0.72)
        XCTAssertTrue(def.quickPanel.useBlur)
        XCTAssertFalse(def.highPerformanceMode)
        XCTAssertTrue(def.autoCloseOnHoverExit)
        XCTAssertEqual(def.autoCloseSeconds, 3)
        XCTAssertTrue(def.showAutoCloseCountdown)

        let extreme = AppearanceSettings(mainWindow: def.mainWindow, quickPanel: def.quickPanel,
                                         highPerformanceMode: false, autoCloseOnHoverExit: true,
                                         autoCloseSeconds: 99, showAutoCloseCountdown: false)
        XCTAssertEqual(extreme.autoCloseSeconds, 15)
        XCTAssertFalse(extreme.showAutoCloseCountdown)

        let clamped = SurfaceStyle(colorHex: "invalid", opacity: 1.8, useBlur: true)
        XCTAssertEqual(clamped.colorHex, "#0A0A0D")
        XCTAssertEqual(clamped.opacity, 1.0)
        XCTAssertEqual(SurfaceStyle.hexString(r: 0, g: 0.5, b: 1), "#0080FF")

        let data = try JSONEncoder().encode(def)
        XCTAssertEqual(try JSONDecoder().decode(AppearanceSettings.self, from: data), def)
    }
}
