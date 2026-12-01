import AppKit
import Combine
import SwiftUI

struct SettingsView: View {
    var body: some View {
        VStack(spacing: 0) {
            TabView {
                ProviderSettingsView().tabItem { Label("模型服务", systemImage: "bolt.horizontal") }
                ActionsSettingsView().tabItem { Label("动作", systemImage: "square.grid.2x2") }
                ContextSettingsView().tabItem { Label("上下文", systemImage: "person.text.rectangle") }
                AppearanceSettingsView().tabItem { Label("外观", systemImage: "paintbrush") }
                ShortcutSettingsView().tabItem { Label("快捷键", systemImage: "keyboard") }
            }
            Divider()
            HStack {
                Text("Hone \(AppVersion.current.full)")
                    .font(.caption)
                    .foregroundStyle(Theme.muted)
                Spacer()
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 6)
            .background(Theme.ground)
        }
        .frame(width: 600, height: 544)
    }
}

// MARK: - Provider

struct ProviderSettingsView: View {
    @EnvironmentObject var state: AppState
    @State private var anthropicKey = Keychain.load(.anthropic) ?? ""
    @State private var openAIKey = Keychain.load(.openAI) ?? ""
    @State private var testResult: String?
    @State private var testing = false

    var body: some View {
        Form {
            Section {
                Picker("服务来源", selection: $state.providerSettings.kind) {
                    ForEach(ProviderKind.allCases) { Text($0.zhLabel).tag($0) }
                }
                .pickerStyle(.radioGroup)
            } footer: {
                Text("订阅模式直接通过本机已登录的官方 CLI 运行，无需额外 API 密钥，用量计入你的现有订阅。")
                    .font(.caption).foregroundStyle(Theme.muted)
                    .multilineTextAlignment(.leading)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }

            Section(state.providerSettings.kind.zhShortLabel) { details }

            Section {
                HStack {
                    Button("测试连接") {
                        Task {
                            testing = true
                            testResult = nil
                            testResult = await state.testConnection()
                            testing = false
                        }
                    }
                    .disabled(testing)
                    if testing { ProgressView().controlSize(.small) }
                    if let t = testResult {
                        Text(t).font(.caption).foregroundStyle(.primary).lineLimit(3).textSelection(.enabled)
                    }
                }
            }
        }
        .formStyle(.grouped)
        .textFieldStyle(.roundedBorder)
        .scrollContentBackground(.hidden)
        .background(Theme.ground)
        .onChange(of: state.providerSettings.kind) { testResult = nil }
    }

    private func modelHint(_ text: String) -> some View {
        Text(text).font(.caption).foregroundStyle(Theme.muted)
    }

    @ViewBuilder private var details: some View {
        switch state.providerSettings.kind {
        case .claudeCode:
            CLIStatusRow(name: "claude", loginHint: "在终端运行一次 `claude` 并使用 Claude Pro/Max 账号登录。")
            TextField("模型", text: $state.providerSettings.claudeCodeModel, prompt: Text(""))
            modelHint("留空使用默认模型，也可输入 sonnet、opus、haiku 或完整模型 ID。")
        case .codex:
            CLIStatusRow(name: "codex", loginHint: "在终端运行 `codex login` 并登录 ChatGPT。注：Codex 不支持流式输出，结果会一次性返回。")
            TextField("模型", text: $state.providerSettings.codexModel, prompt: Text(""))
            modelHint("留空使用 Codex 默认模型。")
        case .geminiCLI:
            CLIStatusRow(name: "gemini", loginHint: "在终端运行一次 `gemini` 并选择「Login with Google」。")
            TextField("模型", text: $state.providerSettings.geminiModel, prompt: Text(""))
            modelHint("留空使用 Gemini CLI 默认模型。")
        case .anthropic:
            HStack {
                Button("导入本地网关 (~/.claude/settings.json)") {
                    importLocalClaudeGateway(asOpenAI: false)
                }
                .controlSize(.small)
                Button("恢复官方地址") {
                    state.providerSettings.anthropicBaseURL = AnthropicProvider.defaultBaseURL
                }
                .controlSize(.small)
            }
            TextField("接口地址 (Base URL)", text: $state.providerSettings.anthropicBaseURL)
            SecureField("API 密钥 / Token", text: $anthropicKey)
                .onChange(of: anthropicKey) { Keychain.save(anthropicKey, for: .anthropic) }
            Picker("模型", selection: $state.providerSettings.anthropicModel) {
                ForEach(ModelPreset.all) { Text($0.zhLabel).tag($0.id) }
                if !ModelPreset.all.contains(where: { $0.id == state.providerSettings.anthropicModel }) {
                    Text(state.providerSettings.anthropicModel).tag(state.providerSettings.anthropicModel)
                }
            }
            TextField("自定义模型 ID", text: $state.providerSettings.anthropicModel)
            Link("前往 console.anthropic.com 获取密钥", destination: URL(string: "https://console.anthropic.com/settings/keys")!)
                .font(.caption)
        case .openAICompatible:
            HStack {
                ForEach(OpenAICompatibleProvider.presets, id: \.url) { p in
                    Button(p.name) { state.providerSettings.openAIBaseURL = p.url }.controlSize(.small)
                }
            }
            Button("导入本地网关 (~/.claude/settings.json)") {
                importLocalClaudeGateway(asOpenAI: true)
            }
            .controlSize(.small)
            TextField("接口地址 (Base URL)", text: $state.providerSettings.openAIBaseURL)
            SecureField("API 密钥（本地服务可留空）", text: $openAIKey)
                .onChange(of: openAIKey) { Keychain.save(openAIKey, for: .openAI) }
            TextField("模型 ID", text: $state.providerSettings.openAIModel, prompt: Text(""))
            modelHint("必填：服务商提供的模型名称。")
        }
    }

    private func importLocalClaudeGateway(asOpenAI: Bool) {
        let url = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(".claude/settings.json")
        guard let data = try? Data(contentsOf: url),
              let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let env = root["env"] as? [String: Any],
              let rawBase = env["ANTHROPIC_BASE_URL"] as? String, !rawBase.isEmpty else {
            testResult = "✗ 未在 ~/.claude/settings.json 中找到 ANTHROPIC_BASE_URL"
            return
        }
        var base = rawBase.trimmingCharacters(in: .whitespacesAndNewlines)
        while base.hasSuffix("/") { base.removeLast() }
        let token = (env["ANTHROPIC_AUTH_TOKEN"] as? String) ?? (env["ANTHROPIC_API_KEY"] as? String) ?? ""
        let rawModel = (env["ANTHROPIC_SMALL_FAST_MODEL"] as? String)
            ?? (env["ANTHROPIC_DEFAULT_SONNET_MODEL"] as? String)
            ?? ""
        let model = rawModel.split(separator: "[").first.map(String.init) ?? rawModel

        if asOpenAI {
            state.providerSettings.openAIBaseURL = base.hasSuffix("/v1") ? base : base + "/v1"
            if !model.isEmpty { state.providerSettings.openAIModel = model }
            if !token.isEmpty {
                openAIKey = token
                Keychain.save(token, for: .openAI)
            }
        } else {
            state.providerSettings.anthropicBaseURL = base
            if !model.isEmpty { state.providerSettings.anthropicModel = model }
            if !token.isEmpty {
                anthropicKey = token
                Keychain.save(token, for: .anthropic)
            }
        }
        testResult = "✓ 已导入本地网关 \(base)" + (model.isEmpty ? "" : "（模型：\(model)）")
    }
}

struct CLIStatusRow: View {
    let name: String
    let loginHint: String
    @State private var path: String?
    @State private var checked = false

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 6) {
                if !checked {
                    ProgressView().controlSize(.small)
                    Text("正在查找 `\(name)`…")
                } else if let path {
                    Image(systemName: "checkmark.circle.fill").foregroundStyle(.green)
                    Text(path).font(.caption.monospaced()).textSelection(.enabled)
                } else {
                    Image(systemName: "xmark.octagon.fill").foregroundStyle(.red)
                    Text("在 PATH 中未找到 `\(name)`")
                }
            }
            Text(.init(loginHint)).font(.caption).foregroundStyle(Theme.muted)
        }
        .task(id: name) {
            checked = false
            path = await ShellEnvironment.shared.locate(name)?.path
            checked = true
        }
    }
}

// MARK: - Actions

struct ActionsSettingsView: View {
    @EnvironmentObject var state: AppState
    @State private var editing: AIAction?

    var body: some View {
        let ordered = state.orderedAllActions
        let visibleTopIDs = Set(state.quickPanelActions.prefix(QuickPanelLogic.preloadLimit).map(\.id))

        VStack(alignment: .leading, spacing: 0) {
            List {
                Section {
                    ForEach(Array(ordered.enumerated()), id: \.element.id) { idx, a in
                        row(a, index: idx, total: ordered.count, isPreloaded: visibleTopIDs.contains(a.id))
                    }
                    .onMove { source, dest in
                        state.moveActions(from: source, to: dest)
                    }
                } header: {
                    HStack {
                        Text("提示词与动作优先级（可拖拽或点箭头调整，前 3 个启用项自动预运行）")
                        Spacer()
                        if !state.customActionOrder.isEmpty {
                            Text("已自定义排序").font(.caption2).foregroundStyle(Color.accentColor)
                        }
                    }
                }
            }
            HStack {
                Button { editing = state.addCustomAction() } label: { Label("新增自定义动作", systemImage: "plus") }
                if !state.customActionOrder.isEmpty {
                    Button("恢复自动排序") { state.resetActionOrder() }
                }
                Spacer()
                Text(state.customActionOrder.isEmpty
                     ? "当前按「AI回复提炼」置顶 + 使用频率自动排序"
                     : "已按自定义顺序排序")
                    .font(.caption).foregroundStyle(Theme.muted)
            }
            .padding(12)
        }
        .scrollContentBackground(.hidden)
        .background(Theme.ground)
        .sheet(item: $editing) { a in
            ActionEditor(action: a) { updated in
                state.updateCustomAction(updated)
                editing = nil
            } onDelete: {
                state.deleteCustomAction(a)
                editing = nil
            }
        }
    }

    private func row(_ a: AIAction, index: Int, total: Int, isPreloaded: Bool) -> some View {
        HStack(spacing: 8) {
            Toggle(isOn: Binding(
                get: { !state.hiddenActionIDs.contains(a.id) },
                set: { on in if on { state.hiddenActionIDs.remove(a.id) } else { state.hiddenActionIDs.insert(a.id) } })) {
                HStack(spacing: 6) {
                    Label(a.zhName, systemImage: a.icon)
                    if isPreloaded {
                        Text("预运行")
                            .font(.caption2)
                            .padding(.horizontal, 5)
                            .padding(.vertical, 1)
                            .background(Color.accentColor.opacity(0.15), in: Capsule())
                            .foregroundStyle(Color.accentColor)
                    }
                }
            }
            Spacer(minLength: 4)
            Text(a.zhDescription).font(.caption).foregroundStyle(Theme.muted).lineLimit(1).frame(maxWidth: 160, alignment: .trailing)
            if !a.builtIn {
                Button("编辑") { editing = a }.controlSize(.small)
            }
            HStack(spacing: 2) {
                Button { state.pinActionToTop(id: a.id) } label: {
                    Image(systemName: "arrow.up.to.line").font(.caption)
                }
                .buttonStyle(.borderless)
                .disabled(index == 0)
                .help("置顶为首项")
                .accessibilityLabel("置顶 \(a.zhName)")

                Button { state.moveAction(id: a.id, by: -1) } label: {
                    Image(systemName: "chevron.up").font(.caption)
                }
                .buttonStyle(.borderless)
                .disabled(index == 0)
                .help("上移")
                .accessibilityLabel("上移 \(a.zhName)")

                Button { state.moveAction(id: a.id, by: 1) } label: {
                    Image(systemName: "chevron.down").font(.caption)
                }
                .buttonStyle(.borderless)
                .disabled(index >= total - 1)
                .help("下移")
                .accessibilityLabel("下移 \(a.zhName)")
            }
            .foregroundStyle(Theme.muted)
        }
    }
}

struct ActionEditor: View {
    @State var action: AIAction
    let onSave: (AIAction) -> Void
    let onDelete: () -> Void

    private let icons = ["sparkles", "text.quote", "envelope", "bubble.left", "doc.text", "tag", "hammer",
                         "chart.bar", "megaphone", "graduationcap", "hare", "theatermasks"]

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("自定义动作").font(.headline)
            TextField("名称", text: $action.name).textFieldStyle(.roundedBorder)
            HStack(spacing: 6) {
                ForEach(icons, id: \.self) { i in
                    Button { action.icon = i } label: { Image(systemName: i).frame(width: 22, height: 22) }
                        .buttonStyle(.bordered)
                        .buttonBorderShape(.circle)
                        .tint(action.icon == i ? .accentColor : .secondary)
                }
            }
            Text("指令：希望对选中文字做什么处理？").font(.subheadline)
            TextEditor(text: $action.instruction)
                .font(.body)
                .scrollContentBackground(.hidden)
                .padding(6)
                .frame(minHeight: 120)
                .field(Theme.inputFill)
            Text("示例：“将这段内容改写为一条小红书风格的精简文案，不超过 120 字。”")
                .font(.caption).foregroundStyle(Theme.muted)
            HStack {
                Button("删除", role: .destructive, action: onDelete)
                Spacer()
                Button("保存") { onSave(action) }
                    .keyboardShortcut(.defaultAction)
                    .disabled(action.name.trimmingCharacters(in: .whitespaces).isEmpty ||
                              action.instruction.trimmingCharacters(in: .whitespaces).isEmpty)
            }
        }
        .padding(20)
        .frame(width: 520)
    }
}

// MARK: - Context

struct ContextSettingsView: View {
    @EnvironmentObject var state: AppState
    @State private var editing: ContextProfile?
    @State private var vaults: [String] = []
    @State private var choosingVault = false

    var body: some View {
        Form {
            Section {
                if state.contextProfiles.isEmpty {
                    Text("上下文配置用于为「优化提示词」提供可复用的个人或项目背景（技术栈、受众、规范等），让结果更贴合实际场景。")
                        .font(.callout).foregroundStyle(Theme.muted)
                        .fixedSize(horizontal: false, vertical: true)
                }
                ForEach(state.contextProfiles) { p in
                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(p.name)
                            Text(p.text.isEmpty ? "空" : p.text).font(.caption).foregroundStyle(Theme.muted).lineLimit(1)
                        }
                        Spacer()
                        Button("编辑") { editing = p }.controlSize(.small)
                    }
                }
                Button { editing = state.addProfile() } label: { Label("新增配置", systemImage: "plus") }
            } header: {
                Text("背景配置")
            }

            Section {
                Picker("默认使用", selection: $state.contextProfileID) {
                    Text("不使用配置").tag(UUID?.none)
                    ForEach(state.contextProfiles) { Text($0.name).tag(Optional($0.id)) }
                }
                .disabled(state.contextProfiles.isEmpty)
                Toggle("附带当前来源应用与窗口标题", isOn: $state.includeSourceApp)
            } footer: {
                Text("所选配置会同时用于主窗口与快捷面板，也可按次切换。使用快捷键呼出时还会附带来源应用与窗口标题（如「Xcode — AppState.swift」），并支持运行前手动移除。")
                    .font(.caption).foregroundStyle(Theme.muted)
                    .multilineTextAlignment(.leading)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }

            Section {
                Picker("知识库", selection: $state.obsidianVault) {
                    Text("关闭").tag("")
                    ForEach(vaults, id: \.self) { Text(URL(fileURLWithPath: $0).lastPathComponent).tag($0) }
                }
                Button("选择 Obsidian 仓库目录…") { choosingVault = true }
                if !state.obsidianVault.isEmpty {
                    Slider(value: $state.obsidianMinScore, in: 0.5...2) {
                        Text("匹配灵敏度")
                    } minimumValueLabel: {
                        Text("更多").font(.caption)
                    } maximumValueLabel: {
                        Text("更精准").font(.caption)
                    }
                }
            } header: {
                Text("Obsidian")
            } footer: {
                Text("开启后，「优化提示词」会自动引用相关笔记（[[双链]]、当前打开的笔记及最多 3 篇高相关笔记），以标签形式展示且可随时移除。不会读取 Obsidian 排除目录，历史记录也不保存笔记正文。")
                    .font(.caption).foregroundStyle(Theme.muted)
                    .multilineTextAlignment(.leading)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .formStyle(.grouped)
        .scrollContentBackground(.hidden)
        .background(Theme.ground)
        .onAppear { vaults = Obsidian.choices(current: state.obsidianVault) }
        .onChange(of: state.obsidianVault) { vaults = Obsidian.choices(current: state.obsidianVault) }
        .fileImporter(isPresented: $choosingVault, allowedContentTypes: [.folder]) { result in
            if case .success(let url) = result { state.obsidianVault = url.path }
        }
        .sheet(item: $editing) { p in
            ProfileEditor(profile: p) { updated in
                state.updateProfile(updated)
                editing = nil
            } onDelete: {
                state.deleteProfile(p)
                editing = nil
            }
        }
    }
}

struct ProfileEditor: View {
    @State var profile: ContextProfile
    let onSave: (ContextProfile) -> Void
    let onDelete: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("上下文配置").font(.headline)
            TextField("名称", text: $profile.name).textFieldStyle(.roundedBorder)
            Text("希望「优化提示词」了解哪些背景？").font(.subheadline)
            TextEditor(text: $profile.text)
                .font(.body)
                .scrollContentBackground(.hidden)
                .padding(6)
                .frame(minHeight: 160)
                .field(Theme.inputFill)
            Text("示例：“我是一名 Swift 开发者，当前项目是 macOS SwiftUI 应用 Hone，使用 SwiftPM 构建，提示词主要用于 Claude Code。”")
                .font(.caption).foregroundStyle(Theme.muted)
                .fixedSize(horizontal: false, vertical: true)
            HStack {
                Button("删除", role: .destructive, action: onDelete)
                Spacer()
                Button("保存") { onSave(profile) }
                    .keyboardShortcut(.defaultAction)
                    .disabled(profile.name.trimmingCharacters(in: .whitespaces).isEmpty)
            }
        }
        .padding(20)
        .frame(width: 520)
    }
}

// MARK: - Appearance (independent Main Window & Quick Panel backgrounds)

struct AppearanceSettingsView: View {
    @EnvironmentObject var state: AppState

    private let mainPresets: [(name: String, hex: String)] = [
        ("纯黑", "#000000"),
        ("深黑", "#0A0A0D"),
        ("石墨", "#1F1F23"),
        ("雾白", "#F4F5F9"),
    ]

    private let panelPresets: [(name: String, hex: String)] = [
        ("深黑", "#0A0A0D"),
        ("墨灰", "#121218"),
        ("深蓝灰", "#141824"),
        ("浅雾", "#F4F5F9"),
    ]

    var body: some View {
        Form {
            surfaceSection(
                title: "主界面背景",
                footer: "默认采用深黑背景，减少长时间使用的视觉疲劳；透明度支持 0%–100%。",
                style: $state.appearance.mainWindow,
                presets: mainPresets
            )

            surfaceSection(
                title: "快捷回复界面背景",
                footer: "与主界面独立配置；推荐 60%–80% 透明度搭配毛玻璃模糊，既可透出下层内容又保证卡片清晰可读。",
                style: $state.appearance.quickPanel,
                presets: panelPresets
            )

            Section("性能与交互") {
                Toggle("高性能模式（关闭实时毛玻璃模糊，降低渲染开销）", isOn: $state.appearance.highPerformanceMode)
                Toggle("鼠标移出快捷面板后自动关闭（移回自动取消）", isOn: $state.appearance.autoCloseOnHoverExit)
                if state.appearance.autoCloseOnHoverExit {
                    HStack(spacing: 10) {
                        Text("自动关闭倒计时")
                        Slider(
                            value: Binding(
                                get: { Double(state.appearance.clampedAutoCloseSeconds) },
                                set: { state.appearance.autoCloseSeconds = Int(round($0)) }
                            ),
                            in: 1...15,
                            step: 1
                        )
                        Text("\(state.appearance.clampedAutoCloseSeconds) 秒")
                            .font(.caption.monospacedDigit())
                            .foregroundStyle(Theme.muted)
                            .frame(width: 38, alignment: .trailing)
                    }
                    Toggle("在快捷面板标题栏显示倒计时", isOn: $state.appearance.showAutoCloseCountdown)
                }
                HStack {
                    Button("恢复默认外观") { state.resetAppearance() }
                    Spacer()
                }
            }
        }
        .formStyle(.grouped)
        .scrollContentBackground(.hidden)
        .background(Theme.ground)
    }

    private func surfaceSection(
        title: String,
        footer: String,
        style: Binding<SurfaceStyle>,
        presets: [(name: String, hex: String)]
    ) -> some View {
        Section {
            ColorPicker("背景颜色", selection: Binding(
                get: { Color(hex: style.wrappedValue.colorHex) },
                set: { style.wrappedValue.colorHex = $0.hexString }
            ), supportsOpacity: false)

            HStack(spacing: 6) {
                Text("快速预设").font(.caption).foregroundStyle(Theme.muted)
                Spacer()
                ForEach(presets, id: \.hex) { preset in
                    Button {
                        style.wrappedValue.colorHex = preset.hex
                    } label: {
                        HStack(spacing: 4) {
                            Circle()
                                .fill(Color(hex: preset.hex))
                                .frame(width: 10, height: 10)
                                .overlay(Circle().strokeBorder(Theme.hairline))
                            Text(preset.name).font(.caption)
                        }
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.small)
                }
            }

            HStack(spacing: 10) {
                Text("透明度")
                Slider(value: style.opacity, in: 0...1, step: 0.01)
                Text("\(Int(round(style.wrappedValue.clampedOpacity * 100)))%")
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(Theme.muted)
                    .frame(width: 38, alignment: .trailing)
            }

            Toggle("启用毛玻璃模糊", isOn: style.useBlur)
                .disabled(state.appearance.highPerformanceMode)
        } header: {
            Text(title)
        } footer: {
            Text(footer)
                .font(.caption).foregroundStyle(Theme.muted)
                .multilineTextAlignment(.leading)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}

// MARK: - Shortcut & permissions

struct ShortcutSettingsView: View {
    @EnvironmentObject var state: AppState
    @State private var trusted = SelectionBridge.isTrusted
    private let timer = Timer.publish(every: 1.5, on: .main, in: .common).autoconnect()

    var body: some View {
        Form {
            Section {
                Picker("快捷面板快捷键", selection: $state.hotKey) {
                    ForEach(HotKeyPreset.allCases) { Text($0.zhLabel).tag($0) }
                }
            } footer: {
                Text("在任意应用中选中文字并按快捷键，即可直接选用预运行结果进行替换或复制。")
                    .font(.caption).foregroundStyle(Theme.muted)
                    .multilineTextAlignment(.leading)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }

            Section("辅助功能权限") {
                HStack {
                    Image(systemName: trusted ? "checkmark.circle.fill" : "exclamationmark.circle.fill")
                        .foregroundStyle(trusted ? .green : .orange)
                    Text(trusted ? "已授权：Hone 可以读取选区并将结果直接替换回原应用。"
                                 : "需要授权以读取选区并支持「替换」回填；未授权时快捷键将读取剪贴板内容。")
                        .fixedSize(horizontal: false, vertical: true)
                }
                if !trusted {
                    HStack {
                        Button("请求授权") { SelectionBridge.requestTrust() }
                        Button("打开系统设置") { SelectionBridge.openAccessibilitySettings() }
                    }
                }
            }

            Section("右键服务菜单") {
                Text("选中文字后右键 → 服务 → **Hone：快捷操作**，将直接弹出面板并自动预运行最常用的 3 个动作，点选即可替换或复制。你也可以为该服务单独设置系统快捷键。")
                    .font(.caption).foregroundStyle(Theme.muted)
                    .fixedSize(horizontal: false, vertical: true)
                HStack {
                    Button("打开键盘快捷键设置") {
                        if let url = URL(string: "x-apple.systempreferences:com.apple.Keyboard-Settings.extension") {
                            NSWorkspace.shared.open(url)
                        }
                    }
                    Button("刷新右键服务") {
                        NSUpdateDynamicServices()
                    }
                    Button("测试快捷面板") {
                        let sample = NSPasteboard.general.string(forType: .string)?.trimmingCharacters(in: .whitespacesAndNewlines)
                        let text = (sample?.isEmpty == false ? sample! : "帮我润色一下这段项目周报，让重点更突出、表达更简洁。")
                        state.quickPanel.present(text: text, canReplace: false, autoRun: nil)
                    }
                }
            }
        }
        .formStyle(.grouped)
        .scrollContentBackground(.hidden)
        .background(Theme.ground)
        .onReceive(timer) { _ in trusted = SelectionBridge.isTrusted }
    }
}
