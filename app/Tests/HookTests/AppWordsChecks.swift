import Foundation

/// The words the app and the README show, where the owner's style can be read by a machine: no dash as
/// punctuation (a colon, a full stop or "and" says it), macOS's own names as macOS writes them, and the
/// whole path to a pane of System Settings.
///
/// The app's texts are read from its sources, comments and log calls stripped. A heading between two
/// dashes is no punctuation (Copy Diagnostics). Not read: `PocketText` and `PocketLanguages`, where the
/// dashes are those of a text to be spoken.
///
/// CHANGELOG.md is read for the same two mistakes as the README, "menubar" and half a path: the notes were
/// held to that while all of them stood in the README, and every one of them passes. Dashes are read in
/// neither file: the older notes are full of them, and a released note stays as it is.
func appWordsFailures() -> [String] {
    var failures: [String] = []
    let sources = swiftFiles(in: Hook.repoRoot.appendingPathComponent("app/Sources"))
    if sources.count < 50 { failures.append("appWordsFailures read only \(sources.count) files") }
    for (name, code) in sources where !["PocketText.swift", "PocketLanguages.swift"].contains(name) {
        // Every log call, whatever it is handed.
        let shown = logCalls(in: code, handed: #"[\s\S]"#).reduce(code) { $0.replacingOccurrences(of: $1, with: "") }
            .replacingOccurrences(of: #""— [^—"]+ —(\\n|")"#, with: "", options: .regularExpression)
        for line in shown.components(separatedBy: "\n") {
            let words = line.trimmingCharacters(in: .whitespaces)
            if words.range(of: "[—–]", options: .regularExpression) != nil {
                failures.append("\(name) shows a dash: write a colon, a full stop or \"and\": \(words)")
            }
            if words.range(of: #"\b[Mm]enubar\b"#, options: .regularExpression) != nil {
                failures.append("\(name) says \"menubar\", which macOS writes \"menu bar\": \(words)")
            }
        }
    }
    func code(_ name: String) -> String { sources.first { $0.name == name }?.code ?? "" }

    let mistakes = [
        (#"(?i)menubar"#, "\"menubar\", which macOS writes \"menu bar\""),
        // The Accessibility in the sidebar of System Settings lists no apps.
        (#"(?<!System Settings → )Privacy & Security →|Accessibility settings|granted in System Settings"#,
         "a pane of System Settings without its whole path (System Settings → Privacy & Security → …)"),
    ]
    for file in ["README.md", "CHANGELOG.md"] {
        let text = (try? String(contentsOf: Hook.repoRoot.appendingPathComponent(file), encoding: .utf8)) ?? ""
        for (pattern, what) in mistakes {
            for found in captures("(.{0,40}(?:\(pattern)).{0,40})", in: text) { failures.append("\(file) has \(what): …\(found[0])…") }
        }
        if text.isEmpty { failures.append("\(file) could not be read") }
    }

    if !code("GeneralTab.swift").contains("Turn Open Whisperer on in System Settings, General, \\(Self.loginItemsPane).") {
        failures.append("Settings → General must name the whole path to macOS's list of login items: System Settings, General, and its pane's own name")
    }
    // Pi has MCP since its release 0.99.0 (29 Sep 2026, its CHANGELOG).
    if code("ConfigManager.swift").range(of: #"(?i)\bno MCP\b"#, options: .regularExpression) != nil {
        failures.append("the setup instructions for Pi must not say that Pi has no MCP: it has since its release 0.99.0")
    }
    return failures
}
