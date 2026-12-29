import Foundation

/// The overlay's window, which only its source can show (the app target is not unit-testable here).
///
/// - **It can always be moved.** Through 2.1 AppKit moved it by its background and the resize grip
///   switched that off while the pointer was over it; when the pointer left the overlay through the
///   grip, nothing switched it back on. Since 2.2.0 the overlay moves itself from the panel's own
///   mouse events, and nothing in the app may hand the job back to the window background.
/// - **It never takes the keyboard.** A click on it (to copy, to move it) must not make Open
///   Whisperer the active app: the next keys would go nowhere.
/// - **Dictated text is shown in full.** Through 2.1 a row was one line, cut with "…".
/// - **Only a drag of an edge gives the overlay another size.** The line that says who speaks makes it
///   higher for as long as it shows, in LED Bars on top of the height the user gave the bars: stored as a
///   size, each name would leave the bars one line higher. AppKit reports the overlay's own animated
///   change of height as a live resize too, with the same start and end as a drag.
/// - **It goes back when the name goes,** whatever happens in between: another style, another face, a drag,
///   out of sight and back. So every style is fitted, never only Wave.
/// - **It hears from its window that the Mac went from light to dark or back.** Its content does not hear
///   it: in the system's glass that has the look it was given last (`OWGlass.repaint`). Asked there, the
///   overlay would keep the old look for good, tint, plates and text.
/// - **The spectrum gate follows what is on screen,** not what is switched on: with "Show only
///   while active" the overlay is on and out of sight at rest.
func overlayWindowFailures() -> [String] {
    var failures: [String] = []
    let sources = Hook.repoRoot.appendingPathComponent("app/Sources/OpenWhisperer")
    let files = (FileManager.default.enumerator(at: sources, includingPropertiesForKeys: nil)?.allObjects ?? [])
        .compactMap { $0 as? URL }.filter { $0.pathExtension == "swift" }
    guard !files.isEmpty else { return ["no Swift sources found in \(sources.path)"] }
    func count(_ pattern: String, in text: String) -> Int {
        guard let regex = try? NSRegularExpression(pattern: pattern, options: [.dotMatchesLineSeparators]) else { return 0 }
        return regex.numberOfMatches(in: text, range: NSRange(text.startIndex..., in: text))
    }

    var overlay = ""
    for file in files {
        guard let text = try? String(contentsOf: file, encoding: .utf8) else {
            failures.append("\(file.lastPathComponent) could not be read")
            continue
        }
        let code = swiftCodeOnly(text)
        if file.lastPathComponent == "TranscriptionOverlay.swift" { overlay = code }
        if count(#"isMovableByWindowBackground\s*=\s*true"#, in: code) > 0 {
            failures.append("\(file.lastPathComponent) lets AppKit move a window by its background — the overlay moves itself (TranscriptionOverlay.leftMouse); a view that switched the background move off once left the overlay stuck in place")
        }
        if count(#"SpectrumGate\.update\(\s*visible:\s*isVisible\b"#, in: code) > 0 {
            failures.append("\(file.lastPathComponent) opens the spectrum gate for an overlay that is switched on — it must follow isOnScreen")
        }
    }
    guard !overlay.isEmpty else { return failures + ["TranscriptionOverlay.swift not found in \(sources.path)"] }

    let needed: [(String, String)] = [
        (#"class OverlayPanel:\s*NSPanel\b"#, "the overlay must be an NSPanel"),
        (#"override var canBecomeKey:\s*Bool\s*\{\s*false\s*\}"#, "the overlay's panel must never become key"),
        (#"\.nonactivatingPanel\b"#, "the overlay's panel must be non-activating"),
        (#"hidesOnDeactivate\s*=\s*false"#, "the overlay must stay when the app is not active (a panel hides by default)"),
        (#"isMovableByWindowBackground\s*=\s*false"#, "the overlay must not be moved by AppKit's window background"),
        (#"override func sendEvent\("#, "the overlay's panel must pass its mouse events to the mover"),
        (#"SpectrumGate\.update\(\s*visible:\s*isOnScreen\b"#, "the spectrum gate must follow isOnScreen"),
    ]
    for (pattern, message) in needed where count(pattern, in: overlay) == 0 {
        failures.append("TranscriptionOverlay.swift: \(message)")
    }

    // The mover: a press starts it, a drag moves the window, and the grip keeps its own drag.
    let mover = functionBody(named: "leftMouse", in: overlay) ?? ""
    for needle in [".leftMouseDown", ".leftMouseDragged", ".leftMouseUp", "setFrameOrigin", "isOverGrip", "isGripDragging"]
    where !mover.contains(needle) {
        failures.append("TranscriptionOverlay.leftMouse must handle \(needle)")
    }

    // What a drag gives, and nothing else, is the overlay's size.
    let rules: [(String, String, String)] = [
        ("applyHeight", #"guard let w = window, resizedFrom == nil else \{ return \}\s+let height = analyzerStyle == \.wave \? contentHeight\(in: w\) : CGFloat\(givenSize\.height\) \+ measuredName\n"#,
         "must fit every style, but for the time of a drag: Wave to its content, the others to the height the user gave them and the line that says who speaks"),
        ("windowWillStartLiveResize", #"^\{?\s*guard let w = notification\.object as\? NSWindow, w === window, heightInFlight == nil else \{ return \}\s+resizedFrom = w\.frame\.height\s*\}?\s*$"#,
         "must take only a drag for one: the overlay's own animation, on its way to heightInFlight, starts a live resize too"),
        ("windowWillResize", #"if resizedFrom == nil, heightInFlight == nil, sender === window, sender\.inLiveResize \{\s+resizedFrom = sender\.frame\.height\s+\}"#,
         "must note a drag whose start AppKit did not report: the press came while the overlay's own height was moving"),
        ("windowDidEndLiveResize", #"w === window, let from = resizedFrom else \{ return \}\s+let dragged = analyzerStyle == \.wave \? 0 : w\.frame\.height - from\s+givenSize = givenSize\.dragged\(toWidth: Double\(w\.frame\.width\), heightBy: Double\(dragged\)\)\s+resizedFrom = nil\s+Self\.store\(givenSize\)"#,
         "must store the size after a drag alone, and of its height only the distance dragged: the window may be higher by the line that says who speaks"),
        ("storePosition", #"let rest = analyzerStyle == \.wave \? OverlayMetrics\.rowHeight : CGFloat\(givenSize\.height\)\n"#,
         "must store the place of the resting overlay, without the line that says who speaks"),
        ("analyzerLayout", #"\.frame\(height: overlay\.barsHeight\.map \{ max\(\$0 - edge \* 2, 0\) \}\)"#,
         "must keep the bars at the height the user gave them while the window goes to another one"),
        ("leftMouse", #"case \.leftMouseDown:[^}]*if heightInFlight != nil \{ applyHeight\(animated: false\) \}"#,
         "must end a change of height that is under way at the press: the drag that may follow is counted from there"),
    ]
    for (name, pattern, message) in rules where count(pattern, in: functionBody(named: name, in: overlay) ?? "") != 1 {
        failures.append("TranscriptionOverlay.\(name) \(message)")
    }
    for (pattern, times, message) in [
        (#"\bSelf\.store\((?!lines:)"#, 1, "the overlay's size is stored in one place, after a drag"),
        (#"to: Paths\.overlaySize\b"#, 1, "the overlay's size is written by store() alone"),
        (#"\bgivenSize = "#, 3, "givenSize is set when the window is made and after a drag, and nowhere else"),
        (#"\bresizedFrom = (?!nil)"#, 2, "only the start of a drag may set resizedFrom"),
        (#"\.inLiveResize\b"#, 1, "inLiveResize is true during the overlay's own animation too: ask resizedFrom whether the user drags"),
        (#"analyzerStyle == \.wave[^\n?]*\{[^\n}]*applyHeight\("#, 0, "every style is fitted, never only Wave: a name in LED Bars makes the window higher too"),
    ] where count(pattern, in: overlay) != times {
        failures.append("TranscriptionOverlay.swift: \(message) (\(count(pattern, in: overlay)) found, \(times) expected)")
    }
    let fits: [(String, String)] = ["buildWindow", "rebuildWindow", "setOnScreen", "windowDidEndLiveResize", "screensChanged"]
        .map { ($0, functionBody(named: $0, in: overlay) ?? "") }
        + [("analyzerStyle's didSet", block(after: "var analyzerStyle: OverlayStyle", in: overlay) ?? "")]
    for (place, code) in fits where !code.contains("applyHeight(animated: false)") {
        failures.append("TranscriptionOverlay: \(place) must fit the window, or it stays one line too high or too low when a name came or went meanwhile")
    }

    // The window is asked for its look, for as long as there is one, and never the content.
    let build = functionBody(named: "buildWindow", in: overlay) ?? ""
    let watch = #"self\.window = w\s+lookWatch = w\.observe\(\\\.effectiveAppearance\) \{ \[weak self\] _, _ in self\?\.repaintFace\(\) \}\n"#
    if count(watch, in: build) != 1 || !(functionBody(named: "letGo", in: overlay) ?? "").contains("lookWatch = nil") {
        failures.append("TranscriptionOverlay.buildWindow must watch the new window's effectiveAppearance and repaint the face (lookWatch), until letGo: the content in the glass does not hear that the Mac changed")
    }
    if overlay.contains("viewDidChangeEffectiveAppearance") {
        failures.append("TranscriptionOverlay.swift: a view must not be what tells the overlay of another look (viewDidChangeEffectiveAppearance): in the glass it is not told. The window is watched (lookWatch)")
    }
    if count(#"\blookWatch = "#, in: overlay) != 2 || !build.contains("makeFace(holding: hostingView, in: w.effectiveAppearance)") {
        failures.append("TranscriptionOverlay: the face is made in its window's look, and the watch begins in buildWindow and ends in letGo, nowhere else")
    }
    let face = functionBody(named: "repaintFace", in: overlay) ?? ""
    for line in ["guard let window else { return }\n        let appearance = window.effectiveAppearance\n", "if drawnFace == .glass, let glass = glassView ?? effectView { OWGlass.repaint(glass, in: appearance) }"] where !face.contains(line) {
        failures.append("TranscriptionOverlay.repaintFace must hold \"\(line.trimmingCharacters(in: .newlines))\": the glass and what stands in it take the window's look")
    }

    // A dictation's row wraps: no line limit, and it takes the height its text needs.
    guard let start = overlay.range(of: "struct OverlayLineRow"),
          let end = overlay.range(of: "struct WaveformBar", range: start.upperBound..<overlay.endIndex) else {
        return failures + ["TranscriptionOverlay.swift: OverlayLineRow not found before WaveformBar"]
    }
    let row = String(overlay[start.lowerBound..<end.lowerBound])
    if row.contains("lineLimit(") || row.contains("truncationMode(") {
        failures.append("OverlayLineRow must show a dictation in full: no lineLimit, no truncation")
    }
    if !row.contains("fixedSize(horizontal: false, vertical: true)") {
        failures.append("OverlayLineRow's text must take the height it needs (fixedSize vertical)")
    }
    return failures
}
