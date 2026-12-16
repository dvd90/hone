import AppKit
import Combine
import SwiftUI

struct SettingsView: View {
    var body: some View {
        TabView {
            ProviderSettingsView().tabItem { Label("Provider", systemImage: "bolt.horizontal") }
            ActionsSettingsView().tabItem { Label("Actions", systemImage: "square.grid.2x2") }
            ContextSettingsView().tabItem { Label("Context", systemImage: "person.text.rectangle") }
            ShortcutSettingsView().tabItem { Label("Shortcut", systemImage: "keyboard") }
            UpdateSettingsView().tabItem { Label("Updates", systemImage: "arrow.down.circle") }
        }
        .frame(width: 600, height: 520)
        .buttonStyle(.kit)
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
        KitForm {
            KitSection("Provider", footer: "Subscriptions run through the official CLI you're already logged into. No API key needed, and usage counts against your plan.") {
                Picker("Use", selection: $state.providerSettings.kind) {
                    ForEach(ProviderKind.allCases) { Text($0.label).tag($0) }
                }
                .pickerStyle(.radioGroup)
                .labelsHidden()
            }

            KitSection(state.providerSettings.kind.shortLabel) { details }

            KitSection("Connection") {
                HStack {
                    Button("Test connection") {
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
        .textFieldStyle(.roundedBorder)   // visible fields: hints live in muted captions, not grey placeholders
        .onChange(of: state.providerSettings.kind) { testResult = nil }
    }

    /// Field hints as muted captions: macOS placeholders render below WCAG AA contrast.
    private func modelHint(_ text: String) -> some View {
        Text(text).font(.caption).foregroundStyle(Theme.muted)
    }

    /// A labelled text field row; outside a Form a text field shows no label of its own.
    private func field(_ label: String, _ text: Binding<String>) -> some View {
        OptionRow(label: label) { TextField(label, text: text, prompt: Text("")).frame(width: 320) }
    }

    @ViewBuilder private var details: some View {
        switch state.providerSettings.kind {
        case .claudeCode:
            CLIStatusRow(name: "claude", loginHint: "Run `claude` in Terminal once and sign in with your Claude Pro/Max account.")
            field("Model", $state.providerSettings.claudeCodeModel)
            modelHint("Leave blank for the default, or enter sonnet, opus, haiku or a full model ID.")
        case .codex:
            CLIStatusRow(name: "codex", loginHint: "Run `codex login` in Terminal and sign in with ChatGPT. Note: Codex doesn't stream, so results appear all at once.")
            field("Model", $state.providerSettings.codexModel)
            modelHint("Leave blank for Codex's default model.")
        case .geminiCLI:
            CLIStatusRow(name: "gemini", loginHint: "Run `gemini` in Terminal once and choose “Login with Google”.")
            field("Model", $state.providerSettings.geminiModel)
            modelHint("Leave blank for Gemini CLI's default model.")
        case .anthropic:
            OptionRow(label: "API key") { SecureField("API key", text: $anthropicKey).frame(width: 320) }
                .onChange(of: anthropicKey) { Keychain.save(anthropicKey, for: .anthropic) }
            OptionRow(label: "Model") {
                Picker("Model", selection: $state.providerSettings.anthropicModel) {
                    ForEach(ModelPreset.all) { Text($0.label).tag($0.id) }
                    if !ModelPreset.all.contains(where: { $0.id == state.providerSettings.anthropicModel }) {
                        Text(state.providerSettings.anthropicModel).tag(state.providerSettings.anthropicModel)
                    }
                }
                .labelsHidden().fixedSize()
            }
            field("Custom model ID", $state.providerSettings.anthropicModel)
            Link("Get a key at console.anthropic.com", destination: URL(string: "https://console.anthropic.com/settings/keys")!)
                .font(.caption)
        case .openAICompatible:
            HStack {
                ForEach(OpenAICompatibleProvider.presets, id: \.url) { p in
                    Button(p.name) { state.providerSettings.openAIBaseURL = p.url }.controlSize(.small)
                }
            }
            field("Base URL", $state.providerSettings.openAIBaseURL)
            OptionRow(label: "API key (blank for local servers)") {
                SecureField("API key", text: $openAIKey).frame(width: 320)
            }
            .onChange(of: openAIKey) { Keychain.save(openAIKey, for: .openAI) }
            field("Model ID", $state.providerSettings.openAIModel)
            modelHint("Required: the model name your provider lists.")
        }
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
                    Text("Looking for `\(name)`…")
                } else if let path {
                    Image(systemName: "checkmark.circle.fill")
                    Text(path).font(.caption.monospaced()).textSelection(.enabled)
                } else {
                    Image(systemName: "xmark.octagon.fill")
                    Text("`\(name)` was not found on your PATH")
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
        KitForm {
            KitSection("Built-in") {
                ForEach(AIAction.builtIns) { a in row(a) }
            }
            KitSection("Custom") {
                if state.customActions.isEmpty {
                    Text("Add your own actions: any instruction you want to apply to selected text.")
                        .font(.caption).foregroundStyle(Theme.muted)
                }
                ForEach(state.customActions) { a in row(a) }
            }
        }
        // An inset, not a sibling: the form's one glass ground runs under the bar.
        .safeAreaInset(edge: .bottom, spacing: 0) {
            HStack {
                Button { editing = AIAction.newCustom() } label: { Label("Add custom action", systemImage: "plus") }
                Spacer()
                Text("The first 9 visible actions get number shortcuts in the quick panel.")
                    .font(.caption).foregroundStyle(Theme.muted)
            }
            .padding(12)
        }
        .sheet(item: $editing) { a in
            ActionEditor(action: a, isNew: !state.customActions.contains { $0.id == a.id }) { updated in
                state.saveCustomAction(updated)
                editing = nil
            } onDelete: {
                state.deleteCustomAction(a)
                editing = nil
            }
        }
    }

    private func row(_ a: AIAction) -> some View {
        HStack {
            Toggle(isOn: Binding(
                get: { !state.hiddenActionIDs.contains(a.id) },
                set: { on in if on { state.hiddenActionIDs.remove(a.id) } else { state.hiddenActionIDs.insert(a.id) } })) {
                Label(a.name, systemImage: a.icon)
            }
            Spacer()
            Text(a.instruction).font(.caption).foregroundStyle(Theme.muted).lineLimit(1).frame(maxWidth: 260, alignment: .trailing)
            if !a.builtIn {
                Button("Edit") { editing = a }.controlSize(.small)
            }
        }
    }
}

struct ActionEditor: View {
    @State var action: AIAction
    let isNew: Bool
    let onSave: (AIAction) -> Void
    let onDelete: () -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var confirmingDelete = false

    private let icons = ["sparkles", "text.quote", "envelope", "bubble.left", "doc.text", "tag", "hammer",
                         "chart.bar", "megaphone", "graduationcap", "hare", "theatermasks"]

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            SectionHeader("Custom action")
            TextField("Name", text: $action.name).textFieldStyle(.roundedBorder)
            HStack(spacing: 6) {
                ForEach(icons, id: \.self) { i in
                    Button { action.icon = i } label: { Image(systemName: i).frame(width: 22, height: 22) }
                        .buttonStyle(.bordered)
                        .buttonBorderShape(.circle)
                        .tint(action.icon == i ? .accentColor : .secondary)
                }
            }
            Text("Instruction: what should happen to the selected text?").font(.subheadline)
            TextEditor(text: $action.instruction)
                .font(.body)
                .scrollContentBackground(.hidden)
                .padding(6)
                .frame(minHeight: 120)
                .block()
                .accessibilityLabel("Instruction")
            Text("Example: “Turn this into a LinkedIn post with a strong hook, max 120 words.”")
                .font(.caption).foregroundStyle(Theme.muted)
            HStack {
                if !isNew { Button("Delete…", role: .destructive) { confirmingDelete = true } }
                Spacer()
                Button("Cancel") { dismiss() }.keyboardShortcut(.cancelAction)
                Button("Save") { onSave(action) }
                    .keyboardShortcut(.defaultAction)
                    .disabled(action.name.trimmingCharacters(in: .whitespaces).isEmpty ||
                              action.instruction.trimmingCharacters(in: .whitespaces).isEmpty)
            }
        }
        .padding(20)
        .frame(width: 520)
        .background(GlassGround())
        .confirmationDialog("Delete “\(action.name)”?", isPresented: $confirmingDelete) {
            Button("Delete", role: .destructive, action: onDelete)
        } message: { Text("It disappears from the quick panel and the action menu. This can't be undone.") }
    }
}

// MARK: - Context

struct ContextSettingsView: View {
    @EnvironmentObject var state: AppState
    @State private var editing: ContextProfile?
    @State private var vaults: [String] = []
    @State private var choosingVault = false

    var body: some View {
        KitForm {
            KitSection("Profiles") {
                if state.contextProfiles.isEmpty {
                    Text("A profile is reusable context for Improve Prompt: who you are, a project's stack, audience and conventions. Add one so prompts come out specific instead of generic.")
                        .font(.callout).foregroundStyle(Theme.muted)
                        .fixedSize(horizontal: false, vertical: true)
                }
                ForEach(state.contextProfiles) { p in
                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(p.name)
                            Text(p.text.isEmpty ? "Empty" : p.text).font(.caption).foregroundStyle(Theme.muted).lineLimit(1)
                        }
                        Spacer()
                        Button("Edit") { editing = p }.controlSize(.small)
                    }
                }
                Button { editing = ContextProfile() } label: { Label("Add profile", systemImage: "plus") }
            }

            KitSection("Defaults", footer: "The profile applies in the main window and the quick panel; you can switch it per run. With the hotkey, Hone also adds the app and window title you were in (for example “Xcode — AppState.swift”), shown as a chip you can remove before running. Profiles, notes, file contents and window titles go only to the provider you selected.") {
                OptionRow(label: "Used by default") {
                    Picker("Used by default", selection: $state.contextProfileID) {
                        Text("No profile").tag(UUID?.none)
                        ForEach(state.contextProfiles) { Text($0.name).tag(Optional($0.id)) }
                    }
                    .labelsHidden().fixedSize()
                    .disabled(state.contextProfiles.isEmpty)
                }
                Toggle("Include the app and window you came from", isOn: $state.includeSourceApp)
            }

            KitSection("Obsidian", footer: "Improve Prompt adds notes from this vault when they help: notes you link with [[Note]] in a profile, your notes or the draft; the note open in Obsidian when you use the hotkey (needs the window title above); and up to 3 notes that match the draft. Each appears as a chip you can remove before running. Files in Obsidian's Excluded files setting are never sent. History keeps which notes a run used, not their text.") {
                OptionRow(label: "Vault") {
                    Picker("Vault", selection: $state.obsidianVault) {
                        Text("Off").tag("")
                        ForEach(vaults, id: \.self) { Text(URL(fileURLWithPath: $0).lastPathComponent).tag($0) }
                    }
                    .labelsHidden().fixedSize()
                    Button("Choose vault folder…") { choosingVault = true }.controlSize(.small)
                }
                if !state.obsidianVault.isEmpty {
                    OptionRow(label: "Matching notes") {
                        HStack(spacing: Theme.Space.tight) {
                            Text("More").font(.caption)
                            KitSlider(label: "Matching notes", value: $state.obsidianMinScore, range: 0.5...2,
                                      valueLabel: Obsidian.matchingLabel(minScore: state.obsidianMinScore))
                                .frame(width: 220)
                            Text("Fewer").font(.caption)
                        }
                    }
                }
            }
        }
        .onAppear { vaults = Obsidian.choices(current: state.obsidianVault) }
        .onChange(of: state.obsidianVault) { vaults = Obsidian.choices(current: state.obsidianVault) }
        .fileImporter(isPresented: $choosingVault, allowedContentTypes: [.folder]) { result in
            if case .success(let url) = result { state.obsidianVault = url.path }
        }
        .sheet(item: $editing) { p in
            ProfileEditor(profile: p, isNew: !state.contextProfiles.contains { $0.id == p.id }) { updated in
                state.saveProfile(updated)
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
    let isNew: Bool
    let onSave: (ContextProfile) -> Void
    let onDelete: () -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var confirmingDelete = false

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            SectionHeader("Context profile")
            TextField("Name", text: $profile.name).textFieldStyle(.roundedBorder)
            Text("What should Improve Prompt know?").font(.subheadline)
            TextEditor(text: $profile.text)
                .font(.body)
                .scrollContentBackground(.hidden)
                .padding(6)
                .frame(minHeight: 160)
                .block()
                .accessibilityLabel("What should Improve Prompt know?")
            Text("Example: “I'm a Swift developer. Main project: Hone, a macOS SwiftUI app built with SwiftPM; tests use XCTest via swift test. Prompts are mostly for Claude Code.”")
                .font(.caption).foregroundStyle(Theme.muted)
                .fixedSize(horizontal: false, vertical: true)
            HStack {
                if !isNew { Button("Delete…", role: .destructive) { confirmingDelete = true } }
                Spacer()
                Button("Cancel") { dismiss() }.keyboardShortcut(.cancelAction)
                Button("Save") { onSave(profile) }
                    .keyboardShortcut(.defaultAction)
                    .disabled(profile.name.trimmingCharacters(in: .whitespaces).isEmpty)
            }
        }
        .padding(20)
        .frame(width: 520)
        .background(GlassGround())
        .confirmationDialog("Delete “\(profile.name)”?", isPresented: $confirmingDelete) {
            Button("Delete", role: .destructive, action: onDelete)
        } message: { Text("Runs that use it fall back to no profile. This can't be undone.") }
    }
}

// MARK: - Shortcut & permissions

struct ShortcutSettingsView: View {
    @EnvironmentObject var state: AppState
    @State private var trusted = SelectionBridge.isTrusted
    private let timer = Timer.publish(every: 1.5, on: .main, in: .common).autoconnect()

    var body: some View {
        KitForm {
            KitSection("Hotkey", footer: "Select text in any app, press the hotkey, pick an action, then Replace (⏎) or Copy.") {
                OptionRow(label: "Quick actions hotkey") {
                    Picker("Quick actions hotkey", selection: $state.hotKey) {
                        ForEach(HotKeyPreset.allCases) { Text($0.label).tag($0) }
                    }
                    .labelsHidden().fixedSize()
                }
            }

            KitSection("Accessibility permission") {
                HStack {
                    Image(systemName: trusted ? "checkmark.circle.fill" : "exclamationmark.circle.fill")
                    Text(trusted ? "Granted: Hone can read your selection and paste results back."
                                 : "Needed to read the selected text and to paste results back (Replace). Without it, the hotkey uses your clipboard instead.")
                        .fixedSize(horizontal: false, vertical: true)
                }
                if !trusted {
                    HStack {
                        Button("Request access") { SelectionBridge.requestTrust() }
                        Button("Open System Settings") { SelectionBridge.openAccessibilitySettings() }
                    }
                }
            }

            KitSection("Also available") {
                Text("Right-click selected text → Services → **Hone: Improve Prompt** or **Hone: Quick Actions**. You can give these their own shortcut in System Settings → Keyboard → Keyboard Shortcuts → Services.")
                    .font(.caption).foregroundStyle(Theme.muted)
            }
        }
        .onReceive(timer) { _ in trusted = SelectionBridge.isTrusted }
    }
}

// MARK: - Updates

struct UpdateSettingsView: View {
    @EnvironmentObject var state: AppState

    var body: some View {
        KitForm {
            KitSection("Updates", footer: "Once a day Hone asks GitHub for the latest release. The request sends nothing about you or your text. When a newer version exists, an Update button appears in the toolbar and the menu bar.") {
                Toggle("Check for updates automatically", isOn: $state.checkForUpdates)
                HStack {
                    Text("Hone \(Updates.currentVersion)")
                    Spacer()
                    if let version = state.availableUpdate {
                        Button(state.isUpdating ? "Updating…" : "Update to \(version)") { state.installUpdate() }
                            .buttonStyle(.kitProminent)
                            .disabled(state.isUpdating)
                    } else {
                        Button("Check Now") { state.checkForUpdatesNow() }
                    }
                }
            }
        }
    }
}
