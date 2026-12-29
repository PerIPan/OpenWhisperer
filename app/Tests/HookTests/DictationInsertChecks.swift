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
///    `typesText`, and the Enter behind what `Plan.next` says.
/// 3. **Only to its target, or nowhere** (Hakan's rule, 8 Dec 2026). A refusal ends
///    `insertText`, and `postKey` is the only place that posts a key event, each one only
///    while the target is in front, and only with the Accessibility permission: `post` returns
///    nothing, so without it a text that went nowhere would count as typed. No event carries a
///    modifier the user holds.
///    When the typing goes on, where it stops, what the user is told and whether Enter follows is
///    decided in the Kit (`DeliveryRoute.type`, `.refusal(after:)`, `DictationDelivery.Plan.next`)
///    and tested there; here, that the app asks and hands the answers on as they are
///    (`handOverFailures`).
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
        ("postKey(0x24", "if next == .pressEnter {"),
    ]
    for (call, gate) in gates {
        let count = insert.components(separatedBy: call).count - 1
        guard count == 1, let callRange = insert.range(of: call) else {
            failures.append("insertText() must hold \(call) exactly once, found \(count)")
            continue
        }
        // The call must sit inside its gate's block (brace-matched, closures included).
        if !enclosingIfs(insert[..<callRange.lowerBound]).contains(gate) {
            failures.append("insertText(): \(call) must sit inside `\(gate)` (DictationDelivery: an empty text is not typed and writes no voice_turn, a bare trigger word only presses Enter, and Enter never follows half a text)")
        }
    }
    failures += handOverFailures(insert: insert, code: code)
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
    // Which app is in front decides when there is no target: never a window of our own.
    if !oneLine(insert).contains("DeliveryRoute.decide(focus: focus, captured: pid, front: NSWorkspace.shared.frontmostApplication?.processIdentifier, "
        + "own: ProcessInfo.processInfo.processIdentifier, isAlive: Self.isAlive, appName: Self.displayName)") {
        failures.append("insertText() must tell DeliveryRoute.decide the app in front now and the app itself: without a target the text goes to the one in front, and must not go into Open Whisperer's own window")
    }
    for call in ["publishTarget(", "voiceTurns.record(", "doInsertText(", ".activate()", "postKey("] {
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
        let trusted = "guard AXIsProcessTrusted() else { return .notAllowed }"
        if body.components(separatedBy: "\n").map({ $0.trimmingCharacters(in: .whitespaces) }).filter({ !$0.isEmpty }).prefix(2)
            != [guardLine, trusted] {
            failures.append("postKey() must go on with `\(trusted)`, before anything else: `post` returns nothing, so without the permission a text that went nowhere would count as typed")
        }
        // macOS gives a new key event the modifiers held at that moment: with Ctrl down for the next
        // sentence, every piece would arrive as Ctrl with a key, and Return as Ctrl with Return.
        for event in ["down", "up"] {
            guard let clear = body.range(of: "\(event).flags = []"), let posted = body.range(of: "\(event)" + post),
                  clear.lowerBound < posted.lowerBound, body.components(separatedBy: "\(event).flags").count == 2 else {
                failures.append("postKey() must clear the modifiers (`\(event).flags = []`) before it posts `\(event)`: a key the user holds must not turn typed text or Return into a shortcut")
                continue
            }
        }
        // The trigger key's monitor sees these events too. Unmarked, they count as the user's: with the key
        // held they cancelled the line "Not recording" and swallowed a tap of Press-to-Talk.
        for event in ["down", "up"] {
            guard let mark = body.range(of: "\(event).setIntegerValueField(.eventSourceUserData, value: HotkeyStateMachine.ownKeyMark)"),
                  let posted = body.range(of: "\(event)" + post), mark.lowerBound < posted.lowerBound else {
                failures.append("postKey() must mark `\(event)` with HotkeyStateMachine.ownKeyMark in .eventSourceUserData before it posts it")
                continue
            }
        }
        let all = swiftFiles(in: sources).reduce(0) { $0 + $1.code.components(separatedBy: post).count - 1 }
        if all != body.components(separatedBy: post).count - 1 {
            failures.append("app/Sources must post key events (\(post)) only in DictationManager.postKey(), which checks the app in front first")
        }
    } else {
        failures.append("DictationManager.swift: func postKey() not found")
    }
    let reach = "DeliveryRoute.keysReach(pid, front: NSWorkspace.shared.frontmostApplication?.processIdentifier, inUse: isInUse, isAlive: isAlive)"
    if oneLine(functionBody(named: "keysReach", in: code) ?? "") != reach
        || !code.contains("static var isInUse: Bool { RunLoop.main.currentMode == .eventTracking }") {
        failures.append("DictationManager.keysReach() must ask DeliveryRoute.keysReach, with the app in front now and whether the main run loop is in .eventTracking: "
            + "an open menu of Open Whisperer has the keys, and no Accessibility call may be made for each piece")
    }
    // Without a target (0) there is no app that could have quit: it waits for the menu too.
    if functionBody(named: "whenFrontmost", in: code)?.contains("if keysReach(pid) || triesLeft == 0 || (pid != 0 && !isAlive(pid)) { completion(); return }") != true {
        failures.append("whenFrontmost() must wait until keysReach(pid), for 1 s at most, and end sooner only for a target that has quit")
    }
    if !oneLine(insert).contains("DeliveryRoute.refusal(of: .enter(afterText: delivery.typesText), appName: targetName, targetAlive: Self.isAlive(targetPID), inUse: Self.isInUse)") {
        failures.append("insertText() must say why Return was not pressed as DeliveryRoute.refusal does, with inUse: the target may be in front, under a menu of Open Whisperer")
    }
    return failures
}

/// The app does with a text what the Kit decided, and hands every answer on as it is: each piece's to
/// `DeliveryRoute.type`, the typing's to the refusal, and "the whole text is in" to Enter. Compared with
/// line breaks and indentation evened out; a comment, or a log line before a `let` or in its `if`, is no
/// difference.
private func handOverFailures(insert: String, code: String) -> [String] {
    var failures: [String] = []
    let insert = oneLine(insert)
    let doInsert = oneLine(functionBody(named: "doInsertText", in: code) ?? "")
    let typing = oneLine(functionBody(named: "typeViaUnicodeEvents", in: code) ?? "")
    func count(_ text: String, in code: String) -> Int { code.components(separatedBy: text).count - 1 }
    func matches(_ pattern: String, in text: String) -> Bool { text.range(of: pattern, options: .regularExpression) != nil }
    let renamed = " If you only renamed or moved something, write the new code into this check."

    // The typing itself: one statement, so that no piece is skipped, no answer changed, and the end always told.
    let type = #"^DeliveryRoute\.type\(text, post: \{ Self\.postKey\(0, text: \$0, to: pid\) \}, "#
        + #"wait: \{ DispatchQueue\.main\.asyncAfter\(deadline: \.now\(\) \+ [0-9.]+, execute: \$0\) \}, completion: completion\)$"#
    if !matches(type, in: typing) {
        failures.append("typeViaUnicodeEvents() may only call DeliveryRoute.type (Kit, tested), with postKey's answers and its own `completion` as they are: "
            + "a text typed in part must never count as typed, and every typing must end, or the dictation never does. "
            + "Put a log line in doInsertText(), and a new rule in DeliveryRoute.type." + renamed)
    }

    // Its result: said to the user and the note removed, when the whole text is not in; then, always, told to insertText.
    let whole = #"if pid != 0 && insertViaAccessibility\(text, pid: pid\) \{[^{}]*\bcompletion\(true\) return \}"#
    let result = #"typeViaUnicodeEvents\(text, to: pid\) \{ result in (?:(?!\breturn\b|\bif\b|\bguard\b|[{}]).)*"#
        + #"let refusal = DeliveryRoute\.refusal\(after: result, appName: targetName, targetAlive: Self\.isAlive\(pid\), inUse: Self\.isInUse\) "#
        + #"if let refusal \{ (?=[^{}]*self\.refuse\(refusal\))(?=[^{}]*Self\.voiceTurns\.remove\(text\))(?=[^{}]*self\.refreshSpeakArmed\(\))"#
        + #"(?:(?!\breturn\b|[{}]).)*\} completion\(refusal == nil\) \}"#
    let steps = [".refuse(", "voiceTurns.remove(", "refreshSpeakArmed("]
    if !matches(whole, in: doInsert) || !matches(result, in: doInsert) || count("completion(", in: doInsert) != 2
        || steps.contains(where: { count($0, in: doInsert) != 1 }) {
        failures.append("doInsertText() may tell a text as typed only where the whole of it was handed over: completion(true) after insertViaAccessibility, and "
            + "completion(refusal == nil) with what DeliveryRoute.refusal(after: result, …) answered. A refusal is shown (refuse), its note removed and the "
            + "indicator refreshed, in `if let refusal { … }` without a `return`; completion follows it every time, or the dictation never ends." + renamed)
    }

    // And what insertText does with it.
    let handedOn = #"if delivery\.typesText \{ [^{}]*doInsertText\([^{}]*completion: wrappedCompletion\) \} else \{ [^{}]*wrappedCompletion\(true\) \}"#
    if !matches(handedOn, in: insert) || count("wrappedCompletion", in: insert) != 3 {
        failures.append("insertText() must hand `completion: wrappedCompletion` to doInsertText() as it is, and call it itself only when there is nothing to type "
            + "(wrappedCompletion(true), in the else of `if delivery.typesText`): any other answer in between tells half a text as typed and presses Enter after it." + renamed)
    }
    let next = #"let next = delivery\.next\(delivered: delivered\) guard next != \.end else \{ [^{}]*\bcompletion\(\) return \}"#
    if !matches(next, in: insert) || count("delivery.next(", in: insert) != 1 || count("delivery.pressesEnter", in: insert) != 1
        || count("pressEnter", in: insert) != 1 {
        failures.append("insertText() must let `let next = delivery.next(delivered: delivered)` (DictationDelivery, tested) decide about Enter, and nothing else, and "
            + "end the dictation (completion()) right there when it says .end: Enter after half a text sends half an instruction." + renamed)
    }
    return failures
}

/// `code` with every run of spaces and line breaks as one space, and none next to a parenthesis: a
/// wrapped line reads as the same code. Without the braces of `%{public}@`, which open no block.
private func oneLine(_ code: String) -> String {
    code.split(whereSeparator: \.isWhitespace).joined(separator: " ")
        .replacingOccurrences(of: "( ", with: "(").replacingOccurrences(of: " )", with: ")")
        .replacingOccurrences(of: #"%\{\w+\}"#, with: "%", options: .regularExpression)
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
    if let remove = typing.range(of: "voiceTurns.remove(text)"), let ends = typing.range(of: "completion(refusal == nil)") {
        if remove.lowerBound > ends.lowerBound { failures.append("doInsertText() must remove the note before it says that the text is not in") }
    } else {
        failures.append("doInsertText() must remove the note of a text that is not in, or not all of it, and then say completion(refusal == nil)")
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
