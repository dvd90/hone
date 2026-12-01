import AppKit
import SwiftUI
import UniformTypeIdentifiers

struct ContentView: View {
    @EnvironmentObject var state: AppState
    @Environment(\.openWindow) private var openWindow
    @State private var columnVisibility: NavigationSplitViewVisibility = .detailOnly

    /// Right-hand output pane stays collapsed until the user runs an action or opens a history item.
    private var showsOutput: Bool {
        state.isRunning || !state.raw.isEmpty || state.errorMessage != nil
    }

    private var showsSidebar: Bool {
        columnVisibility != .detailOnly
    }

    var body: some View {
        NavigationSplitView(columnVisibility: $columnVisibility) {
            HistorySidebar()
                .navigationSplitViewColumnWidth(min: 220, ideal: 240, max: 280)
        } detail: {
            Group {
                if showsOutput {
                    HSplitView {
                        InputPane().frame(minWidth: 320, idealWidth: 400)
                        OutputPane().frame(minWidth: 380)
                    }
                } else {
                    InputPane().frame(minWidth: 300, maxWidth: .infinity)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            // Independent customizable main-window background (deep near-black by default).
            .background(
                SurfaceBackground(style: state.appearance.mainWindow,
                                  highPerformanceMode: state.appearance.highPerformanceMode,
                                  material: .underWindowBackground)
                    .ignoresSafeArea()
            )
            .toolbarBackground(.hidden, for: .windowToolbar)
        }
        .navigationSplitViewStyle(.balanced)
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button { state.reset() } label: { Label("新建", systemImage: "square.and.pencil") }
                    .help("新建（⌘N）")
            }
        }
        .onAppear {
            state.openMainWindow = { openWindow(id: "main") }
            applyMainWindowAppearance()
            if !showsOutput { snapCompactInitialWindowIfNeeded() }
        }
        .onChange(of: showsOutput) {
            resizeMainWindow(animate: true)
        }
        .onChange(of: showsSidebar) {
            // Apply immediately without animation so NSSplitView lays out the sidebar at full width
            // instead of sliding it partially off the left edge when expanding from a narrow window.
            resizeMainWindow(animate: false)
        }
        .onChange(of: state.appearance) {
            applyMainWindowAppearance()
        }
    }

    private func applyMainWindowAppearance() {
        DispatchQueue.main.async {
            guard let window = NSApp.windows.first(where: { $0.canBecomeMain }) else { return }
            let style = state.appearance.mainWindow
            let needsTransparency = style.clampedOpacity < 0.995 || (style.useBlur && !state.appearance.highPerformanceMode)
            window.isOpaque = !needsTransparency
            window.backgroundColor = needsTransparency ? .clear : NSColor(Color(hex: style.colorHex))
        }
    }

    /// Avoids macOS restoring a stale oversized window when launching with no active output.
    private func snapCompactInitialWindowIfNeeded() {
        DispatchQueue.main.async {
            guard let window = NSApp.windows.first(where: { $0.canBecomeMain && $0.isVisible }),
                  !showsSidebar, window.frame.width > 640 else { return }
            var frame = window.frame
            frame.size = NSSize(width: 460, height: min(frame.height, 540))
            window.setFrame(frame, display: true, animate: false)
        }
    }

    /// Keeps the main window wide enough for whichever panes (sidebar + input + output) are visible,
    /// running asynchronously outside AppKit's display cycle.
    private func resizeMainWindow(animate: Bool) {
        let sidebar = showsSidebar
        let output = showsOutput
        DispatchQueue.main.async {
            guard let window = NSApp.windows.first(where: { $0.canBecomeMain && $0.isVisible }) else { return }
            let screenFrame = (window.screen ?? NSScreen.main)?.visibleFrame ?? NSRect(x: 0, y: 0, width: 1440, height: 900)
            let desiredWidth: CGFloat
            switch (sidebar, output) {
            case (false, false): desiredWidth = 460
            case (true, false):  desiredWidth = 720
            case (false, true):  desiredWidth = 920
            case (true, true):   desiredWidth = 1160
            }
            let targetWidth = min(desiredWidth, screenFrame.width - 24)
            var frame = window.frame
            guard abs(targetWidth - frame.width) >= 12 else { return }
            frame.size.width = targetWidth
            if frame.maxX > screenFrame.maxX - 12 {
                frame.origin.x = max(screenFrame.minX + 12, screenFrame.maxX - frame.size.width - 12)
            }
            window.setFrame(frame, display: true, animate: animate)
        }
    }
}

// MARK: - Sidebar

struct HistorySidebar: View {
    @EnvironmentObject var state: AppState

    var body: some View {
        List(selection: Binding(
            get: { state.currentID },
            set: { id in
                if let id, id != state.currentID, let item = state.history.first(where: { $0.id == id }) {
                    state.open(item)
                }
            })) {
            Section("历史记录") {
                ForEach(state.history) { item in
                    VStack(alignment: .leading, spacing: 3) {
                        Text(item.zhTitle).lineLimit(2).font(.body.weight(.medium))
                        HStack(spacing: 4) {
                            if let r = item.result, let b = r.scoreBefore, let a = r.scoreAfter {
                                Text("\(b)→\(a)").monospacedDigit().fixedSize()
                            } else {
                                Text(item.zhActionName).lineLimit(1)
                            }
                            Spacer(minLength: 6)
                            Text(item.date.formatted(.relative(presentation: .named, unitsStyle: .narrow)))
                                .lineLimit(1).fixedSize()
                        }
                        .font(.caption)
                        .foregroundStyle(Theme.muted)
                    }
                    .padding(.vertical, 3)
                    .tag(item.id)
                    .contextMenu {
                        Button("复制结果") { state.copy(item.output) }
                        Button("删除", role: .destructive) { state.delete(item) }
                    }
                }
            }
        }
        .overlay {
            if state.history.isEmpty { ContentUnavailableView("暂无历史记录", systemImage: "clock") }
        }
        .safeAreaInset(edge: .bottom) {
            VStack(spacing: 0) {
                Divider()
                HStack {
                    Text("Hone \(AppVersion.current.full)")
                        .font(.caption2)
                        .foregroundStyle(Theme.muted)
                    Spacer()
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 6)
            }
            .background(.bar)
        }
    }
}

// MARK: - Input

struct InputPane: View {
    @EnvironmentObject var state: AppState
    @State private var choosingFiles = false

    private var isPrompt: Bool { state.selectedAction.kind == .promptEngineer }

    /// Picking another action by hand starts fresh. Opening history or "Open in App" sets the action
    /// programmatically and must keep the loaded result, so clearing lives here, not in an onChange.
    private var actionSelection: Binding<String> {
        Binding(get: { state.selectedActionID }, set: { id in
            guard id != state.selectedActionID else { return }
            state.selectedActionID = id
            state.clearOutput()
        })
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            VStack(alignment: .leading, spacing: 12) {
                HStack(spacing: 8) {
                    Picker("动作", selection: actionSelection) {
                        ForEach(state.actions) { a in Label(a.zhName, systemImage: a.icon).tag(a.id) }
                    }
                    .labelsHidden()
                    .fixedSize()
                    Spacer()
                    Text("\(state.draft.count) 字").font(.caption.monospacedDigit()).foregroundStyle(Theme.muted)
                    Button("粘贴") { state.pasteDraft() }.controlSize(.small)
                }

                ZStack(alignment: .topLeading) {
                    TextEditor(text: $state.draft)
                        .font(isPrompt ? .system(.body, design: .monospaced) : .body)
                        .scrollContentBackground(.hidden)
                        .padding(8)
                    if state.draft.isEmpty {
                        Text(isPrompt ? "粘贴或输入需要优化的提示词…" : "粘贴或输入需要处理的文本…")
                            .font(isPrompt ? .system(.body, design: .monospaced) : .body)
                            .foregroundStyle(Theme.muted)
                            .padding(.horizontal, 13)
                            .padding(.vertical, 8)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .allowsHitTesting(false)
                    }
                }
                .field(Theme.inputFill)
                .frame(minHeight: 110, maxHeight: .infinity)
            }
            .padding(12)

            Divider()
            Group {
                if isPrompt { promptOptions }
                else {
                    Text(state.selectedAction.zhDescription)
                        .font(.callout).foregroundStyle(Theme.muted)
                        .fixedSize(horizontal: false, vertical: true)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
            .padding(12)

            Divider()
            HStack(spacing: 10) {
                if state.isRunning {
                    ProgressView().controlSize(.small)
                    Button("停止") { state.cancel() }
                }
                Text(state.providerSettings.kind.zhShortLabel).font(.caption).foregroundStyle(Theme.muted)
                Spacer()
                Button { state.run() } label: {
                    Label(isPrompt ? "优化提示词" : state.selectedAction.zhName, systemImage: state.selectedAction.icon)
                        .padding(.horizontal, 4)
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.regular)
                .help("运行（⌘↩）")
                .disabled(state.draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || state.isRunning)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 10)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
    }

    private var promptOptions: some View {
        VStack(alignment: .leading, spacing: 12) {
            contextSection
            OptionRow(label: "目标模型") {
                Picker("目标模型", selection: $state.target) {
                    ForEach(TargetModel.allCases) { Text($0.zhName).tag($0) }
                }
                .labelsHidden()
                .frame(width: 170)
            }
            OptionRow(label: "优化深度") {
                Picker("优化深度", selection: $state.depth) {
                    ForEach(Depth.allCases) { Text($0.zhName).tag($0) }
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                .fixedSize()
            }
            VStack(alignment: .leading, spacing: 8) {
                OptionRow(label: "提示技巧") {
                    if state.techniques.isEmpty {
                        Text("自动").font(.callout).foregroundStyle(Theme.muted)
                    } else {
                        Button("清空（\(state.techniques.count)）") { state.techniques.removeAll() }
                            .buttonStyle(.link).controlSize(.small)
                    }
                }
                FlowLayout(spacing: 6) {
                    ForEach(Technique.allCases) { t in
                        Toggle(isOn: Binding(
                            get: { state.techniques.contains(t) },
                            set: { on in if on { state.techniques.insert(t) } else { state.techniques.remove(t) } })) {
                            Label(t.zhName, systemImage: t.icon)
                        }
                        .toggleStyle(.button)
                        .buttonBorderShape(.capsule)
                        .controlSize(.small)
                        .help(t.zhInstruction)
                    }
                }
            }
        }
    }
}

extension InputPane {
    /// Profile, per-run notes, attached files, vault notes and the source app: what Improve Prompt knows about the situation.
    var contextSection: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 8) {
                Text("上下文").foregroundStyle(Theme.muted)
                Spacer(minLength: 12)
                if state.contextProfiles.isEmpty {
                    SettingsLink { Text("添加配置…") }
                        .buttonStyle(.link).controlSize(.small)
                        .help("在「设置 → 上下文」中保存可复用的个人或项目背景说明")
                } else {
                    Picker("上下文配置", selection: $state.contextProfileID) {
                        Text("不使用配置").tag(UUID?.none)
                        ForEach(state.contextProfiles) { Text($0.name).tag(Optional($0.id)) }
                    }
                    .labelsHidden()
                    .frame(maxWidth: 170)
                    .help("每次优化提示词时自动附带的个人或项目背景")
                }
                Button { choosingFiles = true } label: { Image(systemName: "paperclip") }
                    .help("添加文本文件附件（或直接拖放到此处）")
                    .accessibilityLabel("添加附件")
            }
            TextField("上下文", text: $state.notes, prompt: Text(""), axis: .vertical)
                .lineLimit(1...6)
                .textFieldStyle(.roundedBorder)
                .placeholder("补充项目背景、目标读者、限制条件或示例…", when: state.notes.isEmpty)
                .accessibilityHint("本次运行的补充背景：项目、受众、约束条件或示例")
            if !state.sourceApp.isEmpty || !state.attachments.isEmpty || !state.vaultNotes.isEmpty {
                FlowLayout(spacing: 6) {
                    if !state.sourceApp.isEmpty {
                        ContextChip(title: state.sourceApp, icon: "macwindow") { state.sourceApp = "" }
                    }
                    ForEach(state.attachments) { file in
                        ContextChip(title: file.name, icon: "doc.text") { state.removeAttachment(file) }
                    }
                    ForEach(state.vaultNotes) { note in
                        ContextChip(title: note.name, icon: "book.closed") { state.removeVaultNote(note) }
                    }
                }
            }
        }
        // Vault notes follow the draft, debounced so typing doesn't rescan the vault on every key.
        .task(id: [state.draft, state.notes, state.sourceApp, state.obsidianVault, "\(state.obsidianMinScore)",
                   state.selectedProfile?.text ?? ""]) {
            try? await Task.sleep(for: .milliseconds(400))
            if !Task.isCancelled { await state.refreshVaultNotes() }
        }
        .fileImporter(isPresented: $choosingFiles, allowedContentTypes: [.data], allowsMultipleSelection: true) { result in
            if case .success(let urls) = result { state.attach(urls) }
        }
        .dropDestination(for: URL.self) { urls, _ in
            state.attach(urls.filter(\.isFileURL))
            return true
        }
    }
}

/// A removable context item: a file, a vault note or the app the user came from.
struct ContextChip: View {
    let title: String
    let icon: String
    let onRemove: () -> Void

    var body: some View {
        HStack(spacing: 4) {
            Image(systemName: icon).foregroundStyle(Theme.muted)
            Text(title).lineLimit(1).truncationMode(.middle)
            Button(action: onRemove) { Image(systemName: "xmark.circle.fill") }
                .buttonStyle(.borderless)
                .foregroundStyle(Theme.muted)
                .accessibilityLabel("移除 \(title)")
        }
        .font(.caption)
        .padding(.horizontal, 8).padding(.vertical, 3)
        .frame(maxWidth: 280, alignment: .leading)
        .background(Theme.fieldFill, in: Capsule())
        .overlay(Capsule().strokeBorder(Theme.hairline))
        .help(title)
    }
}

/// Lays children out left to right and wraps like text (used for the technique chips).
struct FlowLayout: Layout {
    var spacing: CGFloat = 6

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        Self.arrange(subviews.map { $0.sizeThatFits(.unspecified) }, width: proposal.width ?? .infinity, spacing: spacing).size
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let origins = Self.arrange(subviews.map { $0.sizeThatFits(.unspecified) }, width: bounds.width, spacing: spacing).origins
        for (view, p) in zip(subviews, origins) {
            view.place(at: CGPoint(x: bounds.minX + p.x, y: bounds.minY + p.y), proposal: .unspecified)
        }
    }
}

// MARK: - Output

struct OutputPane: View {
    @EnvironmentObject var state: AppState

    var body: some View {
        Group {
            if state.raw.isEmpty && !state.isRunning && state.errorMessage == nil {
                ContentUnavailableView("暂无内容", systemImage: state.selectedAction.icon,
                                       description: Text("在左侧输入或粘贴文字后按 ⌘↩ 开始运行。\n提示：在任意应用中选中文字并按 \(state.hotKey.zhLabel) 即可呼出快捷面板。"))
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                ScrollView {
                    VStack(alignment: .leading, spacing: 0) {
                        if let e = state.errorMessage { ErrorBanner(message: e).padding(.bottom, 18) }
                        if state.isRunning || !state.raw.isEmpty {   // a bare error shows no empty result block
                            if state.selectedAction.kind == .promptEngineer {
                                PromptReport(r: state.result ?? .empty)
                            } else {
                                OutputBlock(title: state.selectedAction.zhName, text: state.output, monospaced: false)
                            }
                        }
                        if !state.isRunning && !state.output.isEmpty {
                            SectionRule()
                            RefineBox()
                        }
                    }
                    .padding(20)
                    .motion(layoutKey)
                }
            }
        }
        .background(Theme.groundAlt)
    }

    /// Changes only when a section appears or disappears, so streamed text isn't animated chunk by chunk.
    private var layoutKey: [Bool] {
        let r = state.result ?? .empty
        return [state.isRunning, state.errorMessage == nil, r.diagnosis.isEmpty, r.changes.isEmpty, r.followUps.isEmpty]
    }
}

struct ErrorBanner: View {
    let message: String

    var body: some View {
        // Red only on the icon: red body text on a light surface fails WCAG AA.
        Label {
            Text(message).textSelection(.enabled).fixedSize(horizontal: false, vertical: true)
        } icon: {
            Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(.red)
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.red.opacity(0.08), in: RoundedRectangle(cornerRadius: Theme.fieldRadius, style: .continuous))
    }
}

/// Score first (the signature meter), then the improved prompt, which is what the user came for.
/// Questions follow because answering them re-runs it.
struct PromptReport: View {
    @EnvironmentObject var state: AppState
    let r: ForgeResult

    var body: some View {
        ScoreMeter(before: r.scoreBefore, after: r.scoreAfter, isRunning: state.isRunning)
        SectionRule()
        OutputBlock(title: "优化后的提示词", text: r.improvedPrompt, monospaced: true)
        if !r.followUps.isEmpty && !state.isRunning {
            SectionRule()
            QuestionsSection(r: r)
        }
        if !r.diagnosis.isEmpty {
            SectionRule()
            BulletSection(title: "原有问题诊断", items: r.diagnosis)
        }
        if !r.changes.isEmpty {
            SectionRule()
            BulletSection(title: "改动说明", items: r.changes)
        }
    }
}

struct OutputBlock: View {
    @EnvironmentObject var state: AppState
    let title: String
    let text: String
    let monospaced: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 8) {
                Text(title).font(.headline)
                if state.isRunning && state.selectedAction.kind != .promptEngineer { ProgressView().controlSize(.small) }
                Spacer()
                Button("作为输入") { state.useOutputAsDraft() }
                    .buttonStyle(.borderless)
                    .foregroundStyle(Theme.muted)
                    .disabled(text.isEmpty || state.isRunning)
                Button { state.copy(text) } label: {
                    Label(state.justCopied ? "已复制" : "复制", systemImage: state.justCopied ? "checkmark" : "doc.on.doc")
                        .contentTransition(.symbolEffect(.replace))
                }
                .buttonStyle(.borderedProminent)
                .keyboardShortcut("c", modifiers: [.command, .shift])
                .disabled(text.isEmpty)
            }
            Text(text.isEmpty ? "…" : text)
                .font(monospaced ? .system(.body, design: .monospaced) : .body)
                .lineSpacing(3)
                .textSelection(.enabled)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(14)
                .field()
        }
    }
}

struct RefineBox: View {
    @EnvironmentObject var state: AppState

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("继续微调").font(.headline)
            HStack {
                TextField("继续微调", text: $state.feedback, prompt: Text(""))
                    .textFieldStyle(.roundedBorder)
                    .placeholder("例如：“更简短”、“输出 JSON”、“语气更正式”", when: state.feedback.isEmpty)
                    .onSubmit { state.refine() }
                Button("微调") { state.refine() }
                    .disabled(state.feedback.trimmingCharacters(in: .whitespaces).isEmpty)
            }
        }
    }
}

struct BulletSection: View {
    let title: String
    let items: [String]

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(title).font(.headline)
            ForEach(Array(items.enumerated()), id: \.offset) { _, item in
                HStack(alignment: .firstTextBaseline, spacing: 10) {
                    Text(Image(systemName: "circle.fill")).font(.system(size: 6)).baselineOffset(2)
                        .foregroundStyle(Theme.dot)
                        .accessibilityHidden(true)
                    Text(item).textSelection(.enabled).fixedSize(horizontal: false, vertical: true)
                }
            }
        }
    }
}

/// Assumptions the model made, each correctable (or questions on history items from before assumptions).
struct QuestionsSection: View {
    @EnvironmentObject var state: AppState
    let r: ForgeResult

    private var correcting: Bool { !r.assumptions.isEmpty }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(correcting ? "默认假设" : "可进一步明确的问题").font(.headline)
            if correcting {
                Text("上方提示词基于以下假设生成，如有不符可直接纠正并重新运行。")
                    .font(.callout).foregroundStyle(Theme.muted)
            }
            ForEach(r.followUps, id: \.self) { q in
                VStack(alignment: .leading, spacing: 6) {
                    Text(q).fixedSize(horizontal: false, vertical: true)
                    TextField(correcting ? "纠正说明" : "你的回答", text: Binding(
                        get: { state.answers[q, default: ""] },
                        set: { state.answers[q] = $0 }), prompt: Text(""))
                        .textFieldStyle(.roundedBorder)
                        .placeholder(correcting ? "纠正说明（可选）" : "你的回答（可选）",
                                     when: state.answers[q, default: ""].isEmpty)
                        .accessibilityLabel(correcting ? "纠正假设：\(q)" : "回答问题：\(q)")
                }
            }
            Button(correcting ? "按纠正内容重新生成" : "结合回答重新生成") { state.submitAnswers() }
                .disabled(state.answers.values.allSatisfy { $0.trimmingCharacters(in: .whitespaces).isEmpty })
        }
    }
}
