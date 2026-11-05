import AppKit
import SwiftUI
import CoreText

class AppDelegate: NSObject, NSApplicationDelegate {
    static private(set) var shared: AppDelegate?

    override init() {
        super.init()
        Self.shared = self
    }

    let serverManager = ServerManager()
    let setupManager = SetupManager()
    let dictationManager = DictationManager()
    let hotkeyManager = HotkeyManager()
    let accessibilityManager = AccessibilityManager()
    let transcriptionHistory = TranscriptionHistory()
    private var dictationSetupDone = false

    func applicationDidFinishLaunching(_ notification: Notification) {
        // Rename legacy voice_detail → tts_style before the menubar UI reads it.
        ConfigManager.migrateVoiceDetailToTtsStyle()
        // The `text` response mode was removed — coerce any persisted value to the default.
        ConfigManager.migrateRemoveTextResponseMode()
        // Pin English when no dictation language is stored — must run before the Settings
        // UI or DictationManager reads the file, so both see the same value.
        ConfigManager.migrateDefaultSTTLanguage()
        // 3 Nov 2026: a Kokoro or Supertonic-3 voice → the closest Pocket voice (the only
        // engine), before anything reads tts_voice. Covers 2.0.9's af_heart → Heart.
        ConfigManager.migrateVoiceToPocket()
        // Strip the obsolete Stop hook (replaced by the speak MCP tool) from existing installs.
        ConfigManager.migrateRemoveClaudeStopHook()
        // Move a Codex hook still written inline in config.toml over to hooks.json.
        ConfigManager.migrateCodexInlineHook()
        // Replace a connected Pi extension copied by an older app (Pi has no hook to update it).
        ConfigManager.refreshPiExtensionIfStale()
        // Delete the orphaned overlay_lines pref (grip removed with menubar history).
        ConfigManager.removeLegacyOverlayLines()
        // Move a legacy ~/Documents Whisper hub into Application Support before the
        // model is loaded, so an existing 1.5 GB cache isn't re-downloaded.
        ModelStorage.migrateWhisperHubIfNeeded()
        // Prompt for Accessibility permission if not already granted
        accessibilityManager.requestIfNeeded()
        // Clean stale temp/lock/pid files from previous sessions (background, delayed)
        DispatchQueue.global(qos: .utility).asyncAfter(deadline: .now() + 1) {
            _ = ConfigManager.cleanTempFiles()
            ConfigManager.migrateRemoveVoiceTags()
            // Warm the installed-apps cache so the Automation picker is populated
            // before the menu is first opened (the scan is process-cached).
            _ = InstalledApps.all()
        }

        // Register bundled fonts (Outfit body + Fraunces serif). Idempotent — also
        // registered in OpenWhispererApp.init() so faces exist before first layout.
        registerBundledFonts()

        // Wire in-process TTS playback so dictation barge-in can stop it instantly (Phase 3).
        dictationManager.ttsController = serverManager.playback

        // Hide dock icon (menubar-only app)
        NSApp.setActivationPolicy(.accessory)

        // Start hotkey listener immediately so Ctrl works without opening the menubar first
        setupDictation()

        // Kick off the one-time Whisper model download + load so the first dictation
        // isn't blocked on it. Independent of the in-process TTS server (`TTSHTTPServer` on :8000).
        dictationManager.prepareSTT()

        // Seed the will-speak indicator (an armed voice_turn / pending marker can
        // survive an app restart).
        dictationManager.refreshSpeakArmed()

        if setupManager.isSetupComplete {
            serverManager.startAll()
        } else {
            // First run: show the setup sheet rather than dropping the user into Settings
            // with an InstructionWindow of JSON over it. The sheet owns permissions,
            // dictate, voice and agent setup, and carries model-download status in its
            // chrome — which is what Settings → General was standing in for.
            //
            // The completion marker is written when the sheet closes (Done, Skip, or the
            // title-bar button), not before it opens: a marker written up front would mean
            // a crash mid-setup silently skips first run forever.
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { [weak self] in
                guard let self else { return }
                FirstRunWindow.show(appDelegate: self) { [weak self] in
                    self?.setupManager.runFirstLaunchSetup { _ in }
                }
            }
            // The server still starts immediately — setup is not a gate, and a user who
            // skips straight past the sheet should find a working app behind it.
            serverManager.startAll()
        }
    }

    func setupDictation() {
        // Bug 4: guard against duplicate calls from onAppear
        guard !dictationSetupDone else { return }
        dictationSetupDone = true

        // Load saved hotkey preference
        if let saved = try? String(contentsOf: Paths.pttHotkey, encoding: .utf8).trimmingCharacters(in: .whitespacesAndNewlines),
           let key = PTTKey(rawValue: saved) {
            hotkeyManager.pttKey = key
            TranscriptionOverlay.shared.pttKeyLabel = key.label
        }

        // Load saved interaction mode
        dictationManager.interactionMode = InteractionMode.load()
        TranscriptionOverlay.shared.interactionMode = dictationManager.interactionMode

        // Capture the frontmost app PID at the moment the hotkey is pressed down,
        // before recording UI or any window can steal focus away.
        hotkeyManager.onKeyDown = { [weak self] in
            guard let self else { return }
            self.dictationManager.captureTargetApp()
            // Hold-to-talk: start recording on key down
            if self.dictationManager.interactionMode == .holdToTalk {
                self.dictationManager.holdToTalkDown()
            }
        }
        hotkeyManager.onKeyUp = { [weak self] in
            guard let self else { return }
            // Hold-to-talk: stop recording on key up
            if self.dictationManager.interactionMode == .holdToTalk {
                self.dictationManager.holdToTalkUp()
            }
        }
        hotkeyManager.onCombo = { [weak self] in
            guard let self else { return }
            // Hold-to-talk started recording on key down; the press was a shortcut (Ctrl+C),
            // so discard it. Before #26's fix the release was swallowed instead and the
            // recording ran until the next tap.
            if self.dictationManager.interactionMode == .holdToTalk {
                self.dictationManager.holdToTalkCancel()
            }
        }
        hotkeyManager.onToggle = { [weak self] in
            guard let self else { return }
            // Press-to-talk and hands-free use toggle
            if self.dictationManager.interactionMode != .holdToTalk {
                self.dictationManager.toggle()
            }
        }
        hotkeyManager.start()
        UpdateChecker.shared.start()

        TranscriptionOverlay.shared.dictationManager = dictationManager
        TranscriptionOverlay.shared.setupManager = setupManager
        transcriptionHistory.wire(to: dictationManager)

        // Show the overlay on launch unless the user hid it last session
        // (overlay_hidden flag — maintained by TranscriptionOverlay.show()/hide()).
        if !FileManager.default.fileExists(atPath: Paths.overlayHidden.path) {
            TranscriptionOverlay.shared.show()
        }
    }

    func applicationWillTerminate(_ notification: Notification) {
        hotkeyManager.stop()
        serverManager.stopAll(synchronous: true)
        _ = ConfigManager.cleanTempFiles()
    }
}
