import Foundation

/// Hold-to-Talk is what a new install gets, and the first mode wherever the app lists them (owner,
/// 26 Dec 2026). `InteractionMode` is in the app target, which is not unit-testable here, so its
/// source is checked.
///
/// - Nothing stored, or an unknown value, is Hold-to-Talk.
/// - Both pickers list `allCases`, so the order of the cases is the order on screen.
/// - The stored files hold the raw strings: a renamed one would lose the choice of whoever made it.
func defaultModeFailures() -> [String] {
    var failures: [String] = []
    let code = appSourceCode()
    guard let mode = code["InteractionMode.swift"] else { return ["InteractionMode.swift could not be read"] }

    let cases = captures(#"\bcase\s+(\w+)\s*=\s*"(\w+)""#, in: mode)
    if cases.first?.first != "holdToTalk" {
        failures.append("InteractionMode's first case must be holdToTalk, the default: the pickers list the cases in order, found \(cases.compactMap(\.first))")
    }
    if Set(cases) != [["holdToTalk", "holdToTalk"], ["pressToTalk", "pressToTalk"], ["handsFree", "handsFree"]] {
        failures.append("InteractionMode's stored values must stay holdToTalk, pressToTalk and handsFree: found \(cases)")
    }
    let load = functionBody(named: "load", in: mode) ?? ""
    if captures(#"\belse\s*\{\s*return\s+(?:InteractionMode)?\.(\w+)\s*\}"#, in: load) != [["holdToTalk"]] {
        failures.append("InteractionMode.load() must fall back to .holdToTalk when nothing, or nothing known, is stored")
    }

    var pickers = 0
    // One value for all of them: a list with a copy of its own goes on showing the old mode after a
    // pick in another window. The file is read at launch, and by the server, off the main thread.
    let readers = ["InteractionMode.swift", "AppDelegate.swift", "TTSHTTPServer.swift"]
    for (name, text) in code where !readers.contains(name) {
        if text.contains("InteractionMode.load()") || text.range(of: #"@State[^\n]*InteractionMode"#, options: .regularExpression) != nil {
            failures.append("\(name) must read the mode from dictationManager.interactionMode, not keep a copy")
        }
    }
    let written = code.values.reduce(0) { $0 + captures(#"(dictationManager\.choose\(\$0\))"#, in: $1).count }
    if written != 2 || code["DictationManager.swift"].flatMap({ functionBody(named: "choose", in: $0) })?
        .range(of: #"mode\.save\(\)\s*interactionMode = mode"#, options: .regularExpression) == nil {
        failures.append("both Mode pickers must set the mode with DictationManager.choose(), which stores it and switches to it")
    }
    for (name, text) in code {
        pickers += captures(#"\boptions:\s*(InteractionMode\.allCases)\.map\b"#, in: text).count
        for value in captures(#":\s*InteractionMode\s*=\s*\.(\w+)"#, in: text) where value != ["holdToTalk"] {
            failures.append("\(name) starts with .\(value[0]) before the stored mode is read: the default is .holdToTalk")
        }
    }
    if pickers != 2 {
        failures.append("both Mode pickers (Settings and first-run setup) must list InteractionMode.allCases, found \(pickers)")
    }
    return failures
}

/// Settings → Dictation: the overlay's three explanations are behind info icons, not on the page
/// (owner, 26 Dec 2026).
///
/// - Each is given to an `OWInfoTip`, and to nothing else.
/// - No icon is inside a view that can be disabled: a disabled button opens neither on a click nor
///   with Space, and the explanation is needed most where a setting is dimmed.
/// - What such a reader would miss stays on the page: why a row is dimmed, and why the overlay is
///   filled with Glass chosen.
func overlayInfoTipFailures() -> [String] {
    var failures: [String] = []
    guard let tab = appSourceCode()["DictationTab.swift"] else { return ["DictationTab.swift could not be read"] }

    for text in ["OverlayFace.explanation", "OverlayPresence.activeOnlyExplanation", "OverlayText.pinnedSettingExplanation"] {
        let escaped = NSRegularExpression.escapedPattern(for: text)
        let uses = captures("(\(escaped))\\b", in: tab).count
        let tips = captures("OWInfoTip\\(\\s*text:\\s*(\(escaped))\\b", in: tab).count
        if tips != 1 || uses != 1 {
            failures.append("DictationTab must give \(text) to one OWInfoTip and use it nowhere else: \(tips) info icon(s), \(uses) use(s)")
        }
    }
    // Both are asked for, and both are drawn: `overlayNote` is what draws one.
    let drawn = captures(#"(?<!func )\b(overlayNote)\("#, in: tab).count
    if !tab.contains(".filledNote(") || !tab.contains(".pinnedSettingNote(") || drawn != 2 {
        failures.append("DictationTab must draw OverlayFace.filledNote and OverlayText.pinnedSettingNote on the page, \(drawn) line(s) drawn: an explanation behind an icon does not say why a row is dimmed or the overlay filled")
    }

    var icons = 0
    var from = tab.startIndex
    while let icon = tab.range(of: "OWInfoTip(", range: from..<tab.endIndex) {
        icons += 1
        from = icon.upperBound
        let off = Set(modifiers(onAndAround: icon, in: tab)).intersection(["disabled", "dimmed"])
        if !off.isEmpty {
            let line = tab[..<icon.lowerBound].reduce(1) { $1 == "\n" ? $0 + 1 : $0 }
            failures.append("DictationTab.swift:\(line): an info icon is inside a view with .\(off.sorted().joined(separator: ", .")): it cannot be opened while its setting is dimmed")
        }
    }
    // The icons are in overlaySettings, and that is in howYouTalkCard: what is put on or around
    // either where it is used holds the icons too.
    for view in ["overlaySettings", "howYouTalkCard"] {
        var uses = 0
        var from = tab.startIndex
        while let use = tab.range(of: "(?<!var )\\b\(view)\\b", options: .regularExpression, range: from..<tab.endIndex) {
            uses += 1
            from = use.upperBound
            let off = Set(modifiers(onAndAroundViewEndingAt: use.upperBound, in: tab)).intersection(["disabled", "dimmed"])
            if !off.isEmpty { failures.append("DictationTab: \(view) is used with, or inside a view with, .\(off.sorted().joined(separator: ", .")): its info icons cannot be opened then") }
        }
        if uses == 0 { failures.append("DictationTab must show \(view)") }
    }
    if icons == 0 { failures.append("no OWInfoTip found in DictationTab: the check of the disabled views reads nothing") }
    return failures
}

/// The app target's sources without comments, by file name.
private func appSourceCode() -> [String: String] {
    let sources = Hook.repoRoot.appendingPathComponent("app/Sources/OpenWhisperer")
    let names = (FileManager.default.enumerator(atPath: sources.path)?.allObjects as? [String]) ?? []
    var code: [String: String] = [:]
    for name in names where name.hasSuffix(".swift") {
        guard let text = try? String(contentsOf: sources.appendingPathComponent(name), encoding: .utf8) else { continue }
        code[(name as NSString).lastPathComponent] = swiftCodeOnly(text)
    }
    return code
}

/// The capture groups of every match of `pattern`.
private func captures(_ pattern: String, in text: String) -> [[String]] {
    let regex = try! NSRegularExpression(pattern: pattern)
    return regex.matches(in: text, range: NSRange(text.startIndex..., in: text)).map { match in
        (1..<match.numberOfRanges).compactMap { Range(match.range(at: $0), in: text).map { String(text[$0]) } }
    }
}

/// The names of the modifiers (`.name(…)`) on the view made by `call`, whose range ends with its
/// opening parenthesis, and on every view whose braces hold it.
private func modifiers(onAndAround call: Range<String.Index>, in code: String) -> [String] {
    var end = code.index(before: call.upperBound)
    skipBlock(from: &end, in: code)
    return modifiers(onAndAroundViewEndingAt: end, in: code)
}

/// The same for the view whose expression, without its modifiers, ends at `end`.
private func modifiers(onAndAroundViewEndingAt end: String.Index, in code: String) -> [String] {
    var i = end
    var names = readChain(from: &i, in: code)
    while i < code.endIndex {
        switch code[i] {
        case "{": skipBlock(from: &i, in: code)
        case "}":
            i = code.index(after: i)
            names += readChain(from: &i, in: code)
        default: i = code.index(after: i)
        }
    }
    return names
}

private func readChain(from i: inout String.Index, in code: String) -> [String] {
    var names: [String] = []
    func skipSpace() { while i < code.endIndex, code[i].isWhitespace { i = code.index(after: i) } }
    while true {
        skipSpace()
        guard i < code.endIndex, code[i] == "." else { return names }
        i = code.index(after: i)
        let start = i
        while i < code.endIndex, code[i].isLetter || code[i].isNumber { i = code.index(after: i) }
        names.append(String(code[start..<i]))
        if i < code.endIndex, code[i] == "(" { skipBlock(from: &i, in: code) }
        skipSpace()
        if i < code.endIndex, code[i] == "{" { skipBlock(from: &i, in: code) }
    }
}

/// Past the parenthesis or brace that opens at `i`, to after the one that closes it.
private func skipBlock(from i: inout String.Index, in code: String) {
    let open = code[i], close: Character = open == "(" ? ")" : "}"
    var depth = 0
    while i < code.endIndex {
        if code[i] == open { depth += 1 }
        if code[i] == close { depth -= 1 }
        i = code.index(after: i)
        if depth == 0 { return }
    }
}
