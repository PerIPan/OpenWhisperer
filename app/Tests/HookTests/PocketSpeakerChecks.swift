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

/// A line without a letter or a digit (`PocketText.hasWords`, Kit) never reaches the speech program,
/// which makes a noise of it, and a whole text like that is not answered "Speaking.".
func wordlessLineFailures() -> [String] {
    func body(of name: String, in file: String) -> String? {
        let url = Hook.repoRoot.appendingPathComponent("app/Sources/OpenWhisperer/\(file)")
        return (try? String(contentsOf: url, encoding: .utf8)).flatMap { functionBody(named: name, in: swiftCodeOnly($0)) }
    }
    var failures: [String] = []
    if let samples = body(of: "samples", in: "PocketSpeaker.swift"),
       let rule = samples.range(of: "guard PocketText.hasWords(spoken) else { throw Failure.nothingToSay }"),
       let run = samples.range(of: "PocketProcess.run("), rule.lowerBound < run.lowerBound {} else {
        failures.append("PocketSpeaker.samples() must refuse a line without a letter or a digit before it runs the speech program")
    }
    if body(of: "notSpokenReason", in: "TTSEngines.swift")?
        .contains("guard PocketText.hasWords(text) else { return PocketReadiness.noWordsMessage }") != true {
        failures.append("TTSEngines.notSpokenReason() must say that a text without a letter or a digit is not spoken")
    }
    return failures
}

/// The first language detection of a process loads Apple's language model (38 ms measured, 24 Dec
/// 2026, then 1 to 2 ms), and the first reply after launch paid for it. It is done at launch, in a
/// task of its own: nothing waits for it.
func languageDetectionWarmFailures() -> [String] {
    let file = Hook.repoRoot.appendingPathComponent("app/Sources/OpenWhisperer/TTSEngines.swift")
    guard let text = try? String(contentsOf: file, encoding: .utf8),
          let prepare = functionBody(named: "prepare", in: swiftCodeOnly(text)) else {
        return ["TTSEngines.prepare() not found at \(file.path)"]
    }
    guard prepare.contains("Task.detached(priority: .utility) { TextLanguageDetector.warmUp() }") else {
        return ["TTSEngines.prepare() must warm the language detection in a background task of its own"]
    }
    return []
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
