import Foundation
import OpenWhispererKit

/// Checks for `PrintsNoText`: what holds a dictated or spoken text, or the name of who speaks, shows
/// neither, however it is printed. A log line can then hold the whole value (`transcriptLogFailures`,
/// HookTests, looks only for the texts themselves).
func printsNoTextFailures() -> [String] {
    let text = "the words", name = "atlas"
    var queue = ReplyQueue()
    let id = queue.add(text: text, voice: "", callerName: name) ?? ""
    let waits = queue
    let item = queue.next()
    _ = queue.add(text: text, voice: "")

    let body = Data(#"{"input":"the words","from":"atlas"}"#.utf8)
    let http = HTTPRequest.parse(Data("POST /v1/audio/play HTTP/1.1\r\nUser-Agent: atlas\r\nContent-Length: \(body.count)\r\n\r\n".utf8) + body)
    let call = Data(#"{"id":1,"method":"tools/call","params":{"name":"speak","arguments":{"text":"the words"}}}"#.utf8)
    var history = TranscriptHistoryBuffer()
    history.append(text)

    /// Each with what it does show, so that a log line about it says something.
    let values: [(what: String, value: Any?, shows: [String])] = [
        ("ReplyQueue.Item", item, [id, "9 characters", "with a name"]),
        ("ReplyQueue", queue, [id, "9 characters", "with a name", "1 waiting"]),
        ("ReplyQueue, waiting", waits, ["nothing", "1 waiting"]),
        ("SpeechRequest", SpeechRequest(body: body), ["9 characters", "with a name"]),
        ("HTTPRequest", http, ["POST /v1/audio/play", "\(body.count) bytes"]),
        ("MCPOutcome.speak", MCPServer().handle(call), ["9 characters"]),
        ("MCPOutcome.notSpoken", MCPServer().handle(call, notSpoken: { _, _ in "no" }), ["9 characters"]),
        ("Transcript", Transcript(text: text, missing: .end), ["9 characters", "end"]),
        ("DecodedPart", DecodedPart(text: text, reachedLimit: true), ["9 characters", "at the model's limit"]),
        ("DecodedPart, failed", DecodedPart(error: CancellationError()), ["failed"]),
        ("TranscriptHistoryBuffer", history, ["dictations: 1"]),
    ]
    struct Holder { let value: Any }
    var failures: [String] = []
    for (what, value, shows) in values {
        guard let value else {
            failures.append("PrintsNoText: no \(what) to print")
            continue
        }
        // By itself, and inside what a log line may hold.
        for (within, value) in [("", value), (" in an array", [value]), (" in an optional", Optional(value) as Any), (" in a dictionary", ["next": value]),
                                (" in a tuple", (1, value)), (" in a struct", Holder(value: value)), (" in a Result", Result<Any, Error>.success(value))] {
            for (how, printed) in everyPrint(of: value) {
                // The bytes of "the ", as a Mirror shows a body.
                if let found = [text, name, "116, 104, 101, 32"].first(where: printed.contains) {
                    failures.append("PrintsNoText: \(what)\(within) shows \(found.debugDescription) in \(how): it needs PrintsNoText, and a `description` without a text or a name")
                } else if within.isEmpty, let missing = shows.first(where: { !printed.contains($0) }) {
                    failures.append("PrintsNoText: \(what) must show \(missing.debugDescription) in \(how), got \(printed.debugDescription)")
                }
            }
        }
    }
    return failures
}

/// `value` as each way to print it shows it.
private func everyPrint(of value: Any) -> [(how: String, printed: String)] {
    var printed = "", debugPrinted = "", dumped = "", mirrored = ""
    print(value, to: &printed)
    debugPrint(value, to: &debugPrinted)
    dump(value, to: &dumped)
    func walk(_ value: Any) {
        for child in Mirror(reflecting: value).children {
            mirrored += "\(child.label ?? "") \(child.value)\n"
            walk(child.value)
        }
    }
    walk(value)
    return [("\"\\(…)\"", "\(value)"), ("String(reflecting:)", String(reflecting: value)), ("print()", printed), ("debugPrint()", debugPrinted),
            ("dump()", dumped), ("a Mirror", mirrored)]
}
