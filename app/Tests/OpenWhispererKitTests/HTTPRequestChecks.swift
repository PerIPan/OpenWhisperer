import Foundation
import OpenWhispererKit

/// Checks for `HTTPRequest`: a request is read from its raw bytes, and each header is found wherever it
/// stands. One that is missed lets a web page in: `LoopbackCaller` refuses it for `Origin` or
/// `Sec-Fetch-Site`, which a browser sends behind a dozen others.
func httpRequestFailures() -> [String] {
    var failures: [String] = []
    func check(_ ok: Bool, _ what: String) { if !ok { failures.append("HTTPRequest: \(what)") } }
    func parse(_ text: String) -> HTTPRequest? { HTTPRequest.parse(Data(text.utf8)) }
    /// A request with these header lines and no body.
    func with(_ lines: String...) -> HTTPRequest? { parse((["GET /v1/state HTTP/1.1"] + lines).map { $0 + "\r\n" }.joined() + "\r\n") }

    // A page's POST with everything it can carry, what decides last. No header may be missed for the number
    // of lines before it, their length, or a line of another shape.
    let body = #"{"input":"Hi.\r\n\r\nOrigin: none"}"#
    let page = """
        POST /v1/audio/play?x=1 HTTP/1.1
        Host: localhost:8000
        Connection: keep-alive
        Content-Length: \(body.utf8.count)
        sec-ch-ua-platform: "macOS"
        User-Agent: Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/537.36 (KHTML, like Gecko)
        sec-ch-ua: "Chromium";v="156"
        Content-Type: text/plain;charset=UTF-8
        sec-ch-ua-mobile: ?0
        Accept: */*
        X-No-Space:1
        X-Empty:
        a line without a colon
        Cookie: \(String(repeating: "session=0123456789; ", count: 400))
        \((1...200).map { "X-Filler-\($0): \($0)" }.joined(separator: "\n"))
        X-OpenWhisperer-Events: 1
        Referer: http://localhost:3000/
        Sec-Fetch-Site: same-site
        Origin: http://localhost:3000
        """.replacingOccurrences(of: "\n", with: "\r\n") + "\r\n\r\n" + body
    let got = parse(page)
    check(got?.method == "POST" && got?.path == "/v1/audio/play?x=1", "the first line is not read (\(got?.method ?? "nil") \(got?.path ?? "nil"))")
    check(got?.body == Data(body.utf8), "the body is not handed on as it came")
    for (name, value, want) in [("Origin", got?.origin, "http://localhost:3000"), ("Sec-Fetch-Site", got?.fetchSite, "same-site"),
                                ("Host", got?.host, "localhost:8000"), ("X-OpenWhisperer-Events", got?.events, "1"),
                                ("User-Agent", got?.userAgent, "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/537.36 (KHTML, like Gecko)")]
    where value != want {
        failures.append("HTTPRequest: \(name) must be found behind any number of other lines, however long; got \(value ?? "nil")")
    }

    // A browser writes `Origin`, HTTP/2 tools write `origin`: the case of a name says nothing. The value stays as it came.
    for spell in [{ $0 }, { $0.lowercased() }, { $0.uppercased() }] as [(String) -> String] {
        let got = with(spell("Host") + ": LocalHost:8000", spell("Origin") + ": NULL", spell("Sec-Fetch-Site") + ": None",
                       spell("User-Agent") + ": hcGUI/1.4.0", spell("X-OpenWhisperer-Events") + ": 1")
        check(got?.host == "LocalHost:8000" && got?.origin == "NULL" && got?.fetchSite == "None" && got?.userAgent == "hcGUI/1.4.0" && got?.events == "1",
              "a header is not found when it is written \(spell("Sec-Fetch-Site")), or its value is changed")
    }
    // An empty header is still a browser's. "null" is what a page in a sandboxed frame sends.
    for (line, value) in [("Origin:", ""), ("Origin: ", ""), ("Origin:null", "null"), ("Origin: \t http://a:1/b:c \t", "http://a:1/b:c")]
    where with(line)?.origin != value {
        failures.append("HTTPRequest: \(line.debugDescription) must give the origin \(value.debugDescription), got \(with(line)?.origin ?? "nil")")
    }
    check(with("Host: [::1]:8000")?.host == "[::1]:8000", "the value of a header ends at a colon in it")

    // Not there means nil, never a value that somebody did not send.
    let bare = with("X-Origin: a", "Origins: a", "Not-Host: a", "Referer: Origin: a")
    check(bare != nil && bare?.origin == nil && bare?.host == nil && bare?.fetchSite == nil && bare?.userAgent == nil && bare?.events == nil && bare?.body == Data(),
          "a header that was not sent must be nil, and a body that was not announced empty")
    check(parse("GET /Origin: HTTP/1.1\r\n\r\n")?.origin == nil, "the first line is no header")
    // The first of two counts: a second one must not take the place of the browser's.
    let twice = with("Host: evil.example", "Host: localhost", "Origin: http://evil.example", "origin: ")
    check(twice?.host == "evil.example" && twice?.origin == "http://evil.example", "the first of two lines with the same name counts")

    // Nothing is read before all of it is here: not from half the headers, where `Origin` may still come,
    // nor from half a body.
    let whole = Data("POST /mcp HTTP/1.1\r\nHost: localhost\r\nContent-Length: 6\r\nOrigin: null\r\n\r\n{\"é\"}".utf8)
    for length in 0..<whole.count where HTTPRequest.parse(whole.prefix(length)) != nil {
        failures.append("HTTPRequest: \(length) of \(whole.count) bytes are not a whole request yet")
    }
    // What comes after the body is not part of it, and bytes that do not begin at 0 are read the same.
    for bytes in [whole, whole + Data("GET / HTTP/1.1\r\n\r\n".utf8), (Data("xyz".utf8) + whole).dropFirst(3)] {
        let got = HTTPRequest.parse(bytes)
        check(got?.path == "/mcp" && got?.origin == "null" && got?.body == Data("{\"é\"}".utf8), "a whole request must be read whole, and no further (\(bytes.count) bytes)")
    }
    // A length below zero ended the app (`subdata`).
    for bad in ["POST /mcp HTTP/1.1\r\nContent-Length: -1\r\n\r\n", "GET\r\n\r\n", "\r\n\r\n", ""] where parse(bad) != nil {
        failures.append("HTTPRequest: \(bad.debugDescription) is no request")
    }
    check(HTTPRequest.parse(Data("GET / HTTP/1.1\r\nX: ".utf8) + [0xFF] + Data("\r\n\r\n".utf8)) == nil, "headers that are not UTF-8 are no request")
    return failures
}
