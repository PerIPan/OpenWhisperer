import AppKit
import OpenWhispererKit
import SwiftUI

/// `OpenWhisperer --render-windows <folder>`: the app's five windows, as `SettingsWindow` and the
/// others make them, drawn into PNG files: every Settings tab, every pane of first-run setup, and
/// the three small ones. For looking at them on a Mac without a display, and for comparing a
/// change before and after.
///
/// The theme is the stored one (`ui_theme`), and the only stored thing that is read. A theme that
/// follows the Mac is drawn twice, light and dark.
///
/// **Nothing is shown, stored, asked for or started.** A tab that opens is not a passive thing: it
/// checks the microphone's permission, which asks for it the first time; it stores what it has just
/// read; a chosen voice starts the download of its model, a stored Hands-Free opens the microphone.
/// So every setting and every agent's file is read and written in an empty home folder of the
/// mode's own, removed at the end (`Paths.useStandIn`), the recorder is one that never asks, and
/// the server and the models are only said to run.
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
        let home = FileManager.default.temporaryDirectory.appendingPathComponent("ow-pictures-\(UUID().uuidString)")
        func end(_ failure: String?, code: Int32) -> Never {
            if let failure { FileHandle.standardError.write(Data("render-windows: \(failure)\n".utf8)) }
            try? FileManager.default.removeItem(at: home)
            exit(code)
        }
        do {
            try furnish(home)
        } catch {
            end("cannot make a folder to work in: \(error.localizedDescription)", code: 1)
        }
        guard Paths.useStandIn(home: home) else {
            end("a setting was read too early; nothing is drawn, so that none is changed", code: 1)
        }

        registerBundledFonts()
        NSApplication.shared.setActivationPolicy(.accessory)
        // Without a login session macOS hands out an empty icon; the logo is in Settings.
        if let logo = Bundle.main.url(forResource: "AppIcon", withExtension: "icns").flatMap(NSImage.init(contentsOf:)) {
            NSApplication.shared.applicationIconImage = logo
        }
        let app = StagedApp()
        let theme = ThemeManager.shared.theme
        let surfaces = ThemeManager.surfaces
        var report = ["theme: \(theme.rawValue)" + (surfaces.isGlass
            ? ", wash \(OWSurfaces.washOpacity), card \(surfaces.card), plate \(surfaces.plate)" : ", solid windows")]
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
                    var line = "\(file): window \(measure(size))"
                    if let scrolls = longestScroll(in: window) { line += ", scrolls \(scrolls)" }
                    let faults = faults(of: window, whole: scene.whole)
                    if let png = picture(of: window), (try? png.write(to: out.appendingPathComponent(file))) != nil {
                        let pixels = NSBitmapImageRep(data: png)
                        line += ", picture \(pixels?.pixelsWide ?? 0)x\(pixels?.pixelsHigh ?? 0) px"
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
            end("the list of pictures could not be written: \(error.localizedDescription)", code: 1)
        }
        FileHandle.standardOutput.write(Data(listing.utf8))
        end(nil, code: failed ? 1 : 0)
    }

    /// The home folder the mode works in: the stored theme, and settings that open the parts of a tab
    /// which are folded away by default.
    private static func furnish(_ home: URL) throws {
        let settings = home.appendingPathComponent("Library/Application Support/OpenWhisperer")
        try FileManager.default.createDirectory(at: settings, withIntermediateDirectories: true,
                                                attributes: [.posixPermissions: 0o700])
        let theme = Paths.settingsFolder.appendingPathComponent("ui_theme")
        if FileManager.default.fileExists(atPath: theme.path) {
            try FileManager.default.copyItem(at: theme, to: settings.appendingPathComponent("ui_theme"))
        }
        for (name, value) in ["stt_vocabulary": "Open Whisperer\nPocket TTS\nWhisperKit\n",
                              "auto_focus_app": "Code", "auto_submit": "on"] {
            try value.write(to: settings.appendingPathComponent(name), atomically: true, encoding: .utf8)
        }
    }

    /// The looks a theme has: one, or a light and a dark one when it follows the Mac.
    private static func forms(of theme: OWTheme) -> [(name: String, appearance: NSAppearance?)] {
        guard theme.appearance == .followsSystem else { return [(theme.rawValue, nil)] }
        return [("\(theme.rawValue)-light", NSAppearance(named: .aqua)), ("\(theme.rawValue)-dark", NSAppearance(named: .darkAqua))]
    }

    /// Let the views load, report their sizes and lay themselves out again.
    @MainActor
    private static func settle(_ window: NSWindow) {
        for _ in 0..<6 {
            window.layoutIfNeeded()
            RunLoop.main.run(until: Date().addingTimeInterval(0.03))
        }
        window.layoutIfNeeded()
    }

    // MARK: - What can be measured

    /// The backdrop is the back of the root view: where it ends, the root view ends.
    @MainActor
    private static func faults(of window: NSWindow, whole: Bool) -> [String] {
        guard let content = window.contentView, let backdrop = views(OWBackdropView.self, in: content).first else {
            return ["HAS NO BACKDROP"]
        }
        var faults: [String] = []
        let bounds = NSRect(origin: .zero, size: window.frame.size)
        let ground = backdrop.convert(backdrop.bounds, to: nil)
        if !bounds.insetBy(dx: -0.5, dy: -0.5).contains(ground) {
            faults.append("IS CUT OFF: the view needs \(measure(ground.size))")
        } else if !ground.insetBy(dx: -0.5, dy: -0.5).contains(bounds) {
            faults.append("DOES NOT FILL ITS WINDOW: the view has \(measure(ground.size))")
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
            .map { "\(Int($0.0)) pt in \(Int($0.1))" }
    }

    @MainActor
    private static func views<V: NSView>(_ type: V.Type, in view: NSView) -> [V] {
        (view as? V).map { [$0] } ?? view.subviews.flatMap { views(type, in: $0) }
    }

    private static func measure(_ size: NSSize) -> String { "\(Int(size.width))x\(Int(size.height)) pt" }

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

/// The objects behind the windows, told what to show. Nothing in them runs.
@MainActor
private final class StagedApp {
    enum Condition { case ready, starting, problems }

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
        let ready = condition == .ready
        accessibility.isGranted = ready
        dictation.recorder.micPermission = ready
        dictation.sttModelReady = ready
        dictation.sttFailed = condition == .problems
        dictation.error = condition == .problems ? "The microphone could not be opened." : nil
        switch condition {
        case .ready:
            dictation.sttStatus = nil
            server.stage(.running, voice: .ready)
        case .starting:
            dictation.sttStatus = "Downloading the speech model… 42% of about 1.5 GB (one-time)."
            server.stage(.running, voice: .downloading(received: 120_000_000, total: PocketReadiness.totalBytes(PocketTTS.english)))
        case .problems:
            dictation.sttStatus = "Speech model failed to load: the network connection was lost."
            server.stage(.error, failure: VoiceServerStatus.startFailure(port: TTSPort.defaultPort, inUse: true, reason: ""),
                         voice: .failed(reason: "the network connection was lost", retryAt: nil))
        }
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
        for pane in FirstRunPane.allCases {
            // The models come in while setup is open: under the last pane they are there.
            let condition: Condition = pane.isLast ? .ready : .starting
            scenes.append(Scene(name: "setup-\(pane)", condition: condition) { self.setup(pane) })
            scenes.append(Scene(name: "setup-\(pane)-whole", condition: condition, whole: true) { self.setup(pane, scrolls: false) })
        }
        scenes.append(Scene(name: "setup-permissions-problems", condition: .problems) { self.setup(.permissions) })
        scenes.append(Scene(name: "recording") { RecordingWindow.make() })
        scenes.append(Scene(name: "vocabulary") { VocabularyWindow.make() })
        scenes.append(Scene(name: "instructions") {
            InstructionWindow(title: "Step 1: Claude Code voice (hook + speak tool)", instructions: Self.instructions).make()
        })
        return scenes
    }

    private func settings(_ tab: SettingsTab, scrolls: Bool = true) -> NSWindow {
        SettingsWindow.make(SettingsSelection(tab: tab), server: server, dictation: dictation,
                            accessibility: accessibility, scrolls: scrolls)
    }

    private func setup(_ pane: FirstRunPane, scrolls: Bool = true) -> NSWindow {
        let selection = FirstRunSelection()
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
