import AppKit
import SwiftUI

/// A floating panel that can take keyboard focus without activating the app,
/// so the app you were typing in stays frontmost for "Replace".
final class KeyablePanel: NSPanel {
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }
}

/// Per-action execution state inside the quick panel.
struct ActionPreview: Equatable {
    enum Status: Equatable { case idle, running, done, failed(String) }

    var status: Status = .idle
    var raw = ""
    var output = ""
    var sentMessage: ChatMessage?
    var recorded = false
}

@MainActor
final class QuickPanelController: ObservableObject {
    @Published var sourceText = ""
    /// Where the user came from ("App — Window title"), sent as Improve Prompt context; removable in the panel.
    @Published var source = ""
    /// Obsidian notes for this text, found in the background after the panel opens; removable chips.
    @Published var vaultNotes: [Attachment] = []
    @Published var canReplace = false
    /// Actions ordered by usage frequency (with recency fallback), snapshotted on open so the list stays stable.
    @Published var orderedActions: [AIAction] = []
    /// Live pre-run and on-demand results keyed by `AIAction.id`.
    @Published var previews: [String: ActionPreview] = [:]
    /// Actions currently expanded in-place to show their full output inside the current list.
    @Published var inlineExpandedIDs: Set<String> = []
    @Published var showMoreActions = false
    @Published var copiedActionID: String?
    /// Remaining seconds before auto-close after mouse leaves the panel; nil when hovered or inactive.
    @Published var autoCloseRemaining: Int?

    weak var state: AppState?
    private(set) var panel: KeyablePanel?
    private var hostingView: NSHostingView<AnyView>?
    private var previousApp: NSRunningApplication?
    private var lastExternalApp: NSRunningApplication?
    private var workspaceObserver: NSObjectProtocol?
    private var previewTasks: [String: Task<Void, Never>] = [:]
    private var notesTask: Task<Void, Never>?
    private var copyResetTask: Task<Void, Never>?
    private var autoCloseTask: Task<Void, Never>?
    private var resizeWorkItem: DispatchWorkItem?

    static let autoCloseDelaySeconds: Double = 3.0
    private var closeObserver: NSObjectProtocol?
    private var removedNotes: Set<String> = []
    private var sessionID = UUID()
    private var anchoredTopY: CGFloat?

    init() {
        if let front = NSWorkspace.shared.frontmostApplication,
           front.bundleIdentifier != Bundle.main.bundleIdentifier {
            lastExternalApp = front
        }
        workspaceObserver = NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didActivateApplicationNotification,
            object: nil,
            queue: .main
        ) { [weak self] note in
            guard let app = note.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication,
                  app.bundleIdentifier != Bundle.main.bundleIdentifier else { return }
            Task { @MainActor in self?.lastExternalApp = app }
        }
    }

    var pinnedActions: [AIAction] { QuickPanelLogic.splitActions(orderedActions).pinned }
    var otherActions: [AIAction] { QuickPanelLogic.splitActions(orderedActions).others }

    func preview(for action: AIAction) -> ActionPreview {
        previews[action.id] ?? ActionPreview()
    }

    // MARK: Entry points

    /// Hotkey: grab the current selection in whatever app is frontmost.
    func presentFromSelection() async {
        let front = NSWorkspace.shared.frontmostApplication
        if let front, front.bundleIdentifier != Bundle.main.bundleIdentifier {
            previousApp = front
            lastExternalApp = front
        } else {
            previousApp = lastExternalApp
        }
        let source = state?.includeSourceApp == true ? SelectionBridge.sourceDescription(of: previousApp) : ""
        if !SelectionBridge.isTrusted { SelectionBridge.requestTrust() }
        let captured = await SelectionBridge.captureSelection()
        present(text: captured.text, canReplace: captured.fromSelection, autoRun: nil, source: source)
    }

    /// Services menu / clipboard: text is handed to us directly.
    func present(text: String, canReplace: Bool, autoRun actionID: String?, source: String = "") {
        if previousApp == nil || previousApp?.bundleIdentifier == Bundle.main.bundleIdentifier {
            let front = NSWorkspace.shared.frontmostApplication
            if let front, front.bundleIdentifier != Bundle.main.bundleIdentifier {
                previousApp = front
                lastExternalApp = front
            } else {
                previousApp = lastExternalApp
            }
        }
        cancelAllTasks()
        sessionID = UUID()

        sourceText = text
        self.source = source
        self.canReplace = canReplace && SelectionBridge.isTrusted
        var ranked = state?.quickPanelActions ?? []
        if let id = actionID, let idx = ranked.firstIndex(where: { $0.id == id }), idx > 0 {
            let chosen = ranked.remove(at: idx)
            ranked.insert(chosen, at: 0)
        }
        orderedActions = ranked
        previews = [:]
        inlineExpandedIDs = []
        showMoreActions = false
        copiedActionID = nil
        removedNotes = []
        anchoredTopY = nil

        findVaultNotes()
        showPanel()

        if let id = actionID, let action = state?.allActions.first(where: { $0.id == id }) {
            inlineExpandedIDs.insert(action.id)
            startRun(for: action, userInitiated: true)
        } else {
            preloadTopActions()
        }
    }

    /// Looks up vault notes for this text in the background (again when the profile changes); chips appear when done.
    func findVaultNotes() {
        let text = sourceText, source = source, removed = removedNotes, session = sessionID
        vaultNotes = []
        notesTask?.cancel()
        notesTask = Task { [weak self] in
            guard let found = await self?.state?.relevantNotes(text: text, notes: "", source: source, excluding: removed),
                  !Task.isCancelled, let self, self.sessionID == session else { return }
            self.vaultNotes = found.filter { !self.removedNotes.contains($0.name) }
        }
    }

    func removeVaultNote(_ note: Attachment) {
        removedNotes.insert(note.name)
        vaultNotes.removeAll { $0.name == note.name }
    }

    func handleProfileChange() {
        findVaultNotes()
        // Re-run any preloaded prompt-engineer card so its output reflects the newly chosen profile.
        for action in pinnedActions where action.kind == .promptEngineer {
            startRun(for: action, userInitiated: false)
        }
    }

    // MARK: Execution & selection

    /// Pre-runs the top 3 actions concurrently so their optimized outputs are ready to select directly.
    private func preloadTopActions() {
        guard !sourceText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return }
        for action in pinnedActions {
            startRun(for: action, userInitiated: false)
        }
    }

    func startRun(for action: AIAction, userInitiated: Bool) {
        guard let state else { return }
        let trimmed = sourceText.trimmingCharacters(in: .whitespacesAndNewlines)
        previewTasks[action.id]?.cancel()
        previewTasks[action.id] = nil

        guard !trimmed.isEmpty else {
            previews[action.id] = ActionPreview(status: .failed("未检测到文本，请先选中或复制文本后再试。"))
            return
        }

        let provider: LLMProvider
        do { provider = try state.makeProvider(state.providerSettings) } catch {
            previews[action.id] = ActionPreview(status: .failed(error.localizedDescription))
            return
        }

        // Exactly the note chips on screen: a lookup still running (or a Services auto-run) adds no notes,
        // so nothing reaches the provider that the user didn't see.
        let message = ActionEngine.firstMessage(action: action, text: trimmed,
                                                options: state.panelOptions(source: source, vaultNotes: vaultNotes))
        let system = ActionEngine.system(for: action)
        let session = sessionID
        previews[action.id] = ActionPreview(status: .running, raw: "", output: "", sentMessage: message, recorded: false)

        if userInitiated {
            state.recordActionUsage(action.id)
        }

        previewTasks[action.id] = Task { [weak self] in
            var raw = ""
            var lastUIUpdate = ContinuousClock.now
            do {
                for try await chunk in provider.stream(system: system, messages: [message], maxTokens: 8000) {
                    raw += chunk
                    guard let self, self.sessionID == session else { return }
                    let now = ContinuousClock.now
                    // Coalesce high-frequency streamed chunks (~20 fps) so 3 concurrent preloads stay smooth.
                    if now - lastUIUpdate >= .milliseconds(50) || self.previews[action.id]?.output.isEmpty == true {
                        lastUIUpdate = now
                        var current = self.previews[action.id] ?? ActionPreview(sentMessage: message)
                        current.status = .running
                        current.raw = raw
                        current.output = QuickPanelLogic.displayOutput(action: action, raw: raw)
                        self.previews[action.id] = current
                    }
                }
                guard let self, self.sessionID == session else { return }
                let final = QuickPanelLogic.displayOutput(action: action, raw: raw)
                var current = self.previews[action.id] ?? ActionPreview(sentMessage: message)
                current.raw = raw
                current.output = final
                if final.isEmpty {
                    current.status = .failed("模型未返回可用内容，请重试。")
                } else {
                    current.status = .done
                    if userInitiated && !current.recorded {
                        current.recorded = true
                        self.state?.recordHistory(action: action, draft: trimmed, raw: raw, conversation: [message], notes: "")
                    }
                }
                self.previews[action.id] = current
            } catch {
                guard let self, self.sessionID == session else { return }
                if error is CancellationError || (error as? URLError)?.code == .cancelled { return }
                var current = self.previews[action.id] ?? ActionPreview(sentMessage: message)
                current.status = .failed(error.localizedDescription)
                self.previews[action.id] = current
            }
        }
    }

    /// Direct click or number shortcut on an action: applies immediately if ready,
    /// otherwise expands it in-place (starting it if needed).
    func use(_ action: AIAction) {
        let current = preview(for: action)
        if current.status == .done, !current.output.isEmpty {
            recordSelectionIfNeeded(for: action)
            if canReplace {
                replace(current.output)
            } else {
                copyText(current.output, actionID: action.id)
            }
            return
        }
        toggleInlineExpand(action, forceExpand: true)
    }

    /// Expands or collapses an action card right inside the current panel without switching views.
    func toggleInlineExpand(_ action: AIAction, forceExpand: Bool = false) {
        if !forceExpand && inlineExpandedIDs.contains(action.id) {
            inlineExpandedIDs.remove(action.id)
            return
        }
        inlineExpandedIDs.insert(action.id)
        let current = preview(for: action)
        switch current.status {
        case .idle, .failed:
            startRun(for: action, userInitiated: true)
        case .running, .done:
            break
        }
    }

    func copyOutput(for action: AIAction) {
        let current = preview(for: action)
        guard !current.output.isEmpty else { return }
        recordSelectionIfNeeded(for: action)
        copyText(current.output, actionID: action.id)
    }

    func replaceOutput(for action: AIAction) {
        let current = preview(for: action)
        guard !current.output.isEmpty else { return }
        recordSelectionIfNeeded(for: action)
        if !SelectionBridge.isTrusted {
            SelectionBridge.requestTrust()
            copyText(current.output, actionID: action.id)
            return
        }
        replace(current.output)
    }

    func openInApp(_ action: AIAction) {
        guard let state else { return }
        let current = preview(for: action)
        guard let message = current.sentMessage else { return }
        recordSelectionIfNeeded(for: action)
        state.load(action: action, draft: sourceText, raw: current.raw, message: message, source: source)
        close()
        state.showMainWindow()
    }

    func close() {
        cancelAllTasks()
        panel?.orderOut(nil)
    }

    private func recordSelectionIfNeeded(for action: AIAction) {
        guard let state else { return }
        var current = preview(for: action)
        guard !current.recorded else { return }
        current.recorded = true
        previews[action.id] = current
        state.recordActionUsage(action.id)
        let trimmed = sourceText.trimmingCharacters(in: .whitespacesAndNewlines)
        if !current.raw.isEmpty, let message = current.sentMessage {
            state.recordHistory(action: action, draft: trimmed, raw: current.raw, conversation: [message], notes: "")
        }
    }

    private func copyText(_ text: String, actionID: String) {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(text, forType: .string)
        copiedActionID = actionID
        copyResetTask?.cancel()
        copyResetTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(1.2))
            guard !Task.isCancelled else { return }
            if self?.copiedActionID == actionID { self?.copiedActionID = nil }
        }
    }

    private func replace(_ text: String) {
        let app = previousApp ?? lastExternalApp
        close()
        Task { await SelectionBridge.paste(text, into: app) }
    }

    /// Starts the configured auto-close countdown when the pointer leaves the quick panel,
    /// and cancels it immediately if the pointer moves back in.
    func setPanelHovered(_ hovering: Bool) {
        autoCloseTask?.cancel()
        autoCloseTask = nil
        autoCloseRemaining = nil
        guard !hovering, let appearance = state?.appearance, appearance.autoCloseOnHoverExit else { return }
        let totalSeconds = appearance.clampedAutoCloseSeconds
        let session = sessionID
        autoCloseRemaining = totalSeconds
        autoCloseTask = Task { [weak self] in
            var remaining = totalSeconds
            while remaining > 0 {
                try? await Task.sleep(for: .seconds(1))
                guard !Task.isCancelled, let self, self.sessionID == session else { return }
                remaining -= 1
                self.autoCloseRemaining = remaining > 0 ? remaining : nil
            }
            guard !Task.isCancelled, let self, self.sessionID == session else { return }
            if self.panel?.isVisible == true {
                self.close()
            }
        }
    }

    private func cancelAllTasks() {
        for task in previewTasks.values { task.cancel() }
        previewTasks.removeAll()
        notesTask?.cancel()
        notesTask = nil
        autoCloseTask?.cancel()
        autoCloseTask = nil
        autoCloseRemaining = nil
        resizeWorkItem?.cancel()
        resizeWorkItem = nil
    }

    // MARK: Window management (crash-safe adaptive sizing outside AppKit's constraint pass)

    private func showPanel() {
        guard let state else { return }
        if panel == nil {
            let p = KeyablePanel(
                contentRect: NSRect(x: 0, y: 0, width: QuickPanelLogic.defaultWidth, height: 320),
                styleMask: [.titled, .closable, .fullSizeContentView, .nonactivatingPanel],
                backing: .buffered, defer: false
            )
            p.titleVisibility = .hidden
            p.titlebarAppearsTransparent = true
            p.isMovableByWindowBackground = true
            p.isOpaque = false
            p.backgroundColor = .clear
            p.hasShadow = true
            p.level = .floating
            p.hidesOnDeactivate = false
            p.isReleasedWhenClosed = false
            p.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
            p.standardWindowButton(.miniaturizeButton)?.isHidden = true
            p.standardWindowButton(.zoomButton)?.isHidden = true

            // Wrap NSHostingView inside a plain NSView container instead of setting
            // `panel.contentViewController = NSHostingController(...)`. When NSHostingView
            // is the direct `window.contentView`, SwiftUI's `windowDidLayout()` calls
            // `updateAnimatedWindowSize(_:)` inside AppKit's display cycle on macOS 26,
            // triggering `_postWindowNeedsUpdateConstraints` SIGABRT crashes.
            let container = NSView(frame: NSRect(x: 0, y: 0, width: QuickPanelLogic.defaultWidth, height: 320))
            container.autoresizingMask = [.width, .height]

            let host = NSHostingView(rootView: AnyView(QuickPanelView(c: self).environmentObject(state)))
            host.sizingOptions = []
            host.safeAreaRegions = []
            host.translatesAutoresizingMaskIntoConstraints = true
            host.autoresizingMask = [.width, .height]
            host.frame = container.bounds
            container.addSubview(host)

            p.contentView = container
            hostingView = host

            closeObserver = NotificationCenter.default.addObserver(
                forName: NSWindow.willCloseNotification, object: p, queue: .main
            ) { [weak self] _ in
                Task { @MainActor in self?.cancelAllTasks() }
            }
            panel = p
        }
        guard let panel else { return }

        let mouse = NSEvent.mouseLocation
        let screen = NSScreen.screens.first { NSMouseInRect(mouse, $0.frame, false) } ?? NSScreen.main
        let visibleFrame = screen?.visibleFrame ?? NSRect(x: 0, y: 0, width: 1280, height: 800)
        let initialHeight = measuredContentHeight() ?? 320
        let frame = QuickPanelLogic.panelFrame(
            current: nil,
            anchorTopY: nil,
            mouse: mouse,
            visibleFrame: visibleFrame,
            width: QuickPanelLogic.defaultWidth,
            contentHeight: initialHeight
        )
        anchoredTopY = frame.maxY
        panel.setFrame(frame, display: true, animate: false)
        panel.orderFrontRegardless()
        panel.makeKeyAndOrderFront(nil)
    }

    private func measuredContentHeight() -> CGFloat? {
        guard let host = hostingView else { return nil }
        let size = host.fittingSize
        return size.height.isFinite && size.height > 0 ? size.height : nil
    }

    /// Coalesces SwiftUI content-height changes and resizes the panel asynchronously
    /// outside AppKit's display cycle so constraint passes can never loop.
    func updatePanelHeight(_ contentHeight: CGFloat) {
        guard contentHeight.isFinite, contentHeight > 0 else { return }
        resizeWorkItem?.cancel()
        let work = DispatchWorkItem { [weak self] in
            guard let self, let panel = self.panel else { return }
            let screen = panel.screen ?? NSScreen.main
            let visibleFrame = screen?.visibleFrame ?? NSRect(x: 0, y: 0, width: 1280, height: 800)
            let target = QuickPanelLogic.panelFrame(
                current: panel.frame,
                anchorTopY: self.anchoredTopY ?? panel.frame.maxY,
                mouse: NSEvent.mouseLocation,
                visibleFrame: visibleFrame,
                width: QuickPanelLogic.defaultWidth,
                contentHeight: contentHeight
            )
            guard abs(target.height - panel.frame.height) >= 4
                    || abs(target.origin.y - panel.frame.origin.y) >= 4 else { return }
            panel.setFrame(target, display: true, animate: false)
        }
        resizeWorkItem = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.03, execute: work)
    }
}

private struct QuickPanelHeightKey: PreferenceKey {
    static var defaultValue: CGFloat = 0
    static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) {
        let next = nextValue()
        if next > 0 { value = next }
    }
}

// MARK: - Views

struct QuickPanelView: View {
    @ObservedObject var c: QuickPanelController
    @EnvironmentObject var state: AppState

    var body: some View {
        // Putting `panelContent` inside a ScrollView with `.fixedSize(horizontal: false, vertical: true)`
        // ensures SwiftUI ALWAYS measures its true uncrushed natural height (reported via QuickPanelHeightKey
        // to adapt the panel height), while gracefully scrolling if content ever exceeds the screen cap.
        ScrollView(.vertical) {
            panelContent
                .padding(.horizontal, 14)
                .padding(.bottom, 14)
                .padding(.top, 6)
                .frame(width: QuickPanelLogic.defaultWidth, alignment: .topLeading)
                .fixedSize(horizontal: false, vertical: true)
                .background(
                    GeometryReader { proxy in
                        Color.clear.preference(key: QuickPanelHeightKey.self, value: proxy.size.height)
                    }
                )
        }
        .scrollIndicators(.automatic)
        .frame(width: QuickPanelLogic.defaultWidth)
        .frame(maxHeight: .infinity, alignment: .top)
        .background(
            SurfaceBackground(style: state.appearance.quickPanel,
                              highPerformanceMode: state.appearance.highPerformanceMode,
                              material: .hudWindow)
        )
        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(Theme.hairline))
        .onHover { c.setPanelHovered($0) }
        .onPreferenceChange(QuickPanelHeightKey.self) { c.updatePanelHeight($0) }
        .background(Button("") { c.close() }.keyboardShortcut(.cancelAction).opacity(0))
        .onChange(of: state.contextProfileID) { c.handleProfileChange() }
    }

    private var panelContent: some View {
        VStack(alignment: .leading, spacing: 10) {
            headerRow
            sourceStrip

            if !state.contextProfiles.isEmpty || !c.source.isEmpty || !c.vaultNotes.isEmpty {
                promptContextRow
            }

            Divider()

            compactListView
        }
    }

    private var headerRow: some View {
        HStack(spacing: 6) {
            Circle().fill(Theme.dot).frame(width: 7, height: 7)
            Text("Hone").font(.headline)
            Text(AppVersion.current.short)
                .font(.caption2.monospacedDigit())
                .foregroundStyle(Theme.muted)
            Spacer()
            if state.appearance.showAutoCloseCountdown, let secs = c.autoCloseRemaining {
                Text("\(secs)s 后关闭")
                    .font(.caption2.monospacedDigit())
                    .foregroundStyle(Theme.muted)
                    .padding(.horizontal, 6)
                    .padding(.vertical, 2)
                    .background(Theme.inputFill.opacity(0.85), in: Capsule())
            }
            Text(state.providerSettings.kind.zhShortLabel)
                .font(.caption)
                .foregroundStyle(Theme.muted)
        }
        .padding(.leading, 20)
        .frame(height: 22)
    }

    private var sourceStrip: some View {
        let empty = c.sourceText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        let summary = empty
            ? "未检测到文本，请在任意应用中选中或复制文字后呼出。"
            : QuickPanelLogic.oneLineSnippet(c.sourceText, maxChars: 130)
        return HStack(spacing: 6) {
            Image(systemName: "text.quote")
                .font(.caption2)
                .foregroundStyle(Theme.muted)
            Text(summary)
                .lineLimit(1)
                .truncationMode(.tail)
                .font(.caption)
                .foregroundStyle(Theme.muted)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
        .background(Theme.inputFill, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous).strokeBorder(Theme.hairline))
    }

    private var promptContextRow: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 6) {
                if !state.contextProfiles.isEmpty {
                    Picker("上下文配置", selection: Binding(
                        get: { state.contextProfileID },
                        set: { state.contextProfileID = $0 }
                    )) {
                        Text("不使用配置").tag(UUID?.none)
                        ForEach(state.contextProfiles) { Text($0.name).tag(Optional($0.id)) }
                    }
                    .labelsHidden()
                    .controlSize(.small)
                    .fixedSize()
                }
                if !c.source.isEmpty {
                    ContextChip(title: c.source, icon: "macwindow") { c.source = "" }
                }
                Spacer(minLength: 0)
            }
            if !c.vaultNotes.isEmpty {
                FlowLayout(spacing: 6) {
                    ForEach(c.vaultNotes) { note in
                        ContextChip(title: note.name, icon: "book.closed") { c.removeVaultNote(note) }
                    }
                }
            }
        }
    }

    // MARK: Compact list (top 3 preloaded + collapsible remaining actions)

    private var compactListView: some View {
        let pinned = c.pinnedActions
        let others = c.otherActions
        let hasText = !c.sourceText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty

        return VStack(alignment: .leading, spacing: 8) {
            if pinned.isEmpty {
                Text("暂无可用动作，请在「设置 → 动作」中启用。")
                    .font(.callout)
                    .foregroundStyle(Theme.muted)
                    .padding(.vertical, 10)
            } else {
                ForEach(Array(pinned.enumerated()), id: \.element.id) { index, action in
                    PreloadedActionRow(
                        action: action,
                        index: index,
                        preview: c.preview(for: action),
                        canReplace: c.canReplace,
                        hasText: hasText,
                        isCopied: c.copiedActionID == action.id,
                        isExpanded: c.inlineExpandedIDs.contains(action.id),
                        onUse: { c.use(action) },
                        onCopy: { c.copyOutput(for: action) },
                        onReplace: { c.replaceOutput(for: action) },
                        onToggleExpand: { c.toggleInlineExpand(action) },
                        onOpenInApp: { c.openInApp(action) },
                        onRetry: { c.startRun(for: action, userInitiated: false) }
                    )
                }
            }

            if !others.isEmpty {
                moreActionsSection(others: others, pinnedCount: pinned.count, hasText: hasText)
            }

            HStack {
                Text(hasText
                     ? "点击或按 1–\(pinned.count) 直接\(c.canReplace ? "替换" : "复制") · Esc 关闭"
                     : "先选中或复制文本 · Esc 关闭")
                    .font(.caption2)
                    .foregroundStyle(Theme.muted)
                Spacer()
            }
            .padding(.top, 2)
        }
    }

    private func moreActionsSection(others: [AIAction], pinnedCount: Int, hasText: Bool) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Divider()
            Button {
                c.showMoreActions.toggle()
            } label: {
                HStack(spacing: 6) {
                    Image(systemName: c.showMoreActions ? "chevron.down" : "chevron.right")
                        .font(.caption2.weight(.semibold))
                        .frame(width: 10)
                    Text("更多动作（\(others.count)）")
                        .font(.caption.weight(.medium))
                    Spacer()
                }
                .foregroundStyle(Theme.muted)
                .contentShape(Rectangle())
                .padding(.vertical, 2)
            }
            .buttonStyle(.plain)

            if c.showMoreActions {
                VStack(alignment: .leading, spacing: 4) {
                    ForEach(Array(others.enumerated()), id: \.element.id) { offset, action in
                        let expanded = c.inlineExpandedIDs.contains(action.id)
                        if expanded {
                            PreloadedActionRow(
                                action: action,
                                index: pinnedCount + offset,
                                preview: c.preview(for: action),
                                canReplace: c.canReplace,
                                hasText: hasText,
                                isCopied: c.copiedActionID == action.id,
                                isExpanded: true,
                                onUse: { c.use(action) },
                                onCopy: { c.copyOutput(for: action) },
                                onReplace: { c.replaceOutput(for: action) },
                                onToggleExpand: { c.toggleInlineExpand(action) },
                                onOpenInApp: { c.openInApp(action) },
                                onRetry: { c.startRun(for: action, userInitiated: true) }
                            )
                        } else {
                            CompactActionRow(
                                action: action,
                                shortcutIndex: pinnedCount + offset,
                                disabled: !hasText
                            ) {
                                c.toggleInlineExpand(action, forceExpand: true)
                            }
                        }
                    }
                }
            }
        }
    }
}

// MARK: - Compact list rows

/// Action card inside the quick panel: expands/collapses in-place without opening a sub-view.
private struct PreloadedActionRow: View {
    let action: AIAction
    let index: Int
    let preview: ActionPreview
    let canReplace: Bool
    let hasText: Bool
    let isCopied: Bool
    let isExpanded: Bool
    let onUse: () -> Void
    let onCopy: () -> Void
    let onReplace: () -> Void
    let onToggleExpand: () -> Void
    let onOpenInApp: () -> Void
    let onRetry: () -> Void

    @State private var hovered = false

    private var isReady: Bool { preview.status == .done && !preview.output.isEmpty }

    private var scoreBadge: String? {
        guard action.kind == .promptEngineer, !preview.raw.isEmpty else { return nil }
        let r = ForgeResult.parse(preview.raw)
        if let b = r.scoreBefore, let a = r.scoreAfter { return "\(b)→\(a)" }
        if let b = r.scoreBefore { return "\(b)→…" }
        return nil
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 7) {
            HStack(spacing: 8) {
                Button(action: onUse) {
                    HStack(spacing: 6) {
                        Image(systemName: action.icon)
                            .font(.callout)
                            .foregroundStyle(Theme.dot)
                            .frame(width: 16)
                        Text(action.zhName)
                            .font(.callout.weight(.semibold))
                            .foregroundStyle(.primary)
                            .lineLimit(1)
                            .help(action.zhDescription)
                        if let score = scoreBadge {
                            Text(score)
                                .font(.caption.monospacedDigit())
                                .foregroundStyle(Theme.muted)
                        }
                        Spacer(minLength: 4)
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .modifier(NumberShortcut(index: index))
                .disabled(!hasText)

                trailingControls
            }

            if isExpanded {
                expandedContentBody
            } else {
                // 优化后的实际回复区域（省略提示词描述，把空间留给结果正文）
                Button(action: onUse) {
                    collapsedContentBody
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .disabled(!hasText)
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
        .background(Theme.fieldFill.opacity(0.88), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .strokeBorder((hovered || isExpanded) && hasText ? Color.accentColor.opacity(0.65) : Theme.hairline)
        )
        .onHover { hovered = $0 }
    }

    @ViewBuilder
    private var trailingControls: some View {
        if case .failed = preview.status {
            Button(action: onRetry) {
                Label("重试", systemImage: "arrow.clockwise")
                    .font(.caption.weight(.medium))
            }
            .buttonStyle(.bordered)
            .controlSize(.small)
            .accessibilityLabel("重试 \(action.zhName)")
        } else if isReady {
            HStack(spacing: 6) {
                Button(action: onToggleExpand) {
                    Image(systemName: isExpanded ? "arrow.down.right.and.arrow.up.left" : "arrow.up.left.and.arrow.down.right")
                        .font(.caption)
                }
                .buttonStyle(.bordered)
                .controlSize(.small)
                .help(isExpanded ? "收起" : "在当前窗口展开全文")
                .accessibilityLabel(isExpanded ? "收起 \(action.zhName)" : "展开 \(action.zhName) 全文")

                Button(action: onCopy) {
                    Label(isCopied ? "已复制" : "复制", systemImage: isCopied ? "checkmark" : "doc.on.doc")
                        .font(.callout.weight(.semibold))
                }
                .buttonStyle(.bordered)
                .controlSize(.regular)
                .tint(isCopied ? .green : .accentColor)

                Button(action: onReplace) {
                    Label(index < 9 ? "替换 \(index + 1)" : "替换", systemImage: "arrow.uturn.left")
                        .font(.callout.weight(.semibold))
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.regular)
                .help(canReplace
                      ? "将原应用中选中的内容替换为优化后的内容"
                      : "替换原应用选中内容（如未授予辅助功能权限，将弹出授权提示并先复制到剪贴板）")
            }
        } else if preview.status == .running {
            HStack(spacing: 6) {
                ProgressView().controlSize(.small)
                Text("生成中…")
                    .font(.caption)
                    .foregroundStyle(Theme.muted)
                if isExpanded {
                    Button(action: onToggleExpand) {
                        Image(systemName: "arrow.down.right.and.arrow.up.left").font(.caption2)
                    }
                    .buttonStyle(.borderless)
                    .foregroundStyle(Theme.muted)
                } else if index < 9 {
                    Text("\(index + 1)")
                        .font(.caption2.monospaced().weight(.medium))
                        .foregroundStyle(Theme.muted)
                        .frame(width: 18, height: 18)
                        .background(Theme.inputFill, in: RoundedRectangle(cornerRadius: 5, style: .continuous))
                }
            }
        } else if index < 9 {
            Text("\(index + 1)")
                .font(.caption2.monospaced().weight(.medium))
                .foregroundStyle(Theme.muted)
                .frame(width: 18, height: 18)
                .background(Theme.inputFill, in: RoundedRectangle(cornerRadius: 5, style: .continuous))
        }
    }

    @ViewBuilder
    private var collapsedContentBody: some View {
        if case let .failed(msg) = preview.status {
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Image(systemName: "exclamationmark.triangle.fill")
                    .font(.caption)
                    .foregroundStyle(.red)
                Text(QuickPanelLogic.oneLineSnippet(msg, maxChars: 140))
                    .font(.caption)
                    .foregroundStyle(.primary)
                    .lineLimit(2)
            }
        } else if !preview.output.isEmpty {
            Text(QuickPanelLogic.previewSnippet(preview.output, maxChars: 480))
                .font(action.kind == .promptEngineer ? .system(.body, design: .monospaced) : .body)
                .lineSpacing(3)
                .foregroundStyle(.primary)
                .lineLimit(4)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.horizontal, 10)
                .padding(.vertical, 8)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(Theme.inputFill.opacity(0.75), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
        } else if preview.status == .running {
            Text("正在并行生成实际回复…")
                .font(.caption)
                .foregroundStyle(Theme.muted)
                .lineLimit(1)
        } else {
            Text("选中或复制文本后自动生成实际回复")
                .font(.caption)
                .foregroundStyle(Theme.muted)
                .lineLimit(1)
        }
    }

    @ViewBuilder
    private var expandedContentBody: some View {
        VStack(alignment: .leading, spacing: 8) {
            if action.kind == .promptEngineer {
                let r = ForgeResult.parse(preview.raw)
                ScoreMeter(before: r.scoreBefore, after: r.scoreAfter, isRunning: preview.status == .running, compact: true)
            }

            if case let .failed(msg) = preview.status {
                Label { Text(msg).font(.callout).textSelection(.enabled) } icon: {
                    Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(.red)
                }
                .fixedSize(horizontal: false, vertical: true)
            } else {
                ScrollView {
                    Text(preview.output.isEmpty ? "正在生成…" : preview.output)
                        .font(action.kind == .promptEngineer ? .system(.body, design: .monospaced) : .body)
                        .lineSpacing(3)
                        .textSelection(.enabled)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(10)
                }
                .frame(minHeight: 80, maxHeight: 260)
                .background(Theme.inputFill.opacity(0.85), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous).strokeBorder(Theme.hairline))

                if action.kind == .promptEngineer, isReady,
                   case let assumed = ForgeResult.parse(preview.raw).assumptions, !assumed.isEmpty {
                    Text("默认假设：" + assumed.map { $0.hasSuffix(".") ? String($0.dropLast()) : $0 }.joined(separator: "；"))
                        .font(.caption)
                        .foregroundStyle(Theme.muted)
                        .lineLimit(2)
                        .help(assumed.map { "• " + $0 }.joined(separator: "\n"))
                }
            }

            if isReady {
                HStack {
                    Button("在主窗口打开", action: onOpenInApp)
                        .buttonStyle(.borderless)
                        .font(.caption)
                        .foregroundStyle(Theme.muted)
                    Spacer()
                    Button("收起", action: onToggleExpand)
                        .buttonStyle(.borderless)
                        .font(.caption)
                        .foregroundStyle(Theme.muted)
                }
            }
        }
    }
}

/// Compact "Action + 1-line description" row for remaining actions below the top 3.
private struct CompactActionRow: View {
    let action: AIAction
    let shortcutIndex: Int
    let disabled: Bool
    let onSelect: () -> Void

    @State private var hovered = false

    var body: some View {
        Button(action: onSelect) {
            HStack(spacing: 8) {
                Image(systemName: action.icon)
                    .font(.callout)
                    .foregroundStyle(Theme.muted)
                    .frame(width: 16)
                VStack(alignment: .leading, spacing: 2) {
                    Text(action.zhName)
                        .font(.callout.weight(.medium))
                        .foregroundStyle(.primary)
                        .lineLimit(1)
                    Text(QuickPanelLogic.oneLineSnippet(action.zhDescription, maxChars: 96))
                        .font(.caption)
                        .foregroundStyle(Theme.muted)
                        .lineLimit(1)
                }
                Spacer(minLength: 6)
                if shortcutIndex < 9 {
                    Text("\(shortcutIndex + 1)")
                        .font(.caption2.monospaced())
                        .foregroundStyle(Theme.muted)
                }
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 6)
            .background(hovered && !disabled ? Theme.fieldFill : Color.clear,
                        in: RoundedRectangle(cornerRadius: 8, style: .continuous))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .modifier(NumberShortcut(index: shortcutIndex))
        .disabled(disabled)
        .onHover { hovered = $0 }
    }
}

private struct NumberShortcut: ViewModifier {
    let index: Int
    func body(content: Content) -> some View {
        if index >= 0 && index < 9 {
            content.keyboardShortcut(KeyEquivalent(Character("\(index + 1)")), modifiers: [])
        } else {
            content
        }
    }
}
