import Foundation

/// A failed check of the app's code seal must be made again by itself.
///
/// The seal is checked again when the speech program's file changes while the app runs (the app is
/// being replaced on disk, say). Through 2.1.2 one failure there left the model counted as loaded,
/// so `fetchIfIdle` did nothing and every `speak` was answered "Not spoken" until Try Again or a
/// new start of the app. It needs a packaged app, so the source is checked, comments stripped.
func sealCheckedAgainFailures() -> [String] {
    let file = Hook.repoRoot.appendingPathComponent("app/Sources/OpenWhisperer/PocketSpeaker.swift")
    guard let text = try? String(contentsOf: file, encoding: .utf8) else { return ["\(file.path) not readable"] }
    let code = swiftCodeOnly(text)
    guard let broken = block(after: "if case Failure.sealBroken = error", in: functionBody(named: "samples", in: code) ?? ""),
          let fetch = functionBody(named: "fetchIfIdle", in: code), let prepare = functionBody(named: "prepare", in: code) else {
        return ["PocketSpeaker: samples() with its sealBroken branch, fetchIfIdle() or prepare() not found"]
    }
    var failures: [String] = []
    if !broken.contains("modelReady.remove(model.name)") {
        failures.append("PocketSpeaker.samples(): a broken seal must take the model out of modelReady, or nothing checks the seal again")
    }
    // The next reply reaches the check through these two, and a seal that stays broken waits longer each time.
    if !fetch.contains("!modelReady.contains(model.name)") || !fetch.contains("modelBackoff[model.name]?.isResting") {
        failures.append("PocketSpeaker.fetchIfIdle() must load a model that is not ready, after the wait of a failed try")
    }
    // Loaded again means ready, so a rest from failed lines before that must not go on behind it.
    guard let forgets = prepare.range(of: "health[model.name] = nil"), let ready = prepare.range(of: "status.set(.ready, for: model)"),
          forgets.lowerBound < ready.lowerBound else {
        return failures + ["PocketSpeaker.prepare() must forget the model's failed lines before it says ready: it would say so while resting"]
    }
    return failures
}

/// The code between the braces that follow `start`; nil when it is not there.
func block(after start: String, in code: String) -> String? {
    guard let head = code.range(of: start), let open = code[head.upperBound...].firstIndex(of: "{") else { return nil }
    var depth = 0
    for index in code[open...].indices {
        if code[index] == "{" { depth += 1 } else if code[index] == "}" { depth -= 1 }
        if depth == 0 { return String(code[code.index(after: open)..<index]) }
    }
    return nil
}
