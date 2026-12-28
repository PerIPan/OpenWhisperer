import AppKit
import Combine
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
    private var grantSink: AnyCancellable?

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
        // Point a connected agent's hook at this app when the script it names no longer exists.
        ConfigManager.repairAgentHooks()
        // Replace a connected Pi extension copied by an older app (Pi has no hook to update it).
        ConfigManager.refreshPiExtensionIfStale()
        // Delete what Hands-Free heard and wrote to the debug log through 2.1.1.
        DebugLog.removeHeardText()
        // Move this app's Whisper model from ~/Documents into Application Support, in the
        // background. The model is loaded only after that, so it isn't downloaded again.
        ModelStorage.migrateWhisperHubIfNeeded()
        DictationManager.sweepVoiceTurns()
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
        dictationManager.voiceServerRuns = { [weak self] in self?.serverManager.status == .running }

        // Hide dock icon (menubar-only app)
        NSApp.setActivationPolicy(.accessory)

        // Start hotkey listener immediately so Ctrl works without opening the menubar first
        setupDictation()

        // Kick off the one-time Whisper model download + load so the first dictation
        // isn't blocked on it. Independent of the in-process TTS server (`TTSHTTPServer` on :8000).
        dictationManager.reloadSTTForChoiceChange()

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
                    self?.setupManager.markComplete()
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

        TriggerKey.apply(TriggerKey.stored, to: hotkeyManager)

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
            // Hold-to-talk started recording on key down; the press was a shortcut (Ctrl+C,
            // Ctrl+click), so discard it, or finish it untyped when it came late in a dictation.
            // Before #26's fix the release was swallowed instead and the recording ran until the
            // next tap.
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
        transcriptionHistory.wire(to: dictationManager)

        // The microphone and Speech Recognition, allowed in System Settings while no window of the
        // app is in front.
        accessibilityManager.onLook = { [weak self] in self?.dictationManager.lookForMissingPermissions() }

        // Both grants live in objects inside the manager, which SwiftUI does not observe: without
        // this, the menubar icon and the Grant rows stay as they were until something else changes.
        grantSink = dictationManager.recorder.$micPermission.removeDuplicates()
            .combineLatest(dictationManager.keywordDetector.$permissionGranted.removeDuplicates())
            .dropFirst()
            .receive(on: DispatchQueue.main)
            .sink { [weak self] _ in self?.dictationManager.objectWillChange.send() }

        // Show the overlay on launch unless the user hid it last session
        // (overlay_hidden flag — maintained by TranscriptionOverlay.show()/hide()).
        if !FileManager.default.fileExists(atPath: Paths.overlayHidden.path) {
            TranscriptionOverlay.shared.show()
        }
    }

    /// The app was opened again while it runs (Finder, Spotlight, Launchpad). It has no Dock
    /// icon and no window to bring forward, so through 2.1 this did nothing. With the menubar
    /// icon out of sight (macOS hides the icons it has no room for, beside a notch or under a
    /// long menu) that left no way to reach the app but to quit it. Settings is opened, whatever
    /// else is open: the overlay is a window too, so `flag` says nothing here.
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        logMenuBarIcon()
        SettingsWindow.show(appDelegate: self)
        return false
    }

    /// Where the menubar icon is when the app is opened again: a report of a lost icon can then
    /// tell "no room in the menu bar" (a window that is there, and covered or off the screen)
    /// from "no icon at all". No cause is settled yet (26 Dec 2026).
    private func logMenuBarIcon() {
        let icons = NSApp.windows.filter { $0.className.contains("StatusBar") }
        guard !icons.isEmpty else {
            NSLog("Reopened: no menubar icon window")
            return
        }
        for window in icons {
            NSLog("Reopened: menubar icon frame %@, visible %d, on its screen %d, covered %d",
                  NSStringFromRect(window.frame), window.isVisible ? 1 : 0,
                  (window.screen?.frame.intersects(window.frame) ?? false) ? 1 : 0,
                  window.occlusionState.contains(.visible) ? 0 : 1)
        }
    }

    /// A window of the app came to the front, perhaps after a permission was changed in System
    /// Settings.
    func applicationDidBecomeActive(_ notification: Notification) {
        dictationManager.recorder.refreshPermission()
        dictationManager.keywordDetector.checkPermission()
    }

    func applicationWillTerminate(_ notification: Notification) {
        hotkeyManager.stop()
        serverManager.stopAll(synchronous: true)
        _ = ConfigManager.cleanTempFiles()
    }
}
