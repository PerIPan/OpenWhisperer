import Foundation

/// How a dictation ends in `DictationManager`: no way to end one may drop what was said without a
/// word. The app target is not unit-testable here (no microphone, no screen), so the source is
/// checked, comments stripped. The wording and the decisions are in Kit and tested there.
func dictationOutcomeFailures() -> [String] {
    var failures: [String] = []
    let path = Hook.repoRoot.appendingPathComponent("app/Sources/OpenWhisperer/DictationManager.swift")
    guard let text = try? String(contentsOf: path, encoding: .utf8) else {
        return ["DictationManager.swift could not be read at \(path.path)"]
    }
    let code = swiftCodeOnly(text)
    func body(_ function: String) -> String {
        guard let body = functionBody(named: function, in: code) else {
            failures.append("DictationManager.swift: func \(function)() not found")
            return ""
        }
        return body
    }

    // MARK: The mode is changed

    // Hold-to-Talk and Press-to-Talk finish each other's recordings. Through 2.1.2 the switch
    // stopped the recorder and cancelled the transcription, without a word.
    let modeChange = body("handleModeChange")
    for drop in ["stopEngine(", "activeTranscribeTask", "uploadWatchdog", "recorder.reset("] where modeChange.contains(drop) {
        failures.append("handleModeChange() must not end a dictation by itself (\(drop)): only leaving Hands-Free does, in deactivateHandsFree()")
    }
    let leaving = body("deactivateHandsFree")
    for step in ["activeTranscribeTask?.cancel()", "recorder.stopEngine()"] where !leaving.contains(step) {
        failures.append("deactivateHandsFree() must call \(step): what Hands-Free heard is never typed in another mode")
    }
    return failures
}
