import Foundation

/// How `DictationManager` hands a transcription to the target app (2.1.1). The app target is
/// not unit-testable here (no XCTest, AppKit), so the source itself is checked, comments
/// stripped.
///
/// 1. **AX messaging timeout, on the app element only.** Every AX call in
///    `insertViaAccessibility` runs on the main thread; a hung app held it ~6 s (the system
///    default) on the first read. The timeout bounds that read. It must never be set on the
///    focused element, or globally: a write that times out but lands later counts as failed,
///    and the CGEvent fallback types the sentence a second time (#49).
/// 2. **An empty text is not typed and writes no `voice_turn`** (a bare "send" with
///    Auto-Submit). `insertText` follows `DictationDelivery.plan` (Kit, tested there): the
///    voice_turn write sits behind `writesVoiceTurn`, the one `doInsertText(` behind
///    `typesText`, and the Enter behind `pressesEnter`.
func dictationInsertFailures() -> [String] {
    var failures: [String] = []
    let sources = Hook.repoRoot.appendingPathComponent("app/Sources")
    let path = sources.appendingPathComponent("OpenWhisperer/DictationManager.swift")
    guard let text = try? String(contentsOf: path, encoding: .utf8) else {
        return ["DictationManager.swift could not be read at \(path.path)"]
    }
    let code = swiftCodeOnly(text)

    // MARK: 1. AX timeout

    let timeoutCall = "AXUIElementSetMessagingTimeout("
    var timeoutCalls: [String] = []
    let files = FileManager.default.enumerator(at: sources, includingPropertiesForKeys: nil)
    while let url = files?.nextObject() as? URL {
        guard url.pathExtension == "swift", let source = try? String(contentsOf: url, encoding: .utf8) else { continue }
        for line in swiftCodeOnly(source).components(separatedBy: "\n") where line.contains(timeoutCall) {
            timeoutCalls.append(line.trimmingCharacters(in: .whitespaces))
        }
    }
    if timeoutCalls.count != 1 || !timeoutCalls[0].hasPrefix(timeoutCall + "appElement,") {
        failures.append("app/Sources must call \(timeoutCall) exactly once, on appElement (never the focused element, never system-wide: #49) — found: \(timeoutCalls)")
    }
    if let body = functionBody(named: "insertViaAccessibility", in: code) {
        if let set = body.range(of: timeoutCall + "appElement"),
           let read = body.range(of: "kAXFocusedUIElementAttribute") {
            if set.lowerBound > read.lowerBound {
                failures.append("insertViaAccessibility() must set the timeout on appElement before reading kAXFocusedUIElementAttribute")
            }
        } else {
            failures.append("insertViaAccessibility() must set \(timeoutCall)appElement, …) and read kAXFocusedUIElementAttribute")
        }
    } else {
        failures.append("DictationManager.swift: func insertViaAccessibility() not found")
    }
    let constant = #"focusedElementReadTimeout:\s*Float\s*=\s*([0-9.]+)"#
    if let match = code.range(of: constant, options: .regularExpression),
       let value = Float(code[match].split(separator: "=").last!.trimmingCharacters(in: .whitespaces)) {
        if !(value >= 1 && value <= 3) {
            failures.append("focusedElementReadTimeout is \(value) s: keep it between 1 and 3 s (the default it replaces is ~6 s)")
        }
    } else {
        failures.append("DictationManager.swift: focusedElementReadTimeout: Float = <seconds> not found")
    }

    // MARK: 2. Empty text after a stripped trigger word

    guard let insert = functionBody(named: "insertText", in: code) else {
        return failures + ["DictationManager.swift: func insertText() not found"]
    }
    if !insert.contains("DictationDelivery.plan(") {
        failures.append("insertText() must decide with DictationDelivery.plan(text:submit:)")
    }
    let gates: [(call: String, gate: String)] = [
        ("Paths.voiceTurn", "if delivery.writesVoiceTurn {"),
        ("doInsertText(", "if delivery.typesText {"),
        ("virtualKey: 0x24, keyDown: true", "if delivery.pressesEnter {"),
    ]
    for (call, gate) in gates {
        let count = insert.components(separatedBy: call).count - 1
        guard count == 1, let callRange = insert.range(of: call) else {
            failures.append("insertText() must hold \(call) exactly once, found \(count)")
            continue
        }
        // The call must sit inside its gate's block (brace-matched, closures included).
        if !enclosingIfs(insert[..<callRange.lowerBound]).contains(gate) {
            failures.append("insertText(): \(call) must sit inside `\(gate)` (DictationDelivery: an empty text is not typed and writes no voice_turn, a bare trigger word only presses Enter)")
        }
    }
    if insert.components(separatedBy: "autoSubmitFlag").count - 1 > 1 {
        failures.append("insertText() must read Auto-Submit once, for DictationDelivery.plan, not decide the Enter a second way")
    }
    return failures
}

/// The `if …{` openers still open at the end of `code` (brace-matched), innermost last,
/// each trimmed to `if … {`.
private func enclosingIfs(_ code: Substring) -> [String] {
    var stack: [String] = []
    var line = ""
    for ch in code {
        switch ch {
        case "{":
            stack.append(line.trimmingCharacters(in: .whitespaces) + " {")
            line = ""
        case "}":
            if !stack.isEmpty { stack.removeLast() }
            line = ""
        case "\n":
            line = ""
        default:
            line.append(ch)
        }
    }
    return stack.filter { $0.hasPrefix("if ") }
}
