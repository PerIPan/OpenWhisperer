import Foundation

/// Things in the app target that only its source can show (it is not unit-testable here).
///
/// - Every window takes the theme: a fixed light theme on a Mac in Dark Mode otherwise draws the
///   system's white text on white cards, as first-run setup did through 2.1.1.
/// - Every titled window has the backdrop, and only `ThemeManager` makes one see-through, only
///   while the backdrop draws glass in it: `windowGlassFailures`.
/// - What stands in the system's glass has the look of its window, given in one place: `glassLookFailures`.
/// - The logo is drawn by `OWAppLogo`, which cuts off the white corners of the icon file.
/// - The trigger key is stored in one place, which also puts it in force. Through 2.1.1 two pickers
///   stored it and neither did, so the new key worked only after a restart.
/// - The menubar holds "Recent Dictations", which the messages for a dictation that was not typed name.
func appWindowFailures() -> [String] {
    var failures: [String] = []
    let sources = Hook.repoRoot.appendingPathComponent("app/Sources/OpenWhisperer")
    guard let names = FileManager.default.enumerator(atPath: sources.path)?.allObjects as? [String] else {
        return ["app/Sources/OpenWhisperer could not be listed at \(sources.path)"]
    }
    var windows = 0
    var code: [String: String] = [:]
    for name in names where name.hasSuffix(".swift") {
        guard let text = try? String(contentsOf: sources.appendingPathComponent(name), encoding: .utf8) else {
            failures.append("\(name) could not be read")
            continue
        }
        code[name] = swiftCodeOnly(text)
    }
    func count(_ pattern: String, in text: String) -> Int {
        guard let regex = try? NSRegularExpression(pattern: pattern) else { return 0 }
        return regex.numberOfMatches(in: text, range: NSRange(text.startIndex..., in: text))
    }

    for (name, text) in code {
        let made = count(#"\b(NSWindow|NSPanel|OverlayPanel)\("#, in: text)
        windows += made
        if made > count(#"\bThemeManager\.style\("#, in: text) {
            failures.append("\(name) makes a window without ThemeManager.style(_:) — its labels can be invisible in Dark Mode")
        }
        // SnapshotHome sets the icon, for the pictures.
        if name != "SnapshotHome.swift",
           count(#"\bapplicationIconImage\b"#, in: text) > count(#"\bOWAppLogo\("#, in: text) {
            failures.append("\(name) draws the app's icon without OWAppLogo — it is a white square there")
        }
        if name != "TriggerKey.swift", text.contains("Paths.pttHotkey") {
            failures.append("\(name) uses Paths.pttHotkey — only TriggerKey may, so that a chosen key works at once")
        }
    }
    if windows == 0 { failures.append("no window found in app/Sources/OpenWhisperer — the window check reads nothing") }
    failures += windowGlassFailures(in: code, count: count)
    failures += glassLookFailures(in: code, count: count)

    if code["SettingsControls.swift"]?.contains(".clipShape(RoundedRectangle(cornerRadius: side * 0.2237, style: .continuous))") != true {
        failures.append("OWAppLogo must cut the icon to the shape macOS gives it: the file has white corners")
    }

    let trigger = code["TriggerKey.swift"] ?? ""
    let choose = functionBody(named: "choose", in: trigger) ?? ""
    if !choose.contains("Paths.pttHotkey") || !choose.contains("apply(") {
        failures.append("TriggerKey.choose must both store the key and apply it")
    }
    if !(functionBody(named: "apply", in: trigger) ?? "").contains("manager.pttKey = key") {
        failures.append("TriggerKey.apply must set the hotkey manager's key")
    }
    if code["OpenWhispererApp.swift"]?.contains(#"Menu("Recent Dictations")"#) != true {
        failures.append("the menubar menu must hold \"Recent Dictations\": messages for a dictation that was not typed send the user there")
    }
    return failures
}

/// Glass behind the app's windows, tried on 31 Jul 2026, showed the raw desktop in the titlebar and
/// left windows without an edge and without a place to drag them by. Each of these keeps one way
/// back to that shut. `code` is the app target, file by file, without its comments.
private func windowGlassFailures(in code: [String: String], count: (String, String) -> Int) -> [String] {
    var failures: [String] = []
    for (name, text) in code {
        if count(#"\b(NSWindow|NSPanel)\s*\("#, text) > count(#"\.owWindowBackdrop\(\)"#, text) {
            failures.append("\(name) makes a titled window without .owWindowBackdrop() on its root view — it has no ground of its own")
        }
        // Windows the count above would not see.
        if count(#"class\s+\w+\s*:\s*(NSWindow|NSPanel)\b"#, text) > count(#"class\s+OverlayPanel\s*:"#, text) {
            failures.append("\(name) has a window class of its own — the window checks know NSWindow, NSPanel and OverlayPanel only")
        }
        if count(#"\b(Window|WindowGroup)\s*[({]"#, text) > 0 {
            failures.append("\(name) has a SwiftUI window scene — ThemeManager.style and the backdrop do not reach it")
        }
        if name != "ThemeManager.swift" {
            for word in ["titlebarAppearsTransparent", "titlebarSeparatorStyle", "fullSizeContentView"] where text.contains(word) {
                failures.append("\(name) sets \(word) — only ThemeManager may, together with the backdrop")
            }
            // The overlay has no titlebar and draws its own face.
            if name != "TranscriptionOverlay.swift",
               count(#"\.isOpaque\s*="#, text) + count(#"\.backgroundColor\s*=\s*(NSColor)?\.clear"#, text) > 0 {
                failures.append("\(name) makes a window see-through — only ThemeManager may, and only with a backdrop that draws glass")
            }
        }
        if name != "OWGlass.swift",
           count(#"\b(NSGlassEffectView|NSVisualEffectView)\s*\(|\.glassEffect\(|GlassEffectContainer|\.(ultraThin|thin|regular|thick|ultraThick)Material\b"#, text) > 0 {
            failures.append("\(name) makes glass or a blur of its own — OWGlass makes it, for the overlay and the windows alike")
        }
        // The backdrop's ink colour reaches a link too: "Check now" was plain text in every theme.
        if count(#"\.buttonStyle\(\.link\)"#, text) > count(#"\.foregroundColor\(OWColor\.link\)"#, text) {
            failures.append("\(name) has a link without .foregroundColor(OWColor.link) — it looks like plain text")
        }
        // The owner, 30 Dec 2026: "change the existing 'Agents' symbol to a >|, but in the same style as now".
        if text.contains("wand.and.stars") {
            failures.append("\(name) draws wand.and.stars: the symbol of the agents is chevron.right.to.line")
        }
        if count(#"\bNSAlert\s*\("#, text) > count(#"\bThemeManager\.styleAlert\("#, text) {
            failures.append("\(name) shows an alert without ThemeManager.styleAlert(_:) — it opens white over a dark theme")
        }
    }

    for name in ["Settings/SettingsTab.swift", "Settings/AgentsTab.swift"]
    where count(#""chevron\.right\.to\.line""#, code[name] ?? "") != 1 {
        failures.append("\(name) must draw the symbol of the agents, chevron.right.to.line, once: the tab and its first header show the same")
    }

    // With Reduce Transparency a glass theme's windows are solid, and its details stay its own:
    // through the first cut of 2.2.1 "Check now" turned the system's blue there.
    let tokens = code["Theme.swift"] ?? ""
    for detail in ["link", "track", "listBorder", "listArrows"]
    where count(#"static var \#(detail): Color \{ ThemeManager\.isGlassTheme \? "#, tokens) != 1 {
        failures.append("OWColor.\(detail) must follow the theme (ThemeManager.isGlassTheme), not whether a window is see-through")
    }

    let manager = code["ThemeManager.swift"] ?? ""
    // Why a glass theme's windows are filled is said under its summary, and comes and goes with the
    // switch in macOS: the value is part of the observed look, not asked of the system by the view.
    let general = (code["Settings/GeneralTab.swift"] ?? "").components(separatedBy: .whitespacesAndNewlines).joined()
    if !general.contains("themeLine(themeManager.theme.summary)ifletnote=themeManager.theme.filledNote(reduceTransparency:ThemeManager.reducesTransparency){themeLine(note)}") {
        failures.append("GeneralTab must draw OWTheme.filledNote under the theme's summary, from ThemeManager.reducesTransparency")
    }
    if !manager.contains("static var reducesTransparency: Bool { shared.look.reducesTransparency }") {
        failures.append("ThemeManager.reducesTransparency must be read from the observed look: else the note does not change while the window is open")
    }
    // What the look answers: the theme for "a glass theme", macOS for "Reduce Transparency". With
    // the first asked of the surfaces, links turn blue in a filled glass theme; with the second a
    // constant, the note never shows. And the look is observed, and made again when macOS changes.
    for line in [
        "static var isGlassTheme: Bool { shared.look.isGlassTheme }",
        "let reduces = options.accessibilityDisplayShouldReduceTransparency",
        "structure: theme.structure,\n            isGlassTheme: theme.isGlass, reducesTransparency: reduces)",
        "registrar.access(self, keyPath: \\.look)",
        "forName: NSWorkspace.accessibilityDisplayOptionsDidChangeNotification, object: nil, queue: .main\n        ) { [weak self] _ in self?.apply() }",
    ] where !manager.contains(line) {
        failures.append("ThemeManager must hold \"\(line)\": the glass themes' details and the filled note go by it")
    }
    let style = functionBody(named: "style", in: manager) ?? ""
    if !style.contains("window.styleMask.contains(.titled)") || !style.contains("paintGround(of: window)") {
        failures.append("ThemeManager.style must paint the ground of every titled window")
    }
    let ground = functionBody(named: "paintGround", in: manager) ?? ""
    for line in ["let glass = backdrop != nil && surfaces.isGlass", "window.isOpaque = !glass",
                 "window.backgroundColor = glass ? groundClear :", "let drawsTitlebar = glass || drawsLines\n",
                 "window.titlebarAppearsTransparent = drawsTitlebar\n"]
    where !ground.contains(line) {
        failures.append("ThemeManager.paintGround must hold \"\(line)\": a window is see-through only while its backdrop draws glass, and its titlebar is the backdrop's there and in the themes of lines only")
    }
    if count(#"\.isOpaque\s*="#, manager) != 1 || count(#"\.titlebarAppearsTransparent\s*="#, manager) != 1 {
        failures.append("ThemeManager must decide in one place, paintGround, whether a window is see-through")
    }
    // A window is a whole number of points high, and centres content that is half a point less. With that
    // half point above it the content no longer touches the titlebar, and the backdrop ended there.
    if code["OWBackdrop.swift"]?.contains("WholePoints { content }") != true {
        failures.append("owWindowBackdrop must give a window's content whole points (WholePoints), or its titlebar can be left without a ground")
    }
    return failures
}

/// The system's glass gives its content a look of its own, light or dark, and may choose it by what is
/// behind the window. Auto Glass has a palette for each, so its plates would turn dark on a light tint,
/// under a window's title that stays black. What keeps that away: `OWGlass` alone gives a look to what
/// stands in the glass, the window's, in the call that sets the tint; and it is asked to again by one
/// that stands outside the glass and hears of every change, the backdrop here and the overlay's window
/// in `overlayWindowFailures`.
private func glassLookFailures(in code: [String: String], count: (String, String) -> Int) -> [String] {
    var failures: [String] = []
    let glass = code["OWGlass.swift"] ?? ""
    let repaint = functionBody(named: "repaint", in: glass) ?? ""
    for line in ["glass.tintColor = tint(in: appearance)\n", "glass.contentView?.appearance = appearance\n"] where !repaint.contains(line) {
        failures.append("OWGlass.repaint must hold \"\(line.dropLast())\": the tint and what stands in the glass are of one look, the window's")
    }
    for (pattern, what) in [(#"\.tintColor\s*=[^=]"#, "the glass's tint"), (#"\.appearance\s*=[^=]"#, "the look of what stands in the glass")]
    where count(pattern, glass) != 1 {
        failures.append("OWGlass must set \(what) in one place, repaint (\(count(pattern, glass)) found)")
    }
    let system = functionBody(named: "system", in: glass) ?? ""
    for line in ["holder.addSubview(content)\n", "glass.contentView = holder\n", "repaint(glass, in: appearance)\n"] where !system.contains(line) {
        failures.append("OWGlass.system must hold \"\(line.dropLast())\": a view of its own carries the look from the start, or the content keeps a stale one when it leaves the glass for a solid theme")
    }
    // The picture modes choose light or dark for a theme that follows the Mac, as the Mac does.
    let mayGiveALook = ["OWGlass.swift", "ThemeManager.swift", "OverlaySnapshotMode.swift", "WindowSnapshotMode.swift", "ScreenshotMode.swift"]
    for (name, text) in code where !mayGiveALook.contains(name) {
        if count(#"\.appearance\s*=[^=]|\.preferredColorScheme\(|\.colorScheme\(|\.environment\(\s*\\\.colorScheme\b"#, text) > 0 {
            failures.append("\(name) gives a view or a window a look of its own — ThemeManager gives it to the windows, OWGlass to what stands in the glass")
        }
    }
    // Without a condition: a repaint that is skipped once leaves the old look for good.
    if count(#"^\s*if #available\(macOS 26\.0, \*\), let glass = view as\? NSGlassEffectView \{\s+glass\.tintColor = [^\n]+\s+glass\.contentView\?\.appearance = appearance\s+\}"#, repaint) != 1 {
        failures.append("OWGlass.repaint must set the tint and the look first and without a condition")
    }
    for (name, text) in code where count(#"\bOWGlass\.system\("#, text) != (["OWBackdrop.swift", "TranscriptionOverlay.swift"].contains(name) ? 1 : 0) {
        failures.append("\(name) makes the system's glass — only the backdrop and the overlay may, which repaint it")
    }
    let backdrop = code["OWBackdrop.swift"] ?? ""
    let told = (functionBody(named: "viewDidChangeEffectiveAppearance", in: backdrop) ?? "").split(whereSeparator: \.isNewline)
        .map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
    if told != ["super.viewDidChangeEffectiveAppearance()", "repaintGlass()"]
        || functionBody(named: "repaintGlass", in: backdrop)?.contains("if let glass { OWGlass.repaint(glass, in: effectiveAppearance) }") != true {
        failures.append("OWBackdropView must repaint its glass when its own look changes: the fills in the glass do not hear of it")
    }
    return failures
}
