import AppKit

/// AppState's macOS glue: hotkey, Services, windows, pasteboard and the live connection test.
/// Excluded from the coverage gate because unit tests can't drive these OS facilities.
extension AppState {
    // MARK: Startup wiring

    func startSystemIntegration() {
        applyHotKey()
        serviceProvider.onText = { [weak self] text, actionID in
            Task { @MainActor in self?.quickPanel.present(text: text, canReplace: true, autoRun: actionID) }
        }
        NSApp.servicesProvider = serviceProvider
        NSUpdateDynamicServices()
        // Hone stays open in the menu bar for days: wake hourly, and checkForUpdate asks at most once a day.
        Task { [weak self] in
            while let self {
                _ = try? await self.checkForUpdate()
                try? await Task.sleep(for: .seconds(3600))
            }
        }
    }

    // MARK: Updates

    /// Check for Updates…: always asks, then says what it found.
    func checkForUpdatesNow() {
        Task {
            let current = Updates.currentVersion
            do {
                let latest = try await checkForUpdate(force: true) ?? current
                if availableUpdate != nil {
                    if alert("Hone \(latest) is available", "You have \(current). Updating takes a few seconds and relaunches Hone; settings, keys and history carry over.",
                             buttons: ["Update", "Later"]) == .alertFirstButtonReturn { installUpdate() }
                } else {
                    alert("You're up to date", "Hone \(current) is the latest version.", buttons: ["OK"])
                }
            } catch {
                if alert("Couldn't check for updates", error.localizedDescription,
                         buttons: ["OK", "Open Releases Page"]) == .alertSecondButtonReturn {
                    NSWorkspace.shared.open(Updates.releasePage)
                }
            }
        }
    }

    /// Runs scripts/update.sh, bundled in the app. On success the script quits Hone and opens the new copy,
    /// so the handler below runs only when it stopped early: already up to date, or an error.
    func installUpdate() {
        guard !isUpdating, let script = Bundle.main.url(forResource: "update", withExtension: "sh") else {
            NSWorkspace.shared.open(Updates.releasePage)   // a build without the script (swift run)
            return
        }
        let log = FileManager.default.temporaryDirectory.appendingPathComponent("hone-update.log")
        FileManager.default.createFile(atPath: log.path, contents: nil)
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/bin/bash")
        process.arguments = [script.path]
        process.environment = ProcessInfo.processInfo.environment.merging(["HONE_APP_PID": String(getpid())]) { $1 }
        // A file, not a pipe: the script outlives Hone, and writing to a closed pipe would kill it.
        let output = try? FileHandle(forWritingTo: log)
        process.standardOutput = output
        process.standardError = output
        process.terminationHandler = { [weak self] p in
            let status = p.terminationStatus
            Task { @MainActor in
                guard let self else { return }
                self.isUpdating = false
                let lastLine = (try? String(contentsOf: log, encoding: .utf8))?
                    .split(separator: "\n").last.map(String.init) ?? ""
                if status == 0 {
                    self.availableUpdate = nil
                    self.alert("You're up to date", lastLine, buttons: ["OK"])
                } else if self.alert("Update failed", "\(lastLine)\n\nNothing was changed.",
                                     buttons: ["OK", "Open Releases Page"]) == .alertSecondButtonReturn {
                    NSWorkspace.shared.open(Updates.releasePage)
                }
            }
        }
        do {
            try process.run()
            isUpdating = true
        } catch {
            alert("Update failed", error.localizedDescription, buttons: ["OK"])
        }
    }

    @discardableResult
    private func alert(_ title: String, _ message: String, buttons: [String]) -> NSApplication.ModalResponse {
        let alert = NSAlert()
        alert.messageText = title
        alert.informativeText = message
        buttons.forEach { alert.addButton(withTitle: $0) }
        NSApp.activate(ignoringOtherApps: true)
        return alert.runModal()
    }

    func applyHotKey() {
        hotKeyRef = nil
        guard hotKey != .off else { return }
        hotKeyRef = GlobalHotKey(keyCode: hotKey.keyCode, modifiers: hotKey.modifiers) { [weak self] in
            Task { @MainActor in await self?.quickPanel.presentFromSelection() }
        }
    }

    func quickActionsOnClipboard() {
        let text = NSPasteboard.general.string(forType: .string) ?? ""
        quickPanel.present(text: text, canReplace: false, autoRun: nil)
    }

    func showMainWindow() {
        NSApp.activate(ignoringOtherApps: true)
        if let open = openMainWindow { open() }
        else { NSApp.windows.first { $0.canBecomeMain }?.makeKeyAndOrderFront(nil) }
    }

    func copy(_ text: String) {
        guard !text.isEmpty else { return }
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(text, forType: .string)
        justCopied = true
        Task { [weak self] in
            try? await Task.sleep(for: .seconds(1.5))
            self?.justCopied = false
        }
    }

    func pasteDraft() {
        if let s = NSPasteboard.general.string(forType: .string) { draft = s }
    }

    func testConnection() async -> String {
        do {
            let provider = try makeProvider(providerSettings)
            var out = ""
            for try await c in provider.stream(system: "Reply with the single word OK.",
                                               messages: [ChatMessage(role: "user", content: "ping")], maxTokens: 10) {
                out += c
            }
            return "✓ \(providerSettings.kind.shortLabel) replied: \(out.trimmingCharacters(in: .whitespacesAndNewlines).prefix(40))"
        } catch {
            return "✗ \(error.localizedDescription)"
        }
    }
}
