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
///    while the target is in front, and only with the Accessibility permission: without it
///    macOS drops the event in silence, and the text would count as typed.
/// 4. **What `GET /v1/state` says of it:** the target, then the note, then the dictation, in one
///    step, and what became of the text before Enter (`newestDictationFailures`).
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
    failures += newestDictationFailures(insert: insert, code: code, sources: sources)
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
        let trusted = "guard AXIsProcessTrusted() else { return .failed }"
        if body.components(separatedBy: "\n").map({ $0.trimmingCharacters(in: .whitespaces) }).filter({ !$0.isEmpty }).prefix(2)
            != [guardLine, trusted] {
            failures.append("postKey() must go on with `\(trusted)`: without the permission macOS drops the event in silence, and the text would count as typed")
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

/// `dictation` in `GET /v1/state`: its note first, then the entry, in one step; what became of the text
/// as soon as that is known; and read by the server in the order in which a dictation can't look dropped.
private func newestDictationFailures(insert: String, code: String, sources: URL) -> [String] {
    var failures: [String] = []
    func matches(_ pattern: String, in text: String) -> Bool { text.range(of: pattern, options: .regularExpression) != nil }
    func count(_ text: String, in code: String) -> Int { code.components(separatedBy: text).count - 1 }

    let publish = functionBody(named: "publishDictation", in: code) ?? ""
    if swiftFiles(in: sources).reduce(0, { $0 + count("newestDictation.withLock { $0 =", in: $1.code) }) != 1
        || !publish.contains("newestDictation.withLock { $0 = dictation }")
        || matches(#"\basync|\bTask\b"#, in: publish) {
        failures.append("Only publishDictation() may store the newest dictation, at once")
    }
    // Right after the note, in the same step: a reader that sees a new `at` finds the note, and `enter` is
    // this text's own. Not written: nil, or the target just stored would be taken for the dictation before it.
    let noted = #"voiceTurns\.record\(text, now: writtenAt\)\s+"#
        + #"noted = StateReport\.Dictation\(writtenAt: writtenAt, enter: delivery\.pressesEnter\)\s+Self\.publishDictation\(noted\)"#
    if !matches(noted, in: insert) {
        failures.append("insertText() must publish the dictation right after its note is written, with that note's time and `delivery.pressesEnter`")
    }
    if !matches(#"\} catch \{\s*Self\.publishDictation\(nil\)"#, in: insert) {
        failures.append("insertText() must publish no dictation (nil) when its note could not be written")
    }
    // Before Enter, and only for a text with a note: a bare trigger word leaves the dictation before it alone.
    if !matches(#"wrappedCompletion: \(Bool\) -> Void = \{ \[[^\]]*\] delivered in\s*if var noted \{\s*"#
                + #"noted\.typed = delivered\s+Self\.publishDictation\(noted\)\s*\}"#, in: insert) {
        failures.append("insertText()'s wrappedCompletion must begin by publishing what became of the text (typed = delivered), if a note was written")
    }
    if count("publishDictation(", in: insert) != 3 || count("publishDictation(", in: code) != 4 {
        failures.append("publishDictation() must be called three times, all in insertText(): the note is written, it could not be, and the text is in or not")
    }
    // `typed` false says that the note is gone.
    let typing = functionBody(named: "doInsertText", in: code) ?? ""
    if let remove = typing.range(of: "voiceTurns.remove(text)"), let ends = typing.range(of: "completion(false)") {
        if remove.lowerBound > ends.lowerBound { failures.append("doInsertText() must remove the note before it says that the text is not in") }
    } else {
        failures.append("doInsertText() must remove the note of a text that is not in, or not all of it, and say completion(false)")
    }
    // `typed` true, and with it Enter, only where the whole text was handed over: written into the app, or
    // typed to its last piece. A text that was stopped or failed says so, then goes on to the note's end.
    let whole = #"if pid != 0 && insertViaAccessibility\(text, pid: pid\) \{[^{}]*\bcompletion\(true\)\s+return\s*\}"#
    let arms = #"switch result \{\s*case \.typed:\s+completion\(true\)\s+return\s+"#
        + #"case \.stopped\(let keys\):\s+self\.refuse\([^\n]*\)\s+"#
        + #"case \.failed:\s+self\.refuse\(AXIsProcessTrusted\(\) \? \.typingFailed : \.typingNotAllowed\)\s*\}\s*"#
        + #"Self\.voiceTurns\.remove\(text\)\s+self\.refreshSpeakArmed\(\)\s+completion\(false\)\s*\}"#
    if !matches(whole, in: typing) || !matches(arms, in: typing)
        || count("completion(true)", in: typing) != 2 || count("completion(false)", in: typing) != 1 || count("completion(", in: typing) != 3 {
        failures.append("doInsertText() may say completion(true) twice only, after insertViaAccessibility and in `case .typed:`; the arms .stopped and .failed "
            + "tell the user why and nothing more, then the note is removed and completion(false) is said, once: else half a text counts as typed, or the dictation never ends")
    }

    // `recording` first: read last, a short dictation could end in between and look dropped. `target` last:
    // it is stored before the dictation, so a new `at` never comes with an old target.
    let server = (try? String(contentsOf: sources.appendingPathComponent("OpenWhisperer/TTSHTTPServer.swift"), encoding: .utf8)) ?? ""
    let state = functionBody(named: "state", in: swiftCodeOnly(server)) ?? ""
    let reads = ["DictationManager.isDictating", "DictationManager.lastDictation", "DictationManager.lastTarget"]
    let places = reads.compactMap { state.range(of: $0)?.lowerBound }
    if places.count != 3 || places != places.sorted() || reads.contains(where: { count($0, in: state) != 1 }) {
        failures.append("TTSHTTPServer.state() must read recording, then dictation, then target, each once")
    }
    // Asked once a second for hours: it waits for neither the main thread nor the player.
    if matches(#"DispatchQueue\.main|MainActor|\bawait\b|\.sync\b"#, in: state) {
        failures.append("TTSHTTPServer.state() must only read: never the main thread, never the player")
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
