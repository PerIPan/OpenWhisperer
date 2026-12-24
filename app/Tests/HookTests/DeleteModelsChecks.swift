import Foundation

/// Settings → Advanced → Delete models must leave the server running again.
///
/// Through 2.1.1 it stopped the server and never started it, so every agent's `speak` failed until
/// the app was started again; and the voice still counted its deleted files as checked, so the
/// first reply after that was lost. The app target is not unit-testable here, so the order of the
/// steps is checked in its source, comments stripped.
func deleteModelsFailures() -> [String] {
    let file = Hook.repoRoot.appendingPathComponent("app/Sources/OpenWhisperer/ServerManager.swift")
    guard let text = try? String(contentsOf: file, encoding: .utf8),
          let body = functionBody(named: "deleteModels", in: swiftCodeOnly(text)) else {
        return ["ServerManager.deleteModels() not found at \(file.path)"]
    }
    // Read before `stopAll()`, and a failed start counts: with `httpServer != nil` a taken port's
    // reason was gone after the delete, and an hourglass stood in its place.
    let steps = ["let wasOn = status != .stopped", "stopAll()", "tts.forgetFiles()", "ModelStorage.deleteAll()", "startAll()"]
    let places = steps.compactMap { body.range(of: $0)?.lowerBound }
    guard places.count == steps.count, places == places.sorted() else {
        return ["ServerManager.deleteModels() must run these in this order: \(steps.joined(separator: ", "))"]
    }
    return []
}

/// The menubar triangle for a resting voice model must go when the rest is over. Nothing announces
/// that moment, so `ServerManager` reads the states again then, by the wall clock (the rest is
/// counted by it, and a Mac may sleep meanwhile). Checked in the source, comments stripped.
func voiceRestEndFailures() -> [String] {
    let file = Hook.repoRoot.appendingPathComponent("app/Sources/OpenWhisperer/ServerManager.swift")
    guard let text = try? String(contentsOf: file, encoding: .utf8) else { return ["\(file.path) not readable"] }
    let code = swiftCodeOnly(text)
    guard let refresh = functionBody(named: "refreshVoiceStates", in: code),
          let look = functionBody(named: "lookAgainAfterRest", in: code) else {
        return ["ServerManager: refreshVoiceStates() or lookAgainAfterRest() not found"]
    }
    var failures: [String] = []
    if !refresh.contains("lookAgainAfterRest()") {
        failures.append("ServerManager.refreshVoiceStates() must end in lookAgainAfterRest(): a rest's end is announced by nothing else")
    }
    for step in ["restEnd?.cancel()", "PocketModelState.nextRestEnd(voiceModelStates.values)", "self?.refreshVoiceStates()", "asyncAfter(wallDeadline:"]
    where !look.contains(step) {
        failures.append("ServerManager.lookAgainAfterRest() must have \(step)")
    }
    return failures
}
