import AppKit
import SwiftUI

/// Hone's look, adopted from the Dial reference (direction contract: .impeccable/surfaces/):
/// cool graphite grounds (mist in light mode), a lighter tone for text wells, hairline-ruled sections,
/// periwinkle markers, and one accent (AccentColor asset) for selection and each area's primary action.
/// Controls and navigation stay native; the signature move is `ScoreMeter`.
enum Theme {
    static let ground = dynamic(light: 0xF4F5F9, dark: 0x0A0A0D)
    /// Second neutral layer, for the output side.
    static let groundAlt = dynamic(light: 0xECEEF4, dark: 0x101015)
    /// Result wells: the brightest surface on screen, with clear contrast over deep-black ground.
    static let fieldFill = dynamic(light: 0xFFFFFF, dark: 0x1D1D25)
    /// Input wells, one step quieter than results.
    static let inputFill = dynamic(light: 0xF1F2F6, dark: 0x15151C)
    static let track = dynamic(light: 0xD9DCE5, dark: 0x2B2B34)
    static let hairline = Color.primary.opacity(0.13)
    /// Periwinkle markers (list dots, header dot). Decorative, never text.
    static let dot = dynamic(light: 0x7C89F5, dark: 0x8997FC)
    /// Secondary text. Fixed opacity keeps captions well above WCAG AA on pure/deep black.
    static let muted = Color.primary.opacity(0.76)
    static let fieldRadius: CGFloat = 12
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

    private static func rgb(_ hex: UInt32) -> Color { Color(nsColor: nsColor(hex)) }

    private static func nsColor(_ hex: UInt32) -> NSColor {
        NSColor(srgbRed: CGFloat(hex >> 16 & 0xFF) / 255, green: CGFloat(hex >> 8 & 0xFF) / 255,
                blue: CGFloat(hex & 0xFF) / 255, alpha: 1)
    }

    private static func dynamic(light: UInt32, dark: UInt32) -> Color {
        Color(nsColor: NSColor(name: nil) { appearance in
            nsColor(appearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua ? dark : light)
        })
    }
}

extension View {
    /// Text well; results use the default bright fill, inputs pass `Theme.inputFill`.
    func field(_ fill: Color = Theme.fieldFill) -> some View {
        let shape = RoundedRectangle(cornerRadius: Theme.fieldRadius, style: .continuous)
        return self.background(fill, in: shape)
            .overlay(shape.strokeBorder(Theme.hairline))
    }

    /// macOS draws text-field placeholders in a grey below WCAG AA and ignores styling them,
    /// so the hint is drawn in `Theme.muted` over an empty field instead.
    func placeholder(_ text: String, when isEmpty: Bool) -> some View {
        overlay(alignment: .leading) {
            if isEmpty {
                Text(text).foregroundStyle(Theme.muted).lineLimit(1)
                    .padding(.leading, 6).allowsHitTesting(false).accessibilityHidden(true)
            }
        }
    }

    /// Animates layout changes keyed on `value`, or not at all when Reduce Motion is on.
    func motion<V: Equatable>(_ value: V) -> some View {
        modifier(MotionModifier(value: value))
    }
}

private struct MotionModifier<V: Equatable>: ViewModifier {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let value: V

    func body(content: Content) -> some View {
        content.animation(reduceMotion ? nil : Theme.motion, value: value)
    }
}

/// Section rule: the hairline between Dial-style sections.
struct SectionRule: View {
    var body: some View { Divider().padding(.vertical, 18) }
}

/// A Dial row: muted label on the left, its value or control on the right.
struct OptionRow<Content: View>: View {
    let label: String
    @ViewBuilder let content: Content

    var body: some View {
        HStack(alignment: .firstTextBaseline) {
            Text(label).foregroundStyle(Theme.muted)
            Spacer(minLength: 12)
            content
        }
    }
}

/// Hone's signature: the prompt score as Dial's sunrise track. While the model works the track holds the
/// "before" score dimmed; when the "after" score lands, it sweeps up to it and a tick keeps the starting point.
struct ScoreMeter: View {
    let before: Int?
    let after: Int?
    var isRunning = false
    var compact = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private func fraction(_ v: Int?) -> CGFloat { CGFloat(min(max(v ?? 0, 0), 100)) / 100 }

    private var delta: String? {
        guard let b = before else { return nil }
        guard let a = after else { return "原分 \(b)" }
        return "原分 \(b)，\(a >= b ? "+" : "−")\(abs(a - b))"
    }

    var body: some View {
        VStack(alignment: .leading, spacing: compact ? 8 : 12) {
            HStack(alignment: .center, spacing: 8) {
                if compact { Text("评分").foregroundStyle(Theme.muted) } else { Text("评分").font(.headline) }
                Spacer()
                if isRunning { ProgressView().controlSize(.small) }
                if let d = delta { Text(d).font(.callout.monospacedDigit()).foregroundStyle(Theme.muted) }
                Text(after.map(String.init) ?? "–")
                    .font((compact ? Font.body : .title3).weight(.semibold).monospacedDigit())
                    .contentTransition(.numericText())
                    .frame(minWidth: compact ? 30 : 40)
                    .padding(.horizontal, 10).padding(.vertical, compact ? 2 : 4)
                    .background(Theme.fieldFill, in: RoundedRectangle(cornerRadius: 9, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 9, style: .continuous).strokeBorder(Theme.hairline))
            }
            track.frame(height: compact ? 12 : 20)
        }
        .animation(reduceMotion ? nil : .smooth(duration: 0.7), value: after)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("提示词评分")
        .accessibilityValue(after.map { a in "\(a) 分（满分 100）" + (before.map { "，由 \($0) 分提升" } ?? "") }
                            ?? before.map { "优化前 \($0) 分（满分 100）" } ?? "评分中")
    }

    private var track: some View {
        GeometryReader { geo in
            let w = geo.size.width, h = geo.size.height
            let fill = fraction(after ?? before)
            ZStack(alignment: .leading) {
                ZStack(alignment: .leading) {
                    Capsule().fill(Theme.track)
                    ForEach(1..<10) { i in
                        if CGFloat(i) / 10 > fill + 0.02 {
                            Circle().fill(Theme.muted.opacity(0.4)).frame(width: 4, height: 4)
                                .position(x: w * CGFloat(i) / 10, y: h / 2)
                        }
                    }
                    LinearGradient(gradient: Theme.sunrise, startPoint: .leading, endPoint: .trailing)
                        .mask(alignment: .leading) { Rectangle().frame(width: w * fill) }
                        .opacity(after == nil ? 0.45 : 1)
                    if let b = before, after != nil {
                        Capsule().fill(Color.black.opacity(0.32)).frame(width: 2, height: h * 0.5)
                            .position(x: w * fraction(b), y: h / 2)
                    }
                }
                .clipShape(Capsule())
                .overlay(Capsule().strokeBorder(Theme.hairline))
                if after != nil || before != nil {
                    RoundedRectangle(cornerRadius: 3, style: .continuous)
                        .fill(Color.white)
                        .frame(width: 7, height: h + 6)
                        .shadow(color: .black.opacity(0.25), radius: 1.5, y: 0.5)
                        .position(x: min(max(w * fill, 3.5), w - 3.5), y: h / 2)
                }
            }
        }
    }
}

// MARK: - 中文界面文案映射（不改动持久化 rawValue 与模型英文指令）

extension AIAction {
    var zhName: String {
        guard builtIn else { return name }
        switch id {
        case "improve-prompt": return "优化提示词"
        case "rewrite": return "润色改写"
        case "proofread": return "纠错校对"
        case "concise": return "精简压缩"
        case "professional": return "专业正式"
        case "friendly": return "友好自然"
        case "summarize": return "提炼摘要"
        case "explain": return "通俗解释"
        case "translate-en": return "翻译为英文"
        case "reply": return "草拟回复"
        default: return name
        }
    }

    var zhDescription: String {
        guard builtIn else { return instruction }
        switch id {
        case "improve-prompt": return "将草稿改写为清晰、结构化、高质量的提示词"
        case "rewrite": return "理顺结构与表达，保持原意与作者语气"
        case "proofread": return "仅修正拼写、语法与标点错误，不改变原意"
        case "concise": return "去除冗余与废话，保留全部核心要点"
        case "professional": return "改写为清晰、自信、适合职场沟通的语气"
        case "friendly": return "改写为温和、亲切、自然的日常语气"
        case "summarize": return "用简短要点提炼核心信息，结论前置"
        case "explain": return "用浅显直白的语言简明解释这段内容"
        case "translate-en": return "翻译为地道自然的英文并保留原有格式"
        case "reply": return "以你的口吻起草简短友好的回复"
        default: return instruction
        }
    }
}

extension HistoryItem {
    var zhActionName: String {
        if let builtIn = AIAction.builtIns.first(where: { $0.id == actionID }) {
            return builtIn.zhName
        }
        return actionName
    }

    var zhTitle: String {
        draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? "未命名" : title
    }
}

extension TargetModel {
    var zhName: String {
        switch self {
        case .claude: return "Claude"
        case .gpt: return "GPT"
        case .gemini: return "Gemini"
        case .generic: return "通用大模型"
        case .codingAgent: return "编程助手"
        case .image: return "生图模型"
        }
    }
}

extension Depth {
    var zhName: String {
        switch self {
        case .light: return "轻度"
        case .standard: return "标准"
        case .thorough: return "生产级"
        }
    }
}

extension Technique {
    var zhName: String {
        switch self {
        case .role: return "角色设定"
        case .context: return "背景与动机"
        case .successCriteria: return "成功标准"
        case .structure: return "结构与标签"
        case .examples: return "示例参考"
        case .reasoning: return "分步思考"
        case .outputFormat: return "输出格式"
        case .edgeCases: return "边界情况"
        case .variables: return "变量模板"
        }
    }

    var zhInstruction: String {
        switch self {
        case .role: return "为模型设定贴合任务的专家角色。"
        case .context: return "补充背景和动机，帮助模型准确泛化。"
        case .successCriteria: return "明确好结果的标准与评判方式。"
        case .structure: return "用清晰分段或标签隔开指令、背景、数据和示例。"
        case .examples: return "补充 1–3 组多样且界限清晰的输入输出示例。"
        case .reasoning: return "要求模型在给最终答案前先分步思考或制定计划。"
        case .outputFormat: return "明确指定输出格式、结构与篇幅。"
        case .edgeCases: return "覆盖常见边界情况及信息缺失时的处理策略。"
        case .variables: return "将可变输入转为 {{VARIABLE}} 占位符，便于复用。"
        }
    }
}

extension ProviderKind {
    var zhLabel: String {
        switch self {
        case .claudeCode: return "Claude 订阅（通过 Claude Code）"
        case .codex: return "ChatGPT 订阅（通过 Codex CLI）"
        case .geminiCLI: return "Google 账号（通过 Gemini CLI）"
        case .anthropic: return "Anthropic API 密钥"
        case .openAICompatible: return "OpenAI 兼容接口（OpenAI、OpenRouter、Ollama…）"
        }
    }

    var zhShortLabel: String {
        switch self {
        case .claudeCode: return "Claude Code"
        case .codex: return "Codex"
        case .geminiCLI: return "Gemini CLI"
        case .anthropic: return "Anthropic API"
        case .openAICompatible: return "OpenAI 兼容"
        }
    }
}

extension HotKeyPreset {
    var zhLabel: String {
        self == .off ? "已关闭" : label
    }
}

extension ModelPreset {
    var zhLabel: String {
        switch id {
        case "claude-sonnet-5-5": return "Claude Sonnet 5.5 — 均衡"
        case "claude-opus-5-5": return "Claude Opus 5.5 — 最佳质量"
        case "claude-haiku-5-5": return "Claude Haiku 5.5 — 最快"
        default: return label
        }
    }
}

// MARK: - Custom surface background (color + opacity + optional frosted glass blur)

extension Color {
    init(hex: String) {
        let c = SurfaceStyle.rgbComponents(from: hex)
        self.init(.sRGB, red: c.r, green: c.g, blue: c.b, opacity: 1)
    }

    var hexString: String {
        guard let ns = NSColor(self).usingColorSpace(.sRGB) else { return "#0A0A0D" }
        return SurfaceStyle.hexString(r: ns.redComponent, g: ns.greenComponent, b: ns.blueComponent)
    }
}

/// Native macOS behind-window frosted glass view.
struct VisualEffectBackdrop: NSViewRepresentable {
    var material: NSVisualEffectView.Material = .hudWindow

    func makeNSView(context: Context) -> NSVisualEffectView {
        let v = NSVisualEffectView()
        v.blendingMode = .behindWindow
        v.state = .active
        v.material = material
        return v
    }

    func updateNSView(_ nsView: NSVisualEffectView, context: Context) {
        if nsView.material != material { nsView.material = material }
    }
}

/// Renders a configurable surface background: optional live frosted glass blur + tinted color at custom opacity.
struct SurfaceBackground: View {
    let style: SurfaceStyle
    let highPerformanceMode: Bool
    var material: NSVisualEffectView.Material = .hudWindow

    var body: some View {
        ZStack {
            if style.useBlur && !highPerformanceMode {
                VisualEffectBackdrop(material: material)
            }
            Color(hex: style.colorHex).opacity(style.clampedOpacity)
        }
    }
}
