import Foundation

/// Three things in the app target that only its source can show (it is not unit-testable here).
///
/// - Every window takes the theme: a fixed light theme on a Mac in Dark Mode otherwise draws the
///   system's white text on white cards, as first-run setup did through 2.1.1.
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
        let made = count(#"\b(NSWindow|NSPanel|KeyableWindow)\("#, in: text)
        windows += made
        if made > count(#"\bThemeManager\.style\("#, in: text) {
            failures.append("\(name) makes a window without ThemeManager.style(_:) — its labels can be invisible in Dark Mode")
        }
        if name != "TriggerKey.swift", text.contains("Paths.pttHotkey") {
            failures.append("\(name) uses Paths.pttHotkey — only TriggerKey may, so that a chosen key works at once")
        }
    }
    if windows == 0 { failures.append("no window found in app/Sources/OpenWhisperer — the window check reads nothing") }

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
