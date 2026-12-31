import Foundation

/// A press on Connect moves nothing under the pointer, and a double click presses once. Read in the sources:
/// that it is so was tried with clicks, which this runner can't do.
///
/// Through 31 Dec 2026 setup scrolled to the answer, and a click where the next agent's Connect had stood
/// connected the agent after it. Its list was sorted again after every press, as in 2.3.0: Connect makes an
/// agent's folder, so one that was not found on the Mac moved up. In Settings Disconnect comes where Connect was.
func connectPressFailures() -> [String] {
    var failures: [String] = []
    let app = Hook.repoRoot.appendingPathComponent("app/Sources/OpenWhisperer")
    let setup = swiftFiles(in: app.appendingPathComponent("FirstRun"))
    func code(_ name: String, in files: [(name: String, code: String)]) -> String { files.first { $0.name == name }?.code ?? "" }

    // The page is moved by the user alone.
    for (name, text) in setup {
        for word in ["ScrollViewReader", "scrollTo", "scrollPosition", "defaultScrollAnchor"] where text.contains(word) {
            failures.append("\(name) has \(word): setup's list must not move by itself, or another agent's button lies under the pointer")
        }
    }

    // The answer stands under the list, and what holds both is as high with it as without.
    let view = oneSpaced(code("FirstRunView.swift", in: setup)), panes = code("FirstRunPanes.swift", in: setup)
    let strip = "if let answer = selection.answer { Divider().overlay(OWColor.line) FirstRunAnswerStrip(answer: answer).owPlate() } } .frame(height: scrolls ? 330 : nil)"
    if !view.contains("if scrolls { ScrollView { page } } else {") || !view.contains(strip) || !captures(#"(\.answer\b(?! =))"#, in: panes).isEmpty {
        failures.append("setup must draw the answer to Connect in FirstRunView, in a strip under the list, both in one place of 330 pt")
    }
    if !view.contains("var pane: FirstRunPane = .permissions { didSet { answer = nil } }") {
        failures.append("FirstRunSelection must forget the answer when the pane changes, or its strip stands under another pane")
    }
    // It never gets lower: the list would grow, and one that stands at its end would move its rows.
    for line in ["{ tallest = max(tallest, $0) }", "minHeight: tallest,"] where !oneSpaced(panes).contains(line) {
        failures.append("FirstRunAnswerStrip must hold \"\(line)\": a lower answer after a higher one moves the list")
    }

    // The rows are sorted when the pane comes, and never by a press.
    if captures(#"(\bordered(?:\s*=(?!=)|\.(?:sort|swapAt|move|reverse|insert|remove|append)))"#, in: panes).count != 1 || !oneSpaced(panes).contains(".onAppear { ordered = AgentDetection.orderedByPresence()")
        || !panes.contains("ForEach(Array(ordered.enumerated()), id: \\.element)") {
        failures.append("setup must sort its agents once, in the pane's .onAppear: Connect makes an agent's folder, and the row would move up")
    }

    let settings = swiftFiles(in: app.appendingPathComponent("Settings"))
    for (file, text, name) in [("FirstRunPanes", panes, "connect"), ("AgentsTab", code("AgentsTab.swift", in: settings), "connect"),
                               ("AgentsTab", code("AgentsTab.swift", in: settings), "disconnect")] {
        let body = functionBody(named: name, in: text)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        if !body.hasPrefix("if OWClick.isRepeated() { return }") {
            failures.append("\(file).\(name) must begin with OWClick.isRepeated(): the second click of a double click presses what came in the button's place")
        }
    }
    let controls = code("SettingsControls.swift", in: swiftFiles(in: app))
    let click = oneSpaced(functionBody(named: "isRepeated", in: controls) ?? "")
    if click.contains("clickCount") {
        failures.append("OWClick must go by time and place: macOS counts a click from 1 again when the pointer moved 2 pt")
    }
    // First, and before the refusal: an event that is refused counts as looked at too.
    let first = "guard let event = NSApp.currentEvent, event.type == .leftMouseUp, event.timestamp != seen else { return false } let time = event.timestamp, place = event.locationInWindow seen = time if let taken,"
    if !click.hasPrefix(" " + first) {
        failures.append("OWClick.isRepeated() must begin with \"\(first)\"")
    }
    for part in ["time - taken.time < NSEvent.doubleClickInterval + 0.2,",
                 "hypot(place.x - taken.place.x, place.y - taken.place.y) < 10 { return true }", "taken = (time, place)"] where !click.contains(part) {
        failures.append("OWClick.isRepeated() must hold \"\(part)\"")
    }
    return failures
}
