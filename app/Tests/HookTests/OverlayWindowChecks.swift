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
