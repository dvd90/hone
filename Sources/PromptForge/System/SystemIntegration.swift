import AppKit
import ApplicationServices
import AVFoundation
import Carbon.HIToolbox
import Speech

// MARK: - Global hotkey (Carbon; needs no special permission)

enum HotKeyPreset: String, CaseIterable, Identifiable, Codable {
    case ctrlOptSpace, optSpace, cmdShiftSpace, ctrlOptP, off

    var id: String { rawValue }

    var label: String {
        switch self {
        case .ctrlOptSpace: return "⌃⌥Space"
        case .optSpace: return "⌥Space"
        case .cmdShiftSpace: return "⇧⌘Space"
        case .ctrlOptP: return "⌃⌥P"
        case .off: return "Disabled"
        }
    }

    var keyCode: UInt32 {
        self == .ctrlOptP ? UInt32(kVK_ANSI_P) : UInt32(kVK_Space)
    }

    var modifiers: UInt32 {
        switch self {
        case .ctrlOptSpace, .ctrlOptP: return UInt32(controlKey | optionKey)
        case .optSpace: return UInt32(optionKey)
        case .cmdShiftSpace: return UInt32(cmdKey | shiftKey)
        case .off: return 0
        }
    }
}

final class GlobalHotKey {
    private var ref: EventHotKeyRef?
    private var handler: EventHandlerRef?
    private let action: () -> Void

    init?(keyCode: UInt32, modifiers: UInt32, action: @escaping () -> Void) {
        self.action = action
        var spec = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
        let me = Unmanaged.passUnretained(self).toOpaque()
        let installed = InstallEventHandler(GetApplicationEventTarget(), { _, _, userData in
            guard let userData else { return noErr }
            let hk = Unmanaged<GlobalHotKey>.fromOpaque(userData).takeUnretainedValue()
            DispatchQueue.main.async { hk.action() }
            return noErr
        }, 1, &spec, me, &handler)
        guard installed == noErr else { return nil }
        let hotKeyID = EventHotKeyID(signature: OSType(0x5046_4F47), id: 1) // 'PFOG'
        guard RegisterEventHotKey(keyCode, modifiers, hotKeyID, GetApplicationEventTarget(), 0, &ref) == noErr else {
            if let handler { RemoveEventHandler(handler) }
            return nil
        }
    }

    deinit {
        if let ref { UnregisterEventHotKey(ref) }
        if let handler { RemoveEventHandler(handler) }
    }
}

// MARK: - Reading the selection / pasting back (needs Accessibility permission)

enum SelectionBridge {
    static var isTrusted: Bool { AXIsProcessTrusted() }

    /// "App — Window title" for the app the user was in, sent as Improve Prompt context. The title needs
    /// Accessibility; without it this is just the app name. Never describes Hone itself.
    @MainActor
    static func sourceDescription(of app: NSRunningApplication?) -> String {
        guard let app, app.bundleIdentifier != Bundle.main.bundleIdentifier else { return "" }
        let title = isTrusted ? focusedWindowTitle(pid: app.processIdentifier) : nil
        return SourceContext.describe(appName: app.localizedName, windowTitle: title)
    }

    private static func focusedWindowTitle(pid: pid_t) -> String? {
        let appElement = AXUIElementCreateApplication(pid)
        AXUIElementSetMessagingTimeout(appElement, 0.25)   // a busy app must not stall the hotkey
        var window: CFTypeRef?
        guard AXUIElementCopyAttributeValue(appElement, kAXFocusedWindowAttribute as CFString, &window) == .success,
              let window, CFGetTypeID(window) == AXUIElementGetTypeID() else { return nil }
        var title: CFTypeRef?
        guard AXUIElementCopyAttributeValue(unsafeBitCast(window, to: AXUIElement.self), kAXTitleAttribute as CFString,
                                            &title) == .success else { return nil }
        return title as? String
    }

    static func requestTrust() {
        let opts = [kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String: true] as CFDictionary
        _ = AXIsProcessTrustedWithOptions(opts)
    }

    static func openAccessibilitySettings() {
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility") {
            NSWorkspace.shared.open(url)
        }
    }

    /// Copies the frontmost app's selection via ⌘C, then restores the clipboard.
    /// Falls back to the current clipboard text when not trusted or nothing was selected.
    @MainActor
    static func captureSelection() async -> (text: String, fromSelection: Bool) {
        let pb = NSPasteboard.general
        let clipboardText = pb.string(forType: .string) ?? ""
        guard isTrusted else { return (clipboardText, false) }

        let saved = snapshot()
        let before = pb.changeCount
        try? await Task.sleep(for: .milliseconds(60)) // let the hotkey modifiers settle
        postKey(CGKeyCode(kVK_ANSI_C), flags: .maskCommand)

        for _ in 0..<24 {
            try? await Task.sleep(for: .milliseconds(25))
            if pb.changeCount != before { break }
        }
        guard pb.changeCount != before, let selected = pb.string(forType: .string),
              !selected.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            return (clipboardText, false)
        }
        restore(saved)
        return (selected, true)
    }

    /// Puts text on the clipboard, re-activates the source app and sends ⌘V.
    @MainActor
    static func paste(_ text: String, into app: NSRunningApplication?) async {
        let pb = NSPasteboard.general
        pb.clearContents()
        pb.setString(text, forType: .string)
        guard isTrusted else { return }
        app?.activate()
        try? await Task.sleep(for: .milliseconds(220))
        postKey(CGKeyCode(kVK_ANSI_V), flags: .maskCommand)
    }

    private static func postKey(_ code: CGKeyCode, flags: CGEventFlags) {
        let src = CGEventSource(stateID: .combinedSessionState)
        let down = CGEvent(keyboardEventSource: src, virtualKey: code, keyDown: true)
        let up = CGEvent(keyboardEventSource: src, virtualKey: code, keyDown: false)
        down?.flags = flags
        up?.flags = flags
        down?.post(tap: .cghidEventTap)
        up?.post(tap: .cghidEventTap)
    }

    private static func snapshot() -> [[NSPasteboard.PasteboardType: Data]] {
        NSPasteboard.general.pasteboardItems?.map { item in
            Dictionary(uniqueKeysWithValues: item.types.compactMap { t in item.data(forType: t).map { (t, $0) } })
        } ?? []
    }

    private static func restore(_ items: [[NSPasteboard.PasteboardType: Data]]) {
        let pb = NSPasteboard.general
        pb.clearContents()
        guard !items.isEmpty else { return }
        pb.writeObjects(items.map { dict in
            let item = NSPasteboardItem()
            for (type, data) in dict { item.setData(data, forType: type) }
            return item
        })
    }
}

// MARK: - macOS Services menu (right-click → Services → Hone…; no permission needed)

final class ServiceProvider: NSObject {
    var onText: ((_ text: String, _ actionID: String?) -> Void)?

    @objc func improvePrompt(_ pboard: NSPasteboard, userData: String?, error: AutoreleasingUnsafeMutablePointer<NSString?>) {
        if let s = pboard.string(forType: .string) { onText?(s, AIAction.improvePrompt.id) }
    }

    @objc func quickActions(_ pboard: NSPasteboard, userData: String?, error: AutoreleasingUnsafeMutablePointer<NSString?>) {
        if let s = pboard.string(forType: .string) { onText?(s, nil) }
    }
}

// MARK: - Dictation

/// Dictation into the draft. Microphone audio goes only to Apple's on-device speech recognizer
/// (`requiresOnDeviceRecognition`): nothing is saved and nothing leaves the Mac.
final class Dictation: ObservableObject {
    @Published private(set) var isRecording = false
    private let engine = AVAudioEngine()
    private var request: SFSpeechAudioBufferRecognitionRequest?
    private var task: SFSpeechRecognitionTask?

    /// Starts, or stops if already recording. `onText` gets the whole transcript so far each time it
    /// grows; `onError` says why dictation could not start. Both run on the main thread.
    func toggle(onText: @escaping (String) -> Void, onError: @escaping (String) -> Void) {
        if isRecording { stop(); return }
        SFSpeechRecognizer.requestAuthorization { speech in
            AVCaptureDevice.requestAccess(for: .audio) { microphone in
                DispatchQueue.main.async {
                    guard speech == .authorized, microphone else {
                        onError("Dictation needs the microphone and speech recognition. Allow Hone under System Settings → Privacy & Security → Microphone and Speech Recognition.")
                        return
                    }
                    self.start(onText: onText, onError: onError)
                }
            }
        }
    }

    private func start(onText: @escaping (String) -> Void, onError: @escaping (String) -> Void) {
        guard !isRecording else { return }
        guard let recognizer = SFSpeechRecognizer(), recognizer.isAvailable, recognizer.supportsOnDeviceRecognition else {
            onError("On-device dictation isn't available for your language yet. Turn on Dictation in System Settings → Keyboard so macOS downloads it.")
            return
        }
        let request = SFSpeechAudioBufferRecognitionRequest()
        request.requiresOnDeviceRecognition = true   // never Apple's servers: no new network destination
        request.shouldReportPartialResults = true
        request.addsPunctuation = true
        let input = engine.inputNode
        let format = input.outputFormat(forBus: 0)
        guard format.sampleRate > 0 else { onError("No microphone found."); return }
        input.installTap(onBus: 0, bufferSize: 1024, format: format) { buffer, _ in request.append(buffer) }
        do { try engine.start() } catch {
            input.removeTap(onBus: 0)
            onError("Could not start the microphone: \(error.localizedDescription)")
            return
        }
        self.request = request
        isRecording = true
        task = recognizer.recognitionTask(with: request) { [weak self] result, error in
            let text = result?.bestTranscription.formattedString, ended = error != nil || result?.isFinal == true
            DispatchQueue.main.async {
                guard let self, self.request === request else { return }   // a newer session took over
                if let text { onText(text) }
                if ended { self.stop(); self.request = nil; self.task = nil }
            }
        }
    }

    /// Stops the microphone. The recognizer still delivers its final transcript afterwards.
    func stop() {
        guard isRecording else { return }
        engine.stop()
        engine.inputNode.removeTap(onBus: 0)
        request?.endAudio()
        isRecording = false
    }
}
