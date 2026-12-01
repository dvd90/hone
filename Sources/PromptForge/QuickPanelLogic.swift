import CoreGraphics
import Foundation

/// Pure logic for the floating quick panel: action ranking, pre-run slicing,
/// safe preview truncation, and screen-clamped panel geometry.
/// Kept outside `UI/QuickPanel.swift` so every branch is unit-tested and covered by CI.
enum QuickPanelLogic {
    static let defaultWidth: CGFloat = 460
    static let minHeight: CGFloat = 140
    static let maxHeightRatio: CGFloat = 0.72
    static let preloadLimit = 3

    /// Identifies the primary recommended quick-panel action ("AI回复提炼") that stays pinned at slot #1.
    static func isPinnedPrimary(_ action: AIAction) -> Bool {
        action.name.trimmingCharacters(in: .whitespacesAndNewlines)
            .localizedCaseInsensitiveCompare("AI回复提炼") == .orderedSame
    }

    /// Orders actions for the quick panel:
    /// - When the user has customized a manual priority order (`customOrder` is non-empty),
    ///   actions in `customOrder` appear first in that exact order; any new actions not yet in
    ///   `customOrder` follow using the automatic ranking below.
    /// - Automatic ranking (when `customOrder` is empty):
    ///   0. Pin "AI回复提炼" as the #1 recommended action when present.
    ///   1. Prefer local usage-frequency statistics (`usageCounts`) from highest to lowest.
    ///   2. Fallback when no local usage-frequency statistics exist yet: sort by the most recent
    ///      usage timestamp in `history` from newest to oldest.
    ///   3. When neither frequency stats nor history exist for two actions, prioritize "professional" first,
    ///      then preserve the original order in `actions`.
    static func rankedActions(
        _ actions: [AIAction],
        usageCounts: [String: Int],
        history: [HistoryItem],
        customOrder: [String] = []
    ) -> [AIAction] {
        var lastUsed: [String: Date] = [:]
        for item in history {
            if let existing = lastUsed[item.actionID] {
                if item.date > existing { lastUsed[item.actionID] = item.date }
            } else {
                lastUsed[item.actionID] = item.date
            }
        }

        let orderIndex = Dictionary(uniqueKeysWithValues: customOrder.enumerated().map { ($1, $0) })
        let hasUsageStats = usageCounts.values.contains { $0 > 0 }
        let indexed = Array(actions.enumerated())

        return indexed.sorted { lhs, rhs in
            if !orderIndex.isEmpty {
                let lo = orderIndex[lhs.element.id]
                let ro = orderIndex[rhs.element.id]
                switch (lo, ro) {
                case let (l?, r?) where l != r:
                    return l < r
                case (_?, nil):
                    return true
                case (nil, _?):
                    return false
                default:
                    break
                }
            }

            let lPin = isPinnedPrimary(lhs.element)
            let rPin = isPinnedPrimary(rhs.element)
            if lPin != rPin { return lPin }

            if hasUsageStats {
                let lc = usageCounts[lhs.element.id, default: 0]
                let rc = usageCounts[rhs.element.id, default: 0]
                if lc != rc { return lc > rc }
            }
            // Fallback when no frequency stats exist (and tie-breaker when counts match):
            // sort by most recent usage time descending.
            let ld = lastUsed[lhs.element.id]
            let rd = lastUsed[rhs.element.id]
            switch (ld, rd) {
            case let (l?, r?) where l != r:
                return l > r
            case (_?, nil):
                return true
            case (nil, _?):
                return false
            default:
                let lp = lhs.element.id == "professional" ? 0 : 1
                let rp = rhs.element.id == "professional" ? 0 : 1
                if lp != rp { return lp < rp }
                return lhs.offset < rhs.offset
            }
        }.map(\.element)
    }

    /// Moves an action ID up (`delta < 0`) or down (`delta > 0`) within an ordered list of IDs.
    static func reordered(_ ids: [String], moving id: String, by delta: Int) -> [String] {
        guard let from = ids.firstIndex(of: id) else { return ids }
        let to = min(max(from + delta, 0), ids.count - 1)
        guard from != to else { return ids }
        var copy = ids
        let item = copy.remove(at: from)
        copy.insert(item, at: to)
        return copy
    }

    /// Moves an action ID to index 0 within an ordered list of IDs.
    static func pinnedToTop(_ ids: [String], id: String) -> [String] {
        guard let from = ids.firstIndex(of: id), from > 0 else { return ids }
        var copy = ids
        let item = copy.remove(at: from)
        copy.insert(item, at: 0)
        return copy
    }

    /// Extracts displayable output for the quick panel. If a prompt-engineer reply omits
    /// `<improved_prompt>` XML tags (common on non-Claude backends), falls back to the trimmed raw reply.
    static func displayOutput(action: AIAction, raw: String) -> String {
        let parsed = ActionEngine.displayText(action: action, raw: raw)
        if !parsed.isEmpty { return parsed }
        return raw.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// Splits ranked actions into the top preloaded actions (up to `limit`, never padded with placeholders)
    /// and the remaining actions shown under "More actions".
    static func splitActions(_ ranked: [AIAction], limit: Int = preloadLimit) -> (pinned: [AIAction], others: [AIAction]) {
        let count = max(0, min(limit, ranked.count))
        return (Array(ranked.prefix(count)), Array(ranked.dropFirst(count)))
    }

    /// Single-line snippet for the slim source strip and action descriptions.
    /// Caps length before handing to SwiftUI `Text` so huge selections never stall text layout.
    static func oneLineSnippet(_ text: String, maxChars: Int = 120) -> String {
        let collapsed = text
            .split(whereSeparator: \.isWhitespace)
            .joined(separator: " ")
        guard collapsed.count > maxChars else { return collapsed }
        let limit = max(1, maxChars - 1)
        return String(collapsed.prefix(limit)).trimmingCharacters(in: .whitespaces) + "…"
    }

    /// Multi-line preview snippet for pre-run cards, capped to avoid expensive CoreText layout on huge outputs.
    static func previewSnippet(_ text: String, maxChars: Int = 360) -> String {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmed.count > maxChars else { return trimmed }
        let limit = max(1, maxChars - 1)
        return String(trimmed.prefix(limit)).trimmingCharacters(in: .whitespacesAndNewlines) + "…"
    }

    /// Computes a screen-clamped panel frame outside AppKit's constraint pass.
    /// - When `current` is nil (initial presentation), places the panel near `mouse`.
    /// - When `current` is non-nil (adaptive height update), keeps `x` and `topY` anchored
    ///   so the panel expands/contracts smoothly downward without jumping.
    static func panelFrame(
        current: CGRect?,
        anchorTopY: CGFloat?,
        mouse: CGPoint,
        visibleFrame: CGRect,
        width: CGFloat = defaultWidth,
        contentHeight: CGFloat,
        minHeight: CGFloat = minHeight,
        maxHeightRatio: CGFloat = maxHeightRatio
    ) -> CGRect {
        let margin: CGFloat = 8
        let maxW = max(240, visibleFrame.width - margin * 2)
        let w = min(width, maxW)
        let maxH = max(minHeight, floor(visibleFrame.height * maxHeightRatio))
        let h = min(max(ceil(contentHeight), minHeight), maxH)

        var x: CGFloat
        var y: CGFloat
        if let current {
            x = current.origin.x
            let topY = anchorTopY ?? current.maxY
            y = topY - h
        } else {
            x = mouse.x - w / 2
            y = mouse.y - h - 16
            if y < visibleFrame.minY + margin {
                y = mouse.y + 16
            }
        }

        x = min(max(x, visibleFrame.minX + margin), visibleFrame.maxX - w - margin)
        y = min(max(y, visibleFrame.minY + margin), visibleFrame.maxY - h - margin)
        return CGRect(x: floor(x), y: floor(y), width: w, height: h)
    }
}

/// Formats the app's version and build number from bundle metadata so users can always tell which build is running.
struct AppVersion: Equatable {
    let short: String
    let full: String

    static var current: AppVersion {
        let info = Bundle.main.infoDictionary
        return format(
            shortVersion: info?["CFBundleShortVersionString"] as? String,
            build: info?["CFBundleVersion"] as? String
        )
    }

    static func format(shortVersion: String?, build: String?) -> AppVersion {
        let ver = shortVersion?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let bld = build?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let short = ver.isEmpty ? "dev" : "v\(ver)"
        let full = bld.isEmpty ? short : "\(short) (\(bld))"
        return AppVersion(short: short, full: full)
    }
}

/// Independent background style for one surface (main window or quick panel).
struct SurfaceStyle: Codable, Equatable {
    var colorHex: String
    /// 0.0 (fully transparent) ... 1.0 (fully opaque).
    var opacity: Double
    var useBlur: Bool

    var clampedOpacity: Double { min(max(opacity, 0), 1) }

    init(colorHex: String, opacity: Double, useBlur: Bool) {
        self.colorHex = SurfaceStyle.normalizeHex(colorHex)
        self.opacity = min(max(opacity, 0), 1)
        self.useBlur = useBlur
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        colorHex = Self.normalizeHex(c.decode(.colorHex, or: "#0A0A0D"))
        opacity = min(max(c.decode(.opacity, or: 1.0), 0), 1)
        useBlur = c.decode(.useBlur, or: false)
    }

    static func normalizeHex(_ raw: String) -> String {
        let cleaned = raw.trimmingCharacters(in: .whitespacesAndNewlines).replacingOccurrences(of: "#", with: "").uppercased()
        guard cleaned.count == 6, UInt32(cleaned, radix: 16) != nil else { return "#0A0A0D" }
        return "#\(cleaned)"
    }

    static func rgbComponents(from hex: String) -> (r: Double, g: Double, b: Double) {
        let norm = normalizeHex(hex).dropFirst()
        let val = UInt32(norm, radix: 16) ?? 0x0A0A0D
        return (
            Double((val >> 16) & 0xFF) / 255.0,
            Double((val >> 8) & 0xFF) / 255.0,
            Double(val & 0xFF) / 255.0
        )
    }

    static func hexString(r: Double, g: Double, b: Double) -> String {
        let ri = Int(round(min(max(r, 0), 1) * 255))
        let gi = Int(round(min(max(g, 0), 1) * 255))
        let bi = Int(round(min(max(b, 0), 1) * 255))
        return String(format: "#%02X%02X%02X", ri, gi, bi)
    }
}

/// Independent appearance settings for the main window and quick panel, persisted in UserDefaults.
struct AppearanceSettings: Codable, Equatable {
    var mainWindow: SurfaceStyle
    var quickPanel: SurfaceStyle
    /// Disables live NSVisualEffectView blur on low-power machines.
    var highPerformanceMode: Bool
    /// Automatically closes the quick panel after the pointer leaves it.
    var autoCloseOnHoverExit: Bool
    /// Delay in seconds (1...15) before auto-closing after mouse leaves the quick panel.
    var autoCloseSeconds: Int
    /// Whether to display the live countdown badge in the quick panel header.
    var showAutoCloseCountdown: Bool

    var clampedAutoCloseSeconds: Int { min(max(autoCloseSeconds, 1), 15) }

    static let `default` = AppearanceSettings(
        mainWindow: SurfaceStyle(colorHex: "#0A0A0D", opacity: 1.0, useBlur: false),
        quickPanel: SurfaceStyle(colorHex: "#121218", opacity: 0.72, useBlur: true),
        highPerformanceMode: false,
        autoCloseOnHoverExit: true,
        autoCloseSeconds: 3,
        showAutoCloseCountdown: true
    )

    init(
        mainWindow: SurfaceStyle,
        quickPanel: SurfaceStyle,
        highPerformanceMode: Bool,
        autoCloseOnHoverExit: Bool = true,
        autoCloseSeconds: Int = 3,
        showAutoCloseCountdown: Bool = true
    ) {
        self.mainWindow = mainWindow
        self.quickPanel = quickPanel
        self.highPerformanceMode = highPerformanceMode
        self.autoCloseOnHoverExit = autoCloseOnHoverExit
        self.autoCloseSeconds = min(max(autoCloseSeconds, 1), 15)
        self.showAutoCloseCountdown = showAutoCloseCountdown
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let d = Self.default
        mainWindow = c.decode(.mainWindow, or: d.mainWindow)
        quickPanel = c.decode(.quickPanel, or: d.quickPanel)
        highPerformanceMode = c.decode(.highPerformanceMode, or: d.highPerformanceMode)
        autoCloseOnHoverExit = c.decode(.autoCloseOnHoverExit, or: d.autoCloseOnHoverExit)
        autoCloseSeconds = min(max(c.decode(.autoCloseSeconds, or: d.autoCloseSeconds), 1), 15)
        showAutoCloseCountdown = c.decode(.showAutoCloseCountdown, or: d.showAutoCloseCountdown)
    }
}
