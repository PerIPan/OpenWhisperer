import Foundation
import OpenWhispererKit

/// Checks for `StateReport`: the answer of `GET /v1/state`, which other programs read by its keys.
func stateReportFailures() -> [String] {
    var failures: [String] = []

    func expect(_ report: StateReport, _ want: String, _ name: String) {
        let got = String(decoding: report.json, as: UTF8.self)
        if got != want { failures.append("StateReport.\(name): got \(got), expected \(want)") }
    }
    func report(version: String? = "2.1.2", recording: Bool = false, speaking: Bool = false, muted: Bool = false,
                autoSubmit: Bool = false, handsFree: Bool = false, storedFocus: String? = nil, target: String? = nil) -> StateReport {
        StateReport(version: version, recording: recording, speaking: speaking, muted: muted,
                    autoSubmit: autoSubmit, handsFree: handsFree, storedFocus: storedFocus, target: target)
    }

    // Exactly these keys, sorted; `focus` and `target` are there as null, never left out.
    expect(report(), #"{"app":"OpenWhisperer","focus":null,"muted":false,"recording":false,"speaking":false,"submits":false,"target":null,"version":"2.1.2"}"#, "atRest")
    expect(report(recording: true, speaking: true, muted: true, autoSubmit: true, storedFocus: "bundleid:com.mitchellh.ghostty\n",
                  target: "My Tool"),
           #"{"app":"OpenWhisperer","focus":"bundleid:com.mitchellh.ghostty","muted":true,"recording":true,"speaking":true,"submits":true,"target":"My Tool","version":"2.1.2"}"#, "everything")
    // Each flag on its own key.
    expect(report(recording: true), #"{"app":"OpenWhisperer","focus":null,"muted":false,"recording":true,"speaking":false,"submits":false,"target":null,"version":"2.1.2"}"#, "recording")
    expect(report(speaking: true), #"{"app":"OpenWhisperer","focus":null,"muted":false,"recording":false,"speaking":true,"submits":false,"target":null,"version":"2.1.2"}"#, "speaking")
    expect(report(muted: true), #"{"app":"OpenWhisperer","focus":null,"muted":true,"recording":false,"speaking":false,"submits":false,"target":null,"version":"2.1.2"}"#, "muted")

    func field(_ key: String, _ report: StateReport) -> Any? {
        ((try? JSONSerialization.jsonObject(with: report.json)) as? [String: Any])?[key]
    }
    // Hands-free presses Enter without Auto-Submit.
    for (autoSubmit, handsFree) in [(false, false), (true, false), (false, true), (true, true)] {
        let got = field("submits", report(autoSubmit: autoSubmit, handsFree: handsFree)) as? Bool
        if got != (autoSubmit || handsFree) {
            failures.append("StateReport.submits: Auto-Submit \(autoSubmit), hands-free \(handsFree) gave \(String(describing: got))")
        }
    }
    for empty in ["", " \n"] where !(field("focus", report(storedFocus: empty)) is NSNull) {
        failures.append("StateReport.focus: \(empty.debugDescription) should be null")
    }
    // The app a dictation went to: by bundle id, by name, or none yet. App Focus says nothing about it.
    for target in ["bundleid:com.mitchellh.ghostty", "My Tool", nil] as [String?] {
        let got = field("target", report(storedFocus: "Code", target: target))
        if target == nil ? !(got is NSNull) : got as? String != target {
            failures.append("StateReport.target: \(String(describing: target)) gave \(String(describing: got))")
        }
    }
    let odd = "  Caf\u{e9} \"Code\" \\ 1/2 \n"
    if field("focus", report(storedFocus: odd)) as? String != "Caf\u{e9} \"Code\" \\ 1/2" {
        failures.append("StateReport.focus: a name with quotes must come back whole, trimmed")
    }
    // `swift run` and `--serve-tts` have no bundle.
    for none in [nil, ""] as [String?] where field("version", report(version: none)) as? String != "dev" {
        failures.append("StateReport.version: \(none.debugDescription) should read \"dev\"")
    }
    return failures
}
