import AppKit
import OpenWhispererKit
import SwiftUI

/// `OpenWhisperer --render-windows <folder>`: the app's five windows, as `SettingsWindow` and the
/// others make them, drawn into PNG files: every Settings tab, every pane of first-run setup, and
/// the three small ones. For looking at them on a Mac without a display, and for comparing a
/// change before and after.
///
/// The theme is the stored one (`ui_theme`), and the only setting that is read. The login item of the
/// Mac is read too, for General, and never changed. A theme that follows the Mac is drawn twice,
/// light and dark.
///
/// **Nothing is shown, stored, asked for or started.** Every setting and every agent's file is read
/// and written in an empty home folder of the mode's own (`SnapshotHome`), the recorder is one that
/// never asks, and the server and the models are only said to run (`StagedApp`).
///
/// **What a picture cannot show:** the glass and the blur, which the window server draws. Behind the
/// window is the page itself, with the theme's own wash over it, and that is harder to read on than
/// the real, frosted glass. The titlebar is that of a window that is not the active one. Nothing about
/// the pointer, open lists, help bubbles, menus or motion.
enum WindowSnapshotMode {
    private static let margin: CGFloat = 24
    /// By eye, near that of a titled window on macOS 26. The window server cuts it, so it is not known here.
    private static let cornerRadius: CGFloat = 16

    @MainActor
    static func run(folder: String) -> Never {
        let out = SnapshotDrawing.folder(folder, mode: "render-windows")
        // Settings that open the parts of a tab which are folded away by default.
        let home = SnapshotHome.enter(mode: "render-windows", settings: [
            "stt_vocabulary": "Open Whisperer\nPocket TTS\nWhisperKit\n", "auto_focus_app": "Code", "auto_submit": "on",
        ])
        SnapshotDrawing.actAsOnADisplay()
        let app = StagedApp()
        let theme = ThemeManager.shared.theme
        let surfaces = ThemeManager.surfaces
        var report = ["theme: \(theme.rawValue)" + (surfaces.isGlass
            ? ", light \(surfaces.light), dark \(surfaces.dark)" : ", solid windows")]
        var failed = false
        for form in forms(of: theme) {
            for scene in app.scenes {
                // Each scene's window and views are freed before the next is made.
                autoreleasepool {
                    app.stage(scene.condition)
                    let window = scene.make()
                    if let appearance = form.appearance { window.appearance = appearance }
                    settle(window)
                    let file = "\(form.name)-\(scene.name).png"
                    let size = window.frame.size
                    var line = "\(file): window \(SnapshotDrawing.measure(size))"
                    if let scrolls = longestScroll(in: window) { line += ", scrolls \(scrolls)" }
                    let faults = faults(of: window, whole: scene.whole)
                    if let png = picture(of: window), (try? png.write(to: out.appendingPathComponent(file))) != nil {
                        line += ", " + SnapshotDrawing.pixels(of: png)
                    } else {
                        line += ", NOT WRITTEN"
                        failed = true
                    }
                    if !faults.isEmpty {
                        failed = true
                        line += ", " + faults.joined(separator: ", ")
                    }
                    report.append(line)
                    window.contentViewController = nil
                    window.close()
                }
            }
        }
        let listing = report.joined(separator: "\n") + "\n"
        do {
            try listing.write(to: out.appendingPathComponent("\(theme.rawValue)-windows.txt"), atomically: true, encoding: .utf8)
        } catch {
            home.end("the list of pictures could not be written: \(error.localizedDescription)", code: 1)
        }
        FileHandle.standardOutput.write(Data(listing.utf8))
        home.end(code: failed ? 1 : 0)
    }

    /// The looks a theme has: one, or a light and a dark one when it follows the Mac.
    static func forms(of theme: OWTheme) -> [(name: String, appearance: NSAppearance?)] {
        guard theme.appearance == .followsSystem else { return [(theme.rawValue, nil)] }
        return [("\(theme.rawValue)-light", NSAppearance(named: .aqua)), ("\(theme.rawValue)-dark", NSAppearance(named: .darkAqua))]
    }

    /// Let the views load, report their sizes and lay themselves out again.
    @MainActor
    static func settle(_ window: NSWindow) {
        for _ in 0..<6 {
            window.layoutIfNeeded()
            RunLoop.main.run(until: Date().addingTimeInterval(0.03))
        }
        window.layoutIfNeeded()
    }

    // MARK: - What can be measured

    /// The backdrop is the back of the root view: where it ends, the root view ends.
    @MainActor
    static func faults(of window: NSWindow, whole: Bool) -> [String] {
        guard let content = window.contentView, let backdrop = views(OWBackdropView.self, in: content).first else {
            return ["HAS NO BACKDROP"]
        }
        var faults = SnapshotDrawing.blur(of: content).map { [$0] } ?? []
        let bounds = NSRect(origin: .zero, size: window.frame.size)
        let ground = backdrop.convert(backdrop.bounds, to: nil)
        if !bounds.insetBy(dx: -0.5, dy: -0.5).contains(ground) {
            faults.append("IS CUT OFF: the view needs \(SnapshotDrawing.measure(ground.size))")
        } else if !ground.insetBy(dx: -0.5, dy: -0.5).contains(bounds) {
            faults.append("DOES NOT FILL ITS WINDOW: the view has \(SnapshotDrawing.measure(ground.size))")
        }
        if let past = SnapshotDrawing.overflow(of: content), past > 2 {   // a soft edge is no fault
            faults.append("IS CUT OFF: something is drawn \(Int(past)) pt or more outside it")
        }
        // A scroll view cuts what is too wide for it, so that is caught in the whole tab or pane.
        if whole, let scrolls = longestScroll(in: window) { faults.append("STILL SCROLLS: \(scrolls)") }
        return faults
    }

    /// "884 pt in 620": how much a window holds, and how much of it shows at once.
    @MainActor
    private static func longestScroll(in window: NSWindow) -> String? {
        guard let content = window.contentView else { return nil }
        return views(NSScrollView.self, in: content)
            .compactMap { scroll in scroll.documentView.map { ($0.frame.height, scroll.contentView.bounds.height) } }
            .filter { $0.0 > $0.1 + 0.5 }
            .max { $0.0 < $1.0 }
            .map { "\(SnapshotDrawing.points($0.0)) pt in \(SnapshotDrawing.points($0.1))" }
    }

    @MainActor
    static func views<V: NSView>(_ type: V.Type, in view: NSView) -> [V] {
        (view as? V).map { [$0] } ?? view.subviews.flatMap { views(type, in: $0) }
    }

    // MARK: - Drawing

    /// The window over the three pages, side by side, titlebar included.
    @MainActor
    private static func picture(of window: NSWindow) -> Data? {
        guard let content = window.contentView, let frame = content.superview else { return nil }
        views(OWBackdropView.self, in: content).forEach { $0.dropGlass() }
        window.layoutIfNeeded()
        guard let drawn = SnapshotDrawing.bitmap(of: frame) else { return nil }
        return SnapshotDrawing.sheet(of: window.frame.size, margin: margin, cornerRadius: cornerRadius) {
            SnapshotDrawing.draw(drawn, in: $0)
        }
    }
}

/// The objects behind the windows, told what to show. Nothing in them runs. For `--render-windows` and
/// `--render-screenshots`.
@MainActor
final class StagedApp {
    enum Condition {
        case ready, starting, problems
        /// "Translate to English" is on, and its model gets ready, or failed to load. The rest is ready.
        case translationStarting, translationFailed
        /// Its files are on their way, or did not come, and the normal model works. All is ready.
        case translationDownloading, translationNotDownloaded
    }

    struct Scene {
        let name: String
        var condition = Condition.ready
        /// The whole tab or pane, without scrolling.
        var whole = false
        let make: () -> NSWindow
    }

    private let server = ServerManager()
    private let dictation = DictationManager(recorder: AudioRecorder(skipPermissionCheck: true))
    private let accessibility = AccessibilityManager(watches: false)

    init() {
        TranscriptionOverlay.shared.isVisible = true   // switched on, as by default; its window is made only by `show()`
    }

    func stage(_ condition: Condition) {
        let translating = [.translationStarting, .translationFailed, .translationDownloading, .translationNotDownloaded].contains(condition)
        accessibility.isGranted = condition == .ready || translating
        dictation.recorder.micPermission = condition == .ready || translating
        let download: TranslationDownload = condition == .translationDownloading ? .running
            : condition == .translationNotDownloaded ? .failed : .none
        dictation.stage(translating: translating, download: download)
        dictation.sttModelReady = condition == .ready || download != .none
        dictation.sttFailed = condition == .problems || condition == .translationFailed
        dictation.error = condition == .problems ? "The microphone could not be opened." : nil
        switch condition {
        case .ready:
            dictation.sttStatus = nil
            server.stage(.running, voice: .ready)
        case .starting:
            dictation.sttStatus = "Downloading the speech model… 42% of about 1.5 GB (one-time)."
            server.stage(.running, voice: .downloading(received: 120_000_000, total: PocketReadiness.totalBytes(PocketTTS.english)))
        case .translationStarting:
            dictation.sttStatus = TranslationModelText.preparing
            server.stage(.running, voice: .ready)
        case .translationDownloading:
            dictation.sttStatus = TranslationModelText.downloading(percent: 42)
            server.stage(.running, voice: .ready)
        case .translationNotDownloaded:
            dictation.sttStatus = TranslationModelText.notDownloaded(URLError(
                .notConnectedToInternet, userInfo: [NSLocalizedDescriptionKey: "The Internet connection appears to be offline."]))
            server.stage(.running, voice: .ready)
        case .translationFailed:
            dictation.sttStatus = "Speech model failed to load: the network connection was lost."
            server.stage(.running, voice: .ready)
        case .problems:
            dictation.sttStatus = "Speech model failed to load: the network connection was lost."
            server.stage(.error, failure: VoiceServerStatus.startFailure(port: TTSPort.defaultPort, inUse: true, reason: ""),
                         voice: .failed(reason: "the network connection was lost", retryAt: nil))
        }
    }

    /// What the app would ask the user to look at now: nothing when all is ready.
    var attention: [AttentionItem] {
        AttentionItem.current(dictation: dictation, server: server, accessibility: accessibility)
    }

    var scenes: [Scene] {
        var scenes: [Scene] = []
        for tab in SettingsTab.allCases {
            scenes.append(Scene(name: "settings-\(tab.rawValue)") { self.settings(tab) })
            scenes.append(Scene(name: "settings-\(tab.rawValue)-whole", whole: true) { self.settings(tab, scrolls: false) })
        }
        for tab in SettingsTab.allCases where tab != .agents {   // which shows none of them
            scenes.append(Scene(name: "settings-\(tab.rawValue)-problems", condition: .problems, whole: true) {
                self.settings(tab, scrolls: false)
            })
        }
        for tab in [SettingsTab.dictation, .advanced] {
            scenes.append(Scene(name: "settings-\(tab.rawValue)-translation-loading", condition: .translationStarting, whole: true) {
                self.settings(tab, scrolls: false)
            })
        }
        for tab in [SettingsTab.general, .dictation, .advanced] {
            scenes.append(Scene(name: "settings-\(tab.rawValue)-translation-downloading", condition: .translationDownloading, whole: true) {
                self.settings(tab, scrolls: false)
            })
        }
        scenes.append(Scene(name: "settings-advanced-translation-not-downloaded", condition: .translationNotDownloaded, whole: true) {
            self.settings(.advanced, scrolls: false)
        })
        scenes.append(Scene(name: "settings-general-translation-failed", condition: .translationFailed, whole: true) {
            self.settings(.general, scrolls: false)
        })
        for pane in FirstRunPane.allCases {
            // The models come in while setup is open: under the last pane they are there.
            let condition: Condition = pane.isLast ? .ready : .starting
            scenes.append(Scene(name: "setup-\(pane)", condition: condition) { self.setup(pane) })
            scenes.append(Scene(name: "setup-\(pane)-whole", condition: condition, whole: true) { self.setup(pane, scrolls: false) })
        }
        scenes.append(Scene(name: "setup-agent-connected") { self.setupAfterConnect() })
        scenes.append(Scene(name: "setup-agent-connected-whole", whole: true) { self.setupAfterConnect(scrolls: false) })
        scenes.append(Scene(name: "setup-permissions-problems", condition: .problems) { self.setup(.permissions) })
        scenes.append(Scene(name: "recording") { RecordingWindow.make() })
        scenes.append(Scene(name: "vocabulary") { VocabularyWindow.make() })
        scenes.append(Scene(name: "instructions") {
            InstructionWindow(title: "Step 1: Claude Code voice (hook + speak tool)", instructions: Self.instructions).make()
        })
        return scenes
    }

    func settings(_ tab: SettingsTab, scrolls: Bool = true) -> NSWindow {
        SettingsWindow.make(SettingsSelection(tab: tab), server: server, dictation: dictation,
                            accessibility: accessibility, scrolls: scrolls)
    }

    /// The last pane after Connect was pressed for Codex, whose answer is the longest. The answer comes
    /// when the pane is up, as after a press, so that the picture shows what the strip leaves of the list.
    private func setupAfterConnect(scrolls: Bool = true) -> NSWindow {
        let selection = FirstRunSelection()
        let window = setup(.agent, scrolls: scrolls, selection: selection)
        WindowSnapshotMode.settle(window)
        selection.answer = FirstRunAnswer(platform: .codexCLI, ok: true, message: "Connected: the hook and the speak tool are in place.")
        return window
    }

    private func setup(_ pane: FirstRunPane, scrolls: Bool = true, selection: FirstRunSelection = FirstRunSelection()) -> NSWindow {
        selection.pane = pane
        return FirstRunWindow.make(selection, server: server, dictation: dictation,
                                   accessibility: accessibility, scrolls: scrolls)
    }

    /// A sample in the shape of the real ones, without this Mac's paths.
    private static let instructions = """
        OpenWhisperer adds voice to Claude Code in two pieces. "Connect" writes
        both; to do it by hand:

        1) UserPromptSubmit hook (in ~/.claude/settings.json)

           {
             "hooks": {
               "UserPromptSubmit": [{
                 "hooks": [{ "type": "command", "command": "/Applications/OpenWhisperer.app/Contents/Resources/hooks/voice-context.sh" }]
               }]
             }
           }

        2) The `speak` MCP tool (in ~/.claude.json)

           claude mcp add --scope user --transport http \\
             OpenWhisperer http://localhost:8000/mcp

        Then RESTART Claude Code so it loads the tool. Verify with:  /mcp
        """
}
