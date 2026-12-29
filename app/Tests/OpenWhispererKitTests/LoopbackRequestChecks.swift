import Foundation
import OpenWhispererKit

/// Checks for `LoopbackCaller` (no web page may use the local server), `SpeechRequest` (nothing
/// to say is refused before it reaches the voice) and `StopRequest` (a stop always names a text).
func loopbackRequestFailures() -> [String] {
    var failures: [String] = []

    let callers: [(origin: String?, host: String?, trusted: Bool)] = [
        (nil, "localhost:8000", true), (nil, "127.0.0.1:8000", true), (nil, "[::1]:8000", true), (nil, "[::1]", true),
        (nil, "LOCALHOST", true), (nil, nil, true), (nil, "", true),
        // Any page, this Mac's own development servers included: they could make the app speak.
        ("http://localhost:3000", "localhost:8000", false), ("http://127.0.0.1:8000", "127.0.0.1:8000", false),
        ("https://example.com", "localhost:8000", false), ("null", "localhost:8000", false), ("", "localhost:8000", false),
        // A page whose own name was pointed at this Mac.
        (nil, "evil.example:8000", false), (nil, "localhost.evil.example", false), (nil, "[::1].evil.example", false),
        // Other addresses that reach this Mac: a browser sends no `Sec-Fetch-Site` there.
        (nil, "[::]:8000", false), (nil, "[::]", false), (nil, "[2001:db8::1]:8000", false), (nil, "[::ffff:127.0.0.1]:8000", false),
        (nil, "0.0.0.0:8000", false),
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
    /// A request prints no text (`PrintsNoText`), and a check that fails must show it.
    func shown(_ request: SpeechRequest?) -> String {
        request.map { "the text \($0.input.debugDescription), voice \($0.voice ?? "none"), name \($0.callerName ?? "none")" } ?? "nothing"
    }
    for nothing in [#"{"input":""}"#, #"{"input":" \n\t"}"#, #"{"text":"wrong key"}"#, #"{"input":7}"#, "not json", "", "[]"]
    where request(nothing) != nil {
        failures.append("SpeechRequest: \(nothing.debugDescription) has no text and should be refused")
    }
    let full = request(#"{"input":"Hi there.","voice":"POCKET:Jane","speed":1.2}"#)
    if full?.input != "Hi there." || full?.voice != "pocket:jane" {
        failures.append("SpeechRequest: text and voice not read (\(shown(full)))")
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
            failures.append("SpeechRequest: a `from` of \(bad) should leave the text and the voice as they are, and no name; got \(shown(got))")
        }
    }
    // Half a character makes the whole body unreadable to JSONSerialization: a name cut between the
    // two halves of an emoji, as JavaScript cuts, or one that is not UTF-8. The text must not be lost for it.
    let halves: [(from: String, name: String?)] = [
        (#"atlas \ud83d"#, "atlas"), (#"\uDE00 atlas"#, "atlas"), (#"\ud83d\ud83d\ude00atlas"#, "atlas"), (#"\ud83d"#, nil),
        (#"D\u00fcrer \ud83d"#, "Dürer"),
    ]
    for (from, name) in halves {
        let got = request(#"{"input":"Hi \ud83d\ude00.","voice":"pocket:vera","from":"\#(from)"}"#)
        if got?.input != "Hi 😀." || got?.voice != "pocket:vera" || got?.callerName != name {
            failures.append("SpeechRequest: a `from` of \(from) should leave the text whole and the name \(name ?? "none"); got \(shown(got))")
        }
    }
    // Nor does it matter what the text holds, as long as it is whole: an escaped backslash in front of what
    // looks like half an emoji, and the characters a broken one could be replaced with.
    let whole: [(input: String, text: String)] = [
        (#"In JSON \\ud83d is half an emoji."#, #"In JSON \ud83d is half an emoji."#), (#"\\ude00 too"#, #"\ude00 too"#),
        (#"C:\\\ud83d\ude00"#, #"C:\😀"#), (#"\\\\ud83d"#, #"\\ud83d"#), (#"\\ud83d \ud83d\ude00"#, #"\ud83d 😀"#),
        ("The log shows \u{FFFD}.", "The log shows \u{FFFD}."), (#"The log shows \ufffd."#, "The log shows \u{FFFD}."),
        ("\u{E000}\u{E001}", "\u{E000}\u{E001}"), (#"\ue000 \uE001"#, "\u{E000} \u{E001}"),
    ]
    for (input, text) in whole {
        for (from, name) in halves + [(#"\\ud83d\ude00"#, #"\ud83d"#)] {
            let got = request(#"{"input":"\#(input)","from":"\#(from)"}"#)
            if got?.input != text || got?.callerName != name {
                failures.append("SpeechRequest: a `from` of \(from) should leave the text \(input) as it is, and the name \(name ?? "none"); got \(shown(got))")
            }
        }
    }
    func latin1(_ start: String, _ end: String) -> SpeechRequest? { SpeechRequest(body: Data(start.utf8) + [0xE9] + Data(end.utf8)) }
    for text in ["Hi.", "The log shows \u{FFFD}."] {
        let got = latin1(#"{"input":"\#(text)","from":"Andr"#, #""}"#)
        if got?.input != text || got?.callerName != "Andr" {
            failures.append("SpeechRequest: a `from` that is not UTF-8 should leave the text \(text) whole; got \(shown(got))")
        }
    }
    // A text that is damaged itself is refused, as before: it is not read aloud with a hole in it.
    for damaged in [#"{"input":"Hi \ud83d.","from":"atlas"}"#, #"{"input":"Hi \ud83d.","from":"atlas \ud83d"}"#, #"{"input":"\\\ude00"}"#,
                    #"{"input":"Hi.","from":"atlas""#, #"["\ud83d"]"#] where request(damaged) != nil {
        failures.append("SpeechRequest: must still refuse \(damaged)")
    }
    if latin1(#"{"input":"Andr"#, #"","from":"atlas"}"#) != nil {
        failures.append("SpeechRequest: must still refuse a text that is not UTF-8")
    }
    failures += unmendedFailures()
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

/// A body that JSON can't read is mended only when it holds something to mend: for 1 MB the repair takes
/// 250 ms. That look may never change an answer, so what `SpeechRequest` makes of a body is held against
/// the repair without it, on bodies made of whole and of broken pieces. (Tried once with 2.1 million:
/// no difference.)
private func unmendedFailures() -> [String] {
    /// The same bodies in every run.
    struct Dice: RandomNumberGenerator {
        var state: UInt64 = 1
        mutating func next() -> UInt64 {
            state = state &* 6_364_136_223_846_793_005 &+ 1_442_695_040_888_963_407
            return state ^ (state >> 29)
        }
    }
    var dice = Dice()
    func some(_ pieces: [[UInt8]]) -> [UInt8] { (0..<Int.random(in: 0...4, using: &dice)).flatMap { _ in pieces.randomElement(using: &dice) ?? [] } }
    let whole = ["Hi ", "é", "😀", "\u{E000}", "\u{FFFD}", #"\\"#, #"\ud83d\ude00"#, #"\uD83D\uDE00"#, #"\ue001"#, #"\\ud83d"#, "ud"].map { Array($0.utf8) }
    let broken = whole + [#"\ud83d"#, #"\ude00"#, #"\uD83D"#, #"\uDE00"#, #"\ud8"#, #"\u"#, "\n", #"""#, "}"].map { Array($0.utf8) }
        + [[0xE9], [0xED, 0xA0, 0xBD], [0xF0, 0x9F]]
    var failures: [String] = [], mended = 0, refused = 0
    for _ in 0..<3_000 {
        let text = some(Bool.random(using: &dice) ? whole : broken), name = some(broken)
        let pairs = [Array(#""input":"Hi"#.utf8) + text + [0x22], Array(#""from":"a"#.utf8) + name + [0x22]].shuffled(using: &dice)
        let body = Data([0x7B] + pairs[0] + [0x2C] + pairs[1] + (Int.random(in: 0..<8, using: &dice) == 0 ? [] : [0x7D]))
        let got = SpeechRequest(body: body), want = alwaysMended(body)
        if (try? JSONSerialization.jsonObject(with: body)) == nil {
            if want == nil { refused += 1 } else { mended += 1 }
        }
        if got?.input != want?.input || got?.callerName != want?.name {
            failures.append("SpeechRequest: must take \(want.map { "\($0)" } ?? "nothing") from \(String(decoding: body, as: UTF8.self)), as the repair alone does")
        }
    }
    if mended < 300 || refused < 300 { failures.append("SpeechRequest: too few bodies to tell: \(mended) mended, \(refused) refused") }
    return failures
}

/// `SpeechRequest` as it was when every body that JSON can't read was mended (up to 28 Dec 2026).
private func alwaysMended(_ body: Data) -> (input: String, name: String?)? {
    func read(_ body: Data) -> [String: Any]? { (try? JSONSerialization.jsonObject(with: body)) as? [String: Any] }
    func mended(with mark: Unicode.Scalar) -> [String: Any]? {
        var text = String.UnicodeScalarView(), bytes = body.makeIterator(), utf8 = UTF8()
        reading: while true {
            switch utf8.decode(&bytes) {
            case .scalarValue(let scalar): text.append(scalar)
            case .error: text.append(mark)
            case .emptyInput: break reading
            }
        }
        let escape = #/\\\\|\\u[dD][89abAB][0-9a-fA-F]{2}\\u[dD][c-fC-F][0-9a-fA-F]{2}|(?<half>\\u[dD][89a-fA-F][0-9a-fA-F]{2})/#
            .matchingSemantics(.unicodeScalar)
        return read(Data(String(text).replacing(escape) { $0.half == nil ? String($0.0) : String(mark) }.utf8))
    }
    let first = mended(with: "\u{E000}"), second = mended(with: "\u{E001}")
    guard let json = read(body) ?? (first?["input"] as? String == second?["input"] as? String ? first : nil),
          let input = json["input"] as? String, !input.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return nil }
    return (input, SpeakerName.cleaned(json["from"] as? String))
}
