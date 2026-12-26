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
/// 3. **Only to its target, or nowhere** (Hakan's rule, 8 Dec 2026). A refusal ends
///    `insertText`, and `postKey` is the only place that posts a key event, each one only
///    while the target is in front.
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
        ("publishTarget(targetPID)", "if delivery.writesVoiceTurn {"),
        ("voiceTurns.record(", "if delivery.writesVoiceTurn {"),
        ("doInsertText(", "if delivery.typesText {"),
        ("postKey(0x24", "if delivery.pressesEnter {"),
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
    // Another program (hcGUI) sees the note and asks GET /v1/state where that dictation went. Stored after
    // the note, or in a later step, the answer would name the app of the dictation before it.
    if let target = insert.range(of: "publishTarget(targetPID)"), let note = insert.range(of: "voiceTurns.record("),
       target.lowerBound > note.lowerBound {
        failures.append("insertText() must publish the target before it writes the note (voiceTurns.record)")
    }
    let publish = functionBody(named: "publishTarget", in: code) ?? ""
    if swiftFiles(in: sources).reduce(0, { $0 + $1.code.components(separatedBy: "newestTarget.withLock { $0 =").count - 1 }) != 1
        || !publish.contains("newestTarget.withLock { $0 = target }")
        || !publish.contains("pid == 0 ? NSWorkspace.shared.frontmostApplication : NSRunningApplication(processIdentifier: pid)")
        || publish.range(of: #"\basync|\bTask\b"#, options: .regularExpression) != nil {
        failures.append("Only publishTarget() may store the newest target, at once: the app of that pid, or the one in front when none was captured (0)")
    }
    if insert.components(separatedBy: "autoSubmitFlag").count - 1 > 1 {
        failures.append("insertText() must read Auto-Submit once, for DictationDelivery.plan, not decide the Enter a second way")
    }

    // MARK: 3. Only to its target, or nowhere

    // The decisions are `DeliveryRoute` (Kit, tested there); here: that the app obeys them.
    let route = "switch DeliveryRoute.decide("
    let routeAt = insert.range(of: route)?.lowerBound
    if routeAt == nil || caseEndsInReturn(".refuse(let refusal)", in: insert) != true {
        failures.append("insertText() must take its target from `\(route)…)`, whose `.refuse` arm ends in `return`: a refused dictation is typed nowhere")
    }
    for call in ["voiceTurns.record(", "doInsertText(", ".activate()", "postKey("] {
        if let routeAt, let at = insert.range(of: call)?.lowerBound, at < routeAt {
            failures.append("insertText(): \(call) must come after DeliveryRoute.decide")
        }
    }
    if !insert.contains("let text = TypedText.clean(text)") {
        failures.append("insertText() must take the control characters out of the text (TypedText.clean)")
    }

    let post = ".post(tap:"
    let guardLine = "guard keysReach(pid) else { return .notInFront }"
    if let body = functionBody(named: "postKey", in: code) {
        if !body.trimmingCharacters(in: .whitespacesAndNewlines).hasPrefix(guardLine) {
            failures.append("postKey() must begin with `\(guardLine)`: a key event goes to whatever app is in front")
        }
        let all = swiftFiles(in: sources).reduce(0) { $0 + $1.code.components(separatedBy: post).count - 1 }
        if all != body.components(separatedBy: post).count - 1 {
            failures.append("app/Sources must post key events (\(post)) only in DictationManager.postKey(), which checks the app in front first")
        }
    } else {
        failures.append("DictationManager.swift: func postKey() not found")
    }
    if functionBody(named: "keysReach", in: code)?.contains("DeliveryRoute.keysReach(pid, front:") != true {
        failures.append("DictationManager.keysReach() must ask DeliveryRoute.keysReach")
    }
    if let typing = functionBody(named: "typeViaUnicodeEvents", in: code) {
        if !typing.contains("TypedText.chunks(text)") {
            failures.append("typeViaUnicodeEvents() must type TypedText.chunks(text): whole characters only")
        }
        for arm in [".notInFront", ".failed"] {
            guard let start = typing.range(of: "case \(arm):") else {
                failures.append("typeViaUnicodeEvents() has no `case \(arm):`")
                continue
            }
            let rest = typing[start.upperBound...]
            let body = rest[..<(rest.range(of: #"case \.|\n *\}"#, options: .regularExpression)?.lowerBound ?? rest.endIndex)]
            if body.contains("typeChunk(") || body.contains(".typed") {
                failures.append("typeViaUnicodeEvents() must stop on `\(arm)`, never type on")
            }
        }
    } else {
        failures.append("DictationManager.swift: func typeViaUnicodeEvents() not found")
    }
    return failures
}

/// The Swift files under `folder`, comments stripped.
func swiftFiles(in folder: URL) -> [(name: String, code: String)] {
    var found: [(name: String, code: String)] = []
    let files = FileManager.default.enumerator(at: folder, includingPropertiesForKeys: nil)
    while let url = files?.nextObject() as? URL {
        guard url.pathExtension == "swift", let source = try? String(contentsOf: url, encoding: .utf8) else { continue }
        found.append((url.lastPathComponent, swiftCodeOnly(source)))
    }
    return found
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
