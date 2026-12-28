import Foundation
import OpenWhispererKit

/// Checks for `LoopbackCaller` (no web page may use the local server), `SpeechRequest` (nothing
/// to say is refused before it reaches the voice) and `StopRequest` (a stop always names a text).
func loopbackRequestFailures() -> [String] {
    var failures: [String] = []

    let callers: [(origin: String?, host: String?, trusted: Bool)] = [
        (nil, "localhost:8000", true), (nil, "127.0.0.1:8000", true), (nil, "[::1]:8000", true),
        (nil, "LOCALHOST", true), (nil, nil, true), (nil, "", true),
        // Any page, this Mac's own development servers included: they could make the app speak.
        ("http://localhost:3000", "localhost:8000", false), ("http://127.0.0.1:8000", "127.0.0.1:8000", false),
        ("https://example.com", "localhost:8000", false), ("null", "localhost:8000", false), ("", "localhost:8000", false),
        // A page whose own name was pointed at this Mac.
        (nil, "evil.example:8000", false), (nil, "localhost.evil.example", false),
    ]
    for c in callers where LoopbackCaller.isTrusted(origin: c.origin, host: c.host) != c.trusted {
        failures.append("LoopbackCaller: Origin \(c.origin ?? "none"), Host \(c.host ?? "none") should be \(c.trusted ? "trusted" : "refused")")
    }

    func request(_ body: String) -> SpeechRequest? { SpeechRequest(body: Data(body.utf8)) }
    for nothing in [#"{"input":""}"#, #"{"input":" \n\t"}"#, #"{"text":"wrong key"}"#, #"{"input":7}"#, "not json", "", "[]"]
    where request(nothing) != nil {
        failures.append("SpeechRequest: \(nothing.debugDescription) has no text and should be refused")
    }
    let full = request(#"{"input":"Hi there.","voice":"POCKET:Jane","speed":1.2}"#)
    if full?.input != "Hi there." || full?.voice != "pocket:jane" {
        failures.append("SpeechRequest: text and voice not read (\(String(describing: full)))")
    }
    if request(#"{"input":"Hi.","voice":"nobody"}"#)?.voice != nil {
        failures.append("SpeechRequest: an unknown voice should fall back to the one in Settings")
    }

    // Who speaks. A bad `from` never refuses the text, and never leaves a name.
    if request(#"{"input":"Hi.","voice":"pocket:vera","from":" atlas\n"}"#)?.callerName != "atlas" {
        failures.append("SpeechRequest: `from` is not read as the caller's name, cleaned")
    }
    for bad in ["7", "true", "null", #"["atlas"]"#, #"{"name":"atlas"}"#, #""""#, #"" \n""#, #""\u3164\u200b""#, #""\ud83d\udea8""#, #"":""#] {
        let got = request(#"{"input":"Hi.","voice":"pocket:vera","from":\#(bad)}"#)
        if got?.input != "Hi." || got?.voice != "pocket:vera" || got?.callerName != nil {
            failures.append("SpeechRequest: a `from` of \(bad) should leave the text and the voice as they are, and no name; got \(String(describing: got))")
        }
    }
    if full == nil || full?.callerName != nil {
        failures.append("SpeechRequest: without `from` there is no name")
    }

    // Without an id nothing is stopped: it must never come to mean "everything".
    func stop(_ body: String) -> StopRequest? { StopRequest(body: Data(body.utf8)) }
    for nothing in ["", "{}", "[]", "not json", #""all""#, #"{"id":""}"#, #"{"id":" \n"}"#, #"{"id":null}"#, #"{"id":7}"#,
                    #"{"id":true}"#, #"{"id":["a"]}"#, #"{"ID":"a"}"#, #"["id"]"#]
    where stop(nothing) != nil {
        failures.append("StopRequest: \(nothing.debugDescription) has no id and should be refused")
    }
    if stop(#"{"id":"0F1C-9","all":true}"#)?.id != "0F1C-9" {
        failures.append("StopRequest: the id is not read as it was sent")
    }
    return failures
}
