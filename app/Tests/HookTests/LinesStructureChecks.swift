import Foundation
import OpenWhispererKit

/// The themes whose windows are one flat page with lines (`OWTheme.structure`). Which they are is in the
/// Kit's checks. Here: that the app asks in one place, that every window's groups are put together by
/// the piece that knows both ways, and that a mark hung in the margin has the row that makes up for it.
/// Without these the pictures of the other themes are right, and those of Paper and Ink are not.
func linesStructureFailures() -> [String] {
    var failures: [String] = []
    let sources = swiftFiles(in: Hook.repoRoot.appendingPathComponent("app/Sources/OpenWhisperer"))
    func code(_ name: String) -> String { oneSpaced(sources.first { $0.name == name }?.code ?? "") }
    func count(_ pattern: String, in text: String) -> Int { captures("(\(pattern))", in: text).count }

    // Observed, or a window that is open keeps its cards when Paper is picked.
    let manager = code("ThemeManager.swift")
    for line in ["static var drawsLines: Bool { shared.look.structure == .lines }", "structure: theme.structure,"] where !manager.contains(line) {
        failures.append("ThemeManager must hold \"\(line)\": the windows' structure is part of the observed look")
    }
    let themes = OWTheme.allCases.map { "\($0)" }
    for (name, text) in sources where name != "ThemeManager.swift" {
        if count(#"\.structure\b"#, in: text) > 0 { failures.append("\(name) asks a theme for its structure: ThemeManager.drawsLines is the observed answer") }
        if count(#"\b[tT]heme\s*[!=]=\s*(?:OWTheme)?\."#, in: text)
            + count(#"\[\s*(?:OWTheme)?\.(?:\#(themes.joined(separator: "|")))\b[^\]]*\]\s*\.contains\("#, in: text) > 0 { failures.append("\(name) asks for one theme by name: what a theme does is said in OWTheme's switches") }
        // Not `.paper`: the pages behind the pictures have a case of that name.
        if count(#"\bcase \.(?:\#(themes.filter { $0 != "paper" }.joined(separator: "|")))\b"#, in: text) > 0 { failures.append("\(name) has a case for one theme: the switches over the themes are OWTheme's") }
    }

    // The groups of a window.
    for tab in ["GeneralTab", "DictationTab", "VoiceTab", "AgentsTab", "AdvancedTab"] where !code("\(tab).swift").contains("var body: some View { OWSections {") {
        failures.append("\(tab)'s cards must stand in OWSections: in Paper and Ink they are sections that touch")
    }
    if !code("FirstRunPanes.swift").contains("OWSections(gap: 10) {") { failures.append("the last pane of first-run setup must hold its cards in OWSections(gap: 10)") }
    let settings = code("SettingsView.swift")
    for line in [".padding(ThemeManager.drawsLines ? 0 : 18)", ".zIndex(1)"] where !settings.contains(line) {
        failures.append("SettingsView must hold \"\(line)\": the lines run from edge to edge, and the first one lies under the selected tab's")
    }

    // The titlebar and the strip under it are one colour, or there is a band across the window's top.
    let backdrop = code("OWBackdrop.swift")
    for line in ["let strip: KeyPath<OWPalette, UInt32> = lines ? \\.pillFill : \\.page", "titlePlate.isHidden = !surfaces.isGlass && !lines",
                 "background(ThemeManager.drawsLines ? OWColor.pillFill : OWColor.plate, ignoresSafeAreaEdges: [])"] where !backdrop.contains(line) {
        failures.append("OWBackdrop must hold \"\(line)\": the titlebar and the tabs stand on one strip")
    }
    for name in ["OWTabBar.swift", "FirstRunView.swift"] where count(#"\.owTopStrip\(\)"#, in: code(name)) != 1 {
        failures.append("\(name) must put what stands under the titlebar on .owTopStrip()")
    }

    // A mark takes no room in a theme of lines, but the spacing after it stays: its row takes that back,
    // by the same number, or the text beside the mark stands further right than all other text.
    var marks = 0
    for (name, text) in sources where name != "OWLines.swift" {
        let hung = captures(#"\.owMark\((?:width: \d+, )?spacing: (\d+)\)"#, in: text).map { $0[0] }.sorted()
        let rows = captures(#"\.owMarkedRow\(spacing: (\d+)\)"#, in: text).map { $0[0] }.sorted()
        marks += hung.count
        if hung != rows { failures.append("\(name): each .owMark(spacing:) needs a row with .owMarkedRow of the same spacing; marks \(hung), rows \(rows)") }
        if hung.count != count(#"\.owMark\("#, in: text) { failures.append("\(name): write .owMark(width: 14, spacing: 8), with plain numbers: this check reads them") }
    }
    if marks < 20 { failures.append("only \(marks) marks found: the check of the margin reads nothing") }

    // Numbers, never another view: a branch around a tab would throw away what is typed in it.
    if captures(#"(\bif\b|\bswitch\b)"#, in: code("OWLines.swift")).isEmpty == false || code("OWLines.swift").isEmpty {
        failures.append("OWLines' modifiers must choose by a value and hold no branch: SwiftUI makes a new view for each side of one")
    }
    // A branch elsewhere is counted, so that a new one is looked at: two faces in OWBackdrop, the bar in a
    // card's header, the port's field, whose text is kept above it, and the Copy button of the instructions.
    // `drawsLines` or `lines` may stand anywhere in the condition. Behind a name of its own it is not seen.
    let known = 5
    let branches = sources.reduce(0) { $0 + count(#"\b(?:if|guard|switch)\b[^{}]*?\b(?:drawsLines|lines)\b(?! ?[.=])[^{}]*\{"#, in: oneSpaced($1.code)) }
    if branches != known { failures.append("\(branches) branches ask how the windows are drawn, not \(known): choose a number or a colour instead, or make sure that nothing is typed or open inside, and count it here") }
    // The face of a closed list, once: three copies of it drifted before.
    let faces = sources.reduce(0) { $0 + count("\"chevron\\.up\\.chevron\\.down\"", in: $1.code) }
    if faces != 1 { failures.append("the face of a closed list must be drawn by OWListFace alone (\(faces) found)") }
    return failures
}
