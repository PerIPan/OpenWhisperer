import SwiftUI
import OpenWhispererKit

/// Entry point. Normal launch runs the SwiftUI menu-bar app; `--serve-tts` runs a headless
/// native-TTS HTTP server (for testing/diagnostics and CI) without the GUI; `--render-overlay`,
/// `--render-windows` and `--render-screenshots` draw pictures of the app into a folder and end.
@main
enum OpenWhispererMain {
    static func main() {
        if CommandLine.arguments.contains("--serve-tts") {
            ServeTTSMode.run()
        } else if let folder = pictureFolder(after: "--render-overlay") {
            MainActor.assumeIsolated { OverlaySnapshotMode.run(folder: folder) }
        } else if let folder = pictureFolder(after: "--render-windows") {
            MainActor.assumeIsolated { WindowSnapshotMode.run(folder: folder) }
        } else if let folder = pictureFolder(after: "--render-screenshots") {
            // FOR THE OWNER'S CHOICE (asked 28 Dec 2026), see `TranscriptionOverlay.nameUnderWave`.
            let nameLayoutsOnly = CommandLine.arguments.contains("--name-layouts")
            MainActor.assumeIsolated { ScreenshotMode.run(folder: folder, nameLayoutsOnly: nameLayoutsOnly) }
        } else if CommandLine.arguments.contains("--diag-stt") {
            // Headless STT load probe — spins the main run loop (so MainActor work can
            // proceed, unlike a main-thread semaphore wait) and prints the exact
            // WhisperKit load result. Exercises model fetch → ANE compile without mic/TCC.
            Task {
                do {
                    print("DIAG: preparing WhisperKit (offline-first)…")
                    let t0 = Date()
                    _ = try await SpeechTranscriber().prepare()
                    print("DIAG: STT model LOADED OK in \(Int(-t0.timeIntervalSinceNow))s")
                } catch {
                    print("DIAG: STT load FAILED: \(error)")
                    print("DIAG: localizedDescription: \(error.localizedDescription)")
                    exit(1)   // non-zero so CI/scripts see the failure
                }
                exit(0)
            }
            Task {
                try? await Task.sleep(nanoseconds: 240 * 1_000_000_000)
                print("DIAG: TIMEOUT after 240s — load did not complete")
                exit(2)
            }
            RunLoop.main.run()
        } else {
            OpenWhispererApp.main()
        }
    }

    /// The folder named after `flag`; nil when the flag is not there.
    private static func pictureFolder(after flag: String) -> String? {
        guard let index = CommandLine.arguments.firstIndex(of: flag) else { return nil }
        guard CommandLine.arguments.count > index + 1 else {
            FileHandle.standardError.write(Data("usage: OpenWhisperer \(flag) <folder>\n".utf8))
            exit(2)
        }
        return CommandLine.arguments[index + 1]
    }
}

struct OpenWhispererApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) var appDelegate

    init() {
        // Register custom fonts before SwiftUI composes the first layout pass.
        registerBundledFonts()
    }

    var body: some Scene {
        // Plain menu dropdown — the settings themselves live in the branded
        // SettingsWindow (see Settings/SettingsWindow.swift).
        MenuBarExtra {
            MenuBarMenu(appDelegate: appDelegate)
        } label: {
            // Always-visible first-run signal: hourglass while the models load, waveform once ready.
            MenuBarStatusIcon(dictation: appDelegate.dictationManager,
                              server: appDelegate.serverManager,
                              accessibility: appDelegate.accessibilityManager)
        }
        .commands { AppCommands { SettingsWindow.show(appDelegate: appDelegate) } }
    }
}

/// Menubar dropdown contents.
private struct MenuBarMenu: View {
    let appDelegate: AppDelegate
    @ObservedObject private var overlay = TranscriptionOverlay.shared
    /// Observed so the checkmark tracks changes made in Settings → Advanced too.
    @ObservedObject private var dictation: DictationManager
    @ObservedObject private var server: ServerManager
    @ObservedObject private var accessibility: AccessibilityManager
    @ObservedObject private var history: TranscriptionHistory
    @ObservedObject private var updates = UpdateChecker.shared

    init(appDelegate: AppDelegate) {
        self.appDelegate = appDelegate
        self.dictation = appDelegate.dictationManager
        self.server = appDelegate.serverManager
        self.accessibility = appDelegate.accessibilityManager
        self.history = appDelegate.transcriptionHistory
    }

    var body: some View {
        // Read once for both lists below: the only file the menu reads, and at a change of the
        // app's state, not when the menu opens.
        let voice = server.selectedVoice.id

        // What the hourglass waits for. Not a button: there is nothing to do but wait.
        if let loading = SetupModels.current(dictation: dictation, server: server, voice: voice).menuLine {
            Text(loading)
            Divider()
        }

        // Near the top, because it's the one item that is only sometimes there — and the only place
        // most people would ever see it (Settings → General shows it too).
        if let release = updates.available {
            Button(release.menuTitle) { updates.openReleasePage() }
            Divider()
        }

        // What the icon's warning triangle stands for, each opening the tab with the way out.
        let attention = AttentionItem.current(dictation: dictation, server: server,
                                              accessibility: accessibility, voice: voice)
        if !attention.isEmpty {
            ForEach(attention, id: \.menuTitle) { item in
                Button(item.menuTitle) {
                    SettingsWindow.show(tab: item.settingsTab, appDelegate: appDelegate)
                }
            }
            Divider()
        }

        // The shortcut works while this menu is open; `AppCommands` has it for the app's windows.
        Button("Settings…") { SettingsWindow.show(appDelegate: appDelegate) }
            .keyboardShortcut(",", modifiers: .command)

        Toggle(OverlayPresence.menuTitle(activeOnly: overlay.activeOnly), isOn: Binding(
            get: { overlay.isVisible },
            set: { $0 ? overlay.show() : overlay.hide() }
        ))

        // The one place where a dictation that was not typed can be found again; the refusal
        // messages name it, so the title must stay "Recent Dictations".
        Menu("Recent Dictations") {
            if history.items.isEmpty {
                Text("No dictations yet")
            } else {
                Text("Click one to copy it")
                ForEach(Array(history.items.enumerated()), id: \.offset) { _, text in
                    Button(TranscriptHistoryBuffer.menuLabel(text)) {
                        NSPasteboard.general.clearContents()
                        NSPasteboard.general.setString(text, forType: .string)
                    }
                }
                Divider()
                Button("Clear") {
                    history.clear()
                    overlay.clearLines()   // the overlay shows the last of them
                }
            }
            Divider()
            Text(TranscriptHistoryBuffer.footer)
        }

        Button("Record Voice & Text") { RecordingWindow.show() }

        // Quick access on purpose: this gets flipped mid-conversation, which is exactly when
        // you don't want to go hunting through Settings. Same consent + model swap as the
        // Advanced tab — both go through `TranslateToggle`.
        Toggle("Translate to English", isOn: Binding(
            get: { dictation.translateToEnglish },
            set: { TranslateToggle.request($0, on: dictation) }
        ))

        // Silences every agent's spoken replies without touching dictation (#51) — for a call,
        // or music. The icon shows a slashed speaker while it's on, so it can't be forgotten.
        Toggle("Mute Spoken Replies", isOn: Binding(
            get: { dictation.repliesMuted },
            set: { dictation.setRepliesMuted($0) }
        ))

        Divider()

        // The setup sheet's "Skip setup" tooltip promises you can reopen it from here, and
        // a first run that can only ever happen once is hostile anyway: connecting a second
        // agent, or granting a permission you skipped, is exactly when you want it back.
        Button("Setup…") {
            FirstRunWindow.show(appDelegate: appDelegate) {
                appDelegate.setupManager.markComplete()
            }
        }

        Button("Quit Open Whisperer") { NSApplication.shared.terminate(nil) }
            .keyboardShortcut("q", modifiers: .command)
    }
}

/// The menu-bar icon (`MenuBarIcon`): an hourglass while a model is still loading (most visible on
/// the very first launch), a speaker while a dictated turn is armed to be spoken (the will-speak
/// indicator), a slashed speaker while spoken replies are muted, a warning triangle for anything in
/// `AttentionItem`, and the waveform otherwise. With Settings closed it is the only such signal.
private struct MenuBarStatusIcon: View {
    @ObservedObject var dictation: DictationManager
    @ObservedObject var server: ServerManager
    @ObservedObject var accessibility: AccessibilityManager

    var body: some View {
        let voice = server.selectedVoice.id   // read once, as in the menu
        // The voice model counts too: until it is ready no reply is spoken (owner, 3 Nov 2026: no
        // stand-in voice), as Kokoro's load once held the server in .starting. The menu says what
        // loads from the same list, so an hourglass always has its line.
        let loading = !SetupModels.current(dictation: dictation, server: server, voice: voice).working.isEmpty
        let icon = MenuBarIcon.current(
            attention: AttentionItem.current(dictation: dictation, server: server,
                                             accessibility: accessibility, voice: voice),
            loading: loading, repliesMuted: dictation.repliesMuted, willSpeak: dictation.speakArmed)
        icon.image
    }
}
