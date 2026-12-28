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
    // Each with no `Sec-Fetch-Site`, as curl, hcGUI and the agents' clients call, and with every value
    // a browser gives it: a page from another address, from the server's own, from another port of this
    // Mac, and an address typed by hand. Empty or unknown is still a browser's header.
    let fetchSites: [String?] = [nil, "cross-site", "same-origin", "same-site", "none", "", "same-origin, none", "later-value"]
    for c in callers {
        for site in fetchSites {
            for method in ["GET", "HEAD", "POST"] {
                // Only a POST is let through with the header: a page's POST has an `Origin`, refused above.
                let trusted = c.trusted && (site == nil || method == "POST")
                if LoopbackCaller.isTrusted(method: method, origin: c.origin, host: c.host, fetchSite: site) != trusted {
                    failures.append("LoopbackCaller: \(method), Origin \(c.origin ?? "none"), Host \(c.host ?? "none"), "
                                    + "Sec-Fetch-Site \(site.map { "\"\($0)\"" } ?? "not sent") should be \(trusted ? "trusted" : "refused")")
                }
            }
        }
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
