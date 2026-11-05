import Foundation
import OpenWhispererKit

/// Hands-free is on-device only, and the README says so in the app's own words.
///
/// Through 2.0.9 `KeywordDetector` set `requiresOnDeviceRecognition = false` ("falls back to
/// server if model not downloaded"), so hands-free could send the microphone, spoken replies
/// included, to Apple — against the README's "nothing you say or type leaves your machine".
/// The app target is not unit-testable here (no XCTest), so the source itself is checked.
///
/// The flag alone is not the guarantee: Apple ignores `requiresOnDeviceRecognition = true`
/// while `supportsOnDeviceRecognition` is false. What keeps audio on the Mac is that
/// `start()` reads `readiness()` and returns on `.needsOnDeviceModel` before it ever calls
/// `recognitionTask(with:)`, and that `readiness()` passes the recognizer's real
/// `supportsOnDeviceRecognition`. The v1.3.1 regression came from "make initiate work without
/// the model"; turning that `return` into `break`, or passing `supportsOnDevice: true`, would
/// send audio to Apple again, so both fail here. Comments are stripped first, so a comment
/// quoting a line can never stand in for the line.
///
/// The README states the same promise and steps as Settings → Dictation, word for word
/// (`HandsFreeBlock.noFallback`, `HandsFreeBlock.modelSteps`), so the two cannot drift.
func handsFreeOnDeviceFailures() -> [String] {
    var failures: [String] = []

    let allSources = Hook.repoRoot.appendingPathComponent("app/Sources")
    let appSources = allSources.appendingPathComponent("OpenWhisperer")
    let detector = appSources.appendingPathComponent("KeywordDetector.swift")
    guard let detectorText = try? String(contentsOf: detector, encoding: .utf8) else {
        return ["KeywordDetector.swift could not be read at \(detector.path)"]
    }
    let detectorCode = swiftCodeOnly(detectorText)

    // MARK: start() — readiness first, the missing model returns, then the one recognition task

    let taskCall = "recognitionTask(with:"
    if let start = functionBody(named: "start", in: detectorCode) {
        if let task = start.range(of: taskCall) {
            let beforeTask = String(start[..<task.lowerBound])
            if !beforeTask.contains("readiness()") {
                failures.append("KeywordDetector.start() must read readiness() before \(taskCall)")
            }
            if let returns = caseEndsInReturn(".needsOnDeviceModel", in: beforeTask) {
                if !returns {
                    failures.append("KeywordDetector.start(): the .needsOnDeviceModel case must end in `return` — Apple ignores requiresOnDeviceRecognition without the on-device model")
                }
            } else {
                failures.append("KeywordDetector.start() must handle `case .needsOnDeviceModel:` before \(taskCall)")
            }
            if beforeTask.range(of: #"requiresOnDeviceRecognition\s*=\s*true"#, options: .regularExpression) == nil {
                failures.append("KeywordDetector.start() must set requiresOnDeviceRecognition = true (in code, not a comment) before \(taskCall)")
            }
        } else {
            failures.append("KeywordDetector.start() must call \(taskCall)")
        }
    } else {
        failures.append("KeywordDetector.swift: func start() not found")
    }

    // readiness() must hand HandsFreeReadiness the recognizer's real on-device answer.
    if let readiness = functionBody(named: "readiness", in: detectorCode) {
        let realAnswer = #"supportsOnDevice:\s*[A-Za-z_][A-Za-z0-9_]*\??\.supportsOnDeviceRecognition\s*(\?\?\s*false\s*)?[,)]"#
        if readiness.range(of: realAnswer, options: .regularExpression) == nil {
            failures.append("KeywordDetector.readiness() must pass supportsOnDevice: <recognizer>.supportsOnDeviceRecognition (?? false), never a constant")
        }
    } else {
        failures.append("KeywordDetector.swift: func readiness() not found")
    }

    // MARK: Across the app — one recognition task, and never a server fallback

    var taskCalls: [String] = []
    let offPattern = try! NSRegularExpression(pattern: #"requiresOnDeviceRecognition\s*=\s*(false|!)"#)
    let files = FileManager.default.enumerator(at: allSources, includingPropertiesForKeys: nil)
    while let url = files?.nextObject() as? URL {
        guard url.pathExtension == "swift", let text = try? String(contentsOf: url, encoding: .utf8) else { continue }
        let code = swiftCodeOnly(text)
        taskCalls += Array(repeating: url.lastPathComponent, count: code.components(separatedBy: taskCall).count - 1)
        for line in code.components(separatedBy: "\n")
        where offPattern.firstMatch(in: line, range: NSRange(line.startIndex..., in: line)) != nil {
            failures.append("\(url.lastPathComponent): turns on-device recognition off — never a server fallback: \(line.trimmingCharacters(in: .whitespaces))")
        }
    }
    if taskCalls != ["KeywordDetector.swift"] {
        failures.append("app/Sources must call \(taskCall) exactly once, in KeywordDetector.start() — found: \(taskCalls)")
    }

    // MARK: README — the same words as Settings

    let readmePath = Hook.repoRoot.appendingPathComponent("README.md")
    guard let readme = try? String(contentsOf: readmePath, encoding: .utf8) else {
        return failures + ["README.md could not be read at \(readmePath.path)"]
    }
    for (name, sentence) in [("HandsFreeBlock.noFallback", HandsFreeBlock.noFallback),
                             ("HandsFreeBlock.modelSteps", HandsFreeBlock.modelSteps)]
    where !readme.contains(sentence) {
        failures.append("README.md must say \(name) word for word: \"\(sentence)\"")
    }
    if !readme.contains("Check Again") {
        failures.append("README.md must name the Check Again button the fix ends with")
    }
    return failures
}

/// Hands-free reopens listening in one place only, and never while a block says it is off.
///
/// A block (`HandsFreeBlock`) can land while a transcription is being typed. Each resume site
/// used to check only `interactionMode == .handsFree`, so the typing's completion reopened the
/// microphone and restarted the detector while Settings, the overlay and the menubar still
/// said "Hands-Free off". Now `resumeHandsFreeListening()` is the only caller of
/// `recorder.resumeListening()` and `listenForKeywords()` the only caller of
/// `keywordDetector.start()`, and both refuse unless hands-free is the mode and nothing blocks it.
func handsFreeResumeFailures() -> [String] {
    var failures: [String] = []
    let path = Hook.repoRoot.appendingPathComponent("app/Sources/OpenWhisperer/DictationManager.swift")
    guard let text = try? String(contentsOf: path, encoding: .utf8) else {
        return ["DictationManager.swift could not be read at \(path.path)"]
    }
    let code = swiftCodeOnly(text)
    for (call, helper) in [("recorder.resumeListening()", "resumeHandsFreeListening"),
                           ("keywordDetector.start()", "listenForKeywords")] {
        let count = code.components(separatedBy: call).count - 1
        guard let body = functionBody(named: helper, in: code) else {
            failures.append("DictationManager.swift: func \(helper)() not found")
            continue
        }
        if count != 1 || !body.contains(call) {
            failures.append("DictationManager.swift: \(call) must be called only from \(helper)(), found \(count) call(s)")
        }
        guard let callRange = body.range(of: call) else { continue }
        let guardText = String(body[..<callRange.lowerBound])
        for condition in ["interactionMode == .handsFree", "handsFreeBlock == nil"] where !guardText.contains(condition) {
            failures.append("DictationManager.\(helper)() must check \(condition) before \(call)")
        }
    }
    return failures
}

// MARK: - Source helpers

/// Swift source with `//` comments removed, line by line. A `//` inside a string literal also
/// cuts the rest of its line — harmless for these checks, which look for code that must be
/// there, or count calls no string holds.
func swiftCodeOnly(_ source: String) -> String {
    source.components(separatedBy: "\n")
        .map { $0.components(separatedBy: "//").first ?? $0 }
        .joined(separator: "\n")
}

/// The body of the first `func name(` in `code`, between its matched braces; nil if absent.
func functionBody(named name: String, in code: String) -> String? {
    guard let signature = code.range(of: "func \(name)("),
          let open = code[signature.upperBound...].firstIndex(of: "{") else { return nil }
    var depth = 0
    var index = open
    while index < code.endIndex {
        switch code[index] {
        case "{": depth += 1
        case "}":
            depth -= 1
            if depth == 0 { return String(code[code.index(after: open)..<index]) }
        default: break
        }
        index = code.index(after: index)
    }
    return nil
}

/// Whether the `case <label>:` arm in `code` ends in `return` (its last statement, before the
/// next `case`, `default` or closing brace); nil when there is no such arm.
func caseEndsInReturn(_ label: String, in code: String) -> Bool? {
    let escaped = NSRegularExpression.escapedPattern(for: label)
    guard let arm = code.range(of: #"case\s+"# + escaped + #"\s*:"#, options: .regularExpression) else { return nil }
    let rest = code[arm.upperBound...]
    let end = rest.range(of: #"\n\s*(case\s|default\s*:|\})"#, options: .regularExpression)?.lowerBound ?? rest.endIndex
    let lastStatement = rest[..<end]
        .components(separatedBy: "\n")
        .map { $0.trimmingCharacters(in: .whitespaces) }
        .last { !$0.isEmpty }
    return lastStatement == "return"
}
