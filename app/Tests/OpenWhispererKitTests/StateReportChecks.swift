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
                autoSubmit: Bool = false, handsFree: Bool = false, storedFocus: String? = nil,
                dictation: StateReport.Dictation? = nil, target: String? = nil) -> StateReport {
        StateReport(version: version, recording: recording, speaking: speaking, muted: muted,
                    autoSubmit: autoSubmit, handsFree: handsFree, storedFocus: storedFocus, dictation: dictation, target: target)
    }
    let writtenAt = Date(timeIntervalSince1970: 1_798_294_221.5)

    // Exactly these nine keys, sorted; `dictation`, `focus` and `target` are there as null, never left out.
    expect(report(), #"{"app":"OpenWhisperer","dictation":null,"focus":null,"muted":false,"recording":false,"speaking":false,"submits":false,"target":null,"version":"2.1.2"}"#, "atRest")
    expect(report(recording: true, speaking: true, muted: true, autoSubmit: true, storedFocus: "bundleid:com.mitchellh.ghostty\n",
                  dictation: .init(writtenAt: writtenAt, enter: true, typed: true), target: "My Tool"),
           #"{"app":"OpenWhisperer","dictation":{"at":1798294221500,"enter":true,"typed":true},"focus":"bundleid:com.mitchellh.ghostty","muted":true,"recording":true,"speaking":true,"submits":true,"target":"My Tool","version":"2.1.2"}"#, "everything")
    // Each flag on its own key.
    expect(report(recording: true), #"{"app":"OpenWhisperer","dictation":null,"focus":null,"muted":false,"recording":true,"speaking":false,"submits":false,"target":null,"version":"2.1.2"}"#, "recording")
    expect(report(speaking: true), #"{"app":"OpenWhisperer","dictation":null,"focus":null,"muted":false,"recording":false,"speaking":true,"submits":false,"target":null,"version":"2.1.2"}"#, "speaking")
    expect(report(muted: true), #"{"app":"OpenWhisperer","dictation":null,"focus":null,"muted":true,"recording":false,"speaking":false,"submits":false,"target":null,"version":"2.1.2"}"#, "muted")

    // The newest dictation: exactly these three keys, `typed` as null while it is not known. Neither
    // Auto-Submit nor hands-free stands in for `enter`: Enter can be held for this one text.
    for (enter, typed, want) in [
        (false, nil, #""enter":false,"typed":null"#), (true, nil, #""enter":true,"typed":null"#),
        (false, true, #""enter":false,"typed":true"#), (true, true, #""enter":true,"typed":true"#),
        (false, false, #""enter":false,"typed":false"#), (true, false, #""enter":true,"typed":false"#),
    ] as [(Bool, Bool?, String)] {
        expect(report(autoSubmit: !enter, dictation: .init(writtenAt: writtenAt, enter: enter, typed: typed)),
               #"{"app":"OpenWhisperer","dictation":{"at":1798294221500,\#(want)},"focus":null,"muted":false,"recording":false,"speaking":false,"submits":\#(!enter),"target":null,"version":"2.1.2"}"#,
               "dictation enter \(enter) typed \(String(describing: typed))")
    }
    // A text just handed over: whether it is in is not known yet.
    if StateReport.Dictation(writtenAt: writtenAt, enter: false).typed != nil {
        failures.append("StateReport.Dictation: `typed` must start as not known")
    }
    // Rounded down, as the seconds in the note are.
    for (seconds, at) in [(1_798_294_221.0, 1_798_294_221_000), (1_798_294_221.9996, 1_798_294_221_999)] {
        let got = StateReport.Dictation(writtenAt: Date(timeIntervalSince1970: seconds), enter: false).at
        if got != at { failures.append("StateReport.Dictation.at: \(seconds) gave \(got), expected \(at)") }
    }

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
