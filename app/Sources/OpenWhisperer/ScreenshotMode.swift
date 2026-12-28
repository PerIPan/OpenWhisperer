import AppKit
import OpenWhispererKit
import SwiftUI

/// `OpenWhisperer --render-screenshots <folder>`: pictures of the app that are made to be shown, for
/// the README and the website: the Settings window's tabs, and the overlay, in the stored theme.
/// `scripts/screenshots.sh` builds the app and runs it.
///
/// **What is the app's own drawing:** the whole window as `SettingsWindow` makes it, its titlebar
/// included, and the overlay's content, at two pixels per point. In a glass theme the system's
/// glass is left out, as in `--render-windows`: it does not draw off screen.
///
/// **What stands in** (`ScreenshotDrawing`): the backdrop, the glass (the backdrop blurred, under
/// the app's own tint), and the window's shape, shadow and edge.
///
/// **What is shown is staged:** the models are ready, the server runs, the permissions are granted,
/// Claude Code and Antigravity are connected, and hcGUI has just called. The app can be in that
/// state, and draws it itself. Nothing is put on a display, stored, asked for or started, as in
/// `--render-windows`: it works in a home folder of its own (`SnapshotHome`), with `StagedApp`.
enum ScreenshotMode {
    /// By eye: room for the shadow, and enough backdrop to see that the window stands on something.
    private static let margin: CGFloat = 36
    /// Measured in the corners of the photographs of 2.1.0 taken on a display.
    private static let windowCorner: CGFloat = 12.25

    /// FOR THE OWNER'S CHOICE (asked 28 Dec 2026): with `--name-layouts` after the folder only
    /// `nameLayouts` is drawn. `scripts/screenshots.sh` never asks for it: those are not for the README.
    @MainActor
    static func run(folder: String, nameLayoutsOnly: Bool = false) -> Never {
        let out = SnapshotDrawing.folder(folder, mode: "render-screenshots")
        let home = SnapshotHome.enter(mode: "render-screenshots", settings: [
            "stt_vocabulary": "Open Whisperer\nPocket TTS\nWhisperKit\n",
        ])
        SnapshotDrawing.actAsOnADisplay()
        drawTitlebarsAsActive()
        let app = StagedApp()
        app.stage(.ready)
        // Connected by the app itself, in the agents' files of this home folder.
        for platform in [Platform.claudeCode, .antigravity] {
            let result = ConfigManager.applyHook(for: platform)
            if !result.success { home.end("\(platform.label) is not connected: \(result.message)", code: 1) }
        }

        let theme = ThemeManager.shared.theme
        if theme.isGlass, !ThemeManager.surfaces.isGlass {
            home.end("Reduce Transparency is on, so \(theme.label) would be drawn solid", code: 1)
        }
        var report = ["theme: \(theme.rawValue)"]
        var failed = false
        func save(_ png: Data?, as name: String, _ size: NSSize, faults: [String] = []) {
            var line = "\(name).png: \(SnapshotDrawing.measure(size))"
            if let png, (try? png.write(to: out.appendingPathComponent("\(name).png"))) != nil {
                line += ", \(SnapshotDrawing.pixels(of: png)), \(png.count / 1024) KB"
            } else {
                line += ", NOT WRITTEN"
                failed = true
            }
            if !faults.isEmpty { failed = true }
            report.append(([line] + faults).joined(separator: ", "))
        }

        for form in WindowSnapshotMode.forms(of: theme) {
            // For the overlay too, which follows the Mac in a theme that does. No menubar icon here.
            NSApplication.shared.appearance = form.appearance
            let suffix = form.appearance == nil ? "" : form.name.dropFirst(theme.rawValue.count)
            var common: NSSize?
            for shot in nameLayoutsOnly ? [] : Shot.allCases {
                // Each window and its views are freed before the next is made.
                autoreleasepool {
                    if shot == .integrations { TTSHTTPServer.integrationCalls.note(userAgent: Integration.hcGUI.product) }
                    let window = app.settings(shot.tab)
                    WindowSnapshotMode.settle(window)
                    var faults = WindowSnapshotMode.faults(of: window, whole: false)
                        + app.attention.map { "SHOWS A PROBLEM: \($0.menuTitle)" }
                    if shot == .integrations, !scrollToEnd(window) { faults.append("HAS NOTHING TO SCROLL: Integrations is closed") }
                    if window.frame.size != common ?? window.frame.size { faults.append("HAS ANOTHER SIZE than the first") }
                    common = common ?? window.frame.size
                    save(picture(of: window), as: shot.rawValue + suffix, window.frame.size, faults: faults)
                    window.contentViewController = nil
                    window.close()
                }
            }
            for scene in nameLayoutsOnly ? nameLayouts : [overlay] {
                autoreleasepool {
                    let staged = TranscriptionOverlay.shared.stage(scene, screen: OverlaySnapshotMode.screen)
                    save(staged.flatMap(picture), as: scene.name + suffix, staged?.size ?? .zero,
                         faults: SnapshotDrawing.blur(of: staged?.content).map { [$0] } ?? [])
                }
            }
        }
        let listing = report.joined(separator: "\n") + "\n"
        do {
            try listing.write(to: out.appendingPathComponent("screenshots.txt"), atomically: true, encoding: .utf8)
        } catch {
            home.end("the list of pictures could not be written: \(error.localizedDescription)", code: 1)
        }
        FileHandle.standardOutput.write(Data(listing.utf8))
        home.end(code: failed ? 1 : 0)
    }

    // MARK: - What is shown

    /// The Settings pictures, by their file names, in this order: from `integrations` on, hcGUI counts
    /// as connected for ten seconds, and `agents` shows the section closed.
    private enum Shot: String, CaseIterable {
        case dictation, voice, agents, integrations, advanced, general

        var tab: SettingsTab {
            switch self {
            case .dictation: return .dictation
            case .voice: return .voice
            case .agents, .integrations: return .agents
            case .advanced: return .advanced
            case .general: return .general
            }
        }
    }

    /// The next dictation is being recorded while the text of the last one is still in view, as it is
    /// for some seconds in the app's own settings. Wider than the overlay starts out (180), as if
    /// dragged: the sentence stands on one line.
    private static let overlay = TranscriptionOverlay.Scene(
        name: "overlay", width: 240, recorder: .recording, texts: ["Get me the project summary."],
        newestIsFresh: true, levels: OverlaySnapshotMode.speech)

    /// FOR THE OWNER'S CHOICE (asked 28 Dec 2026), REMOVE WITH THE LAYOUT NOT CHOSEN: who speaks, in both
    /// layouts (`TranscriptionOverlay.nameUnderWave`): a short name, one that is too long, and the short
    /// one right above the reader's own last dictation, as when its answer is read aloud.
    private static let nameLayouts: [TranscriptionOverlay.Scene] = [
        ("atlas", "atlas", []), ("long", OverlaySnapshotMode.longName, []),
        ("atlas-text", "atlas", ["Run the tests again and tell me what fails."]),
    ].flatMap { (file: String, name: String, texts: [String]) in
        [(false, "in-the-row"), (true, "under-the-wave")].map { under, layout in
            .init(name: "\(file)-\(layout)", speaking: true, from: name, nameUnderWave: under, texts: texts, pinned: texts.count)
        }
    }

    /// Show the tab's last card, whole. False when all of the tab is in view already.
    @MainActor
    private static func scrollToEnd(_ window: NSWindow) -> Bool {
        guard let content = window.contentView,
              let scroll = WindowSnapshotMode.views(NSScrollView.self, in: content).first, let tab = scroll.documentView else { return false }
        let end = tab.frame.height - scroll.contentView.bounds.height
        guard end > 0 else { return false }
        scroll.contentView.scroll(to: NSPoint(x: 0, y: tab.isFlipped ? end : 0))
        scroll.reflectScrolledClipView(scroll.contentView)
        // On a display it shows while the tab is scrolled, then fades. Here it would stay.
        if scroll.scrollerStyle == .overlay { scroll.verticalScroller?.isHidden = true }
        WindowSnapshotMode.settle(window)
        return true
    }

    // MARK: - Drawing

    /// An answer a window gets from the user, given for it before any window is made: a window with a
    /// titlebar is the active one. AppKit then draws its own active titlebar. The question is not a
    /// public one: should a macOS stop asking it, the titlebar is drawn grey, as that of a window
    /// behind another.
    @MainActor
    private static func drawTitlebarsAsActive() {
        let isActive: @convention(block) (NSWindow) -> Bool = { $0.styleMask.contains(.titled) }
        SnapshotDrawing.answer(NSSelectorFromString("hasKeyAppearance"), isActive)
    }

    @MainActor
    private static func picture(of window: NSWindow) -> Data? {
        guard let content = window.contentView, let frame = content.superview else { return nil }
        WindowSnapshotMode.views(OWBackdropView.self, in: content).forEach { $0.dropGlass() }
        window.layoutIfNeeded()
        guard let drawing = SnapshotDrawing.bitmap(of: frame) else { return nil }
        let appearance = window.effectiveAppearance
        return ScreenshotDrawing.picture(of: .init(
            size: window.frame.size, cornerRadius: windowCorner,
            isGlass: ThemeManager.surfaces.isGlass, tint: OWGlass.tint(in: appearance), hasWindowShadow: true,
            isLight: OWGlass.isLight(OWGlass.page(in: appearance)), drawing: drawing), margin: margin)
    }

    @MainActor
    private static func picture(of staged: TranscriptionOverlay.Staged) -> Data? {
        guard let drawing = SnapshotDrawing.bitmap(of: staged.content) else { return nil }
        let appearance = staged.content.effectiveAppearance
        return ScreenshotDrawing.picture(of: .init(
            size: staged.size, cornerRadius: OverlayMetrics.faceRadius,
            isGlass: true, tint: staged.fill, hasWindowShadow: false,
            isLight: OWGlass.isLight(OWGlass.page(in: appearance)), drawing: drawing), margin: margin)
    }
}
