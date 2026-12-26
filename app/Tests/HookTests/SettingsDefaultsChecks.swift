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
