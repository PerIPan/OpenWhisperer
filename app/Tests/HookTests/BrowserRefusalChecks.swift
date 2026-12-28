import Foundation

/// Every request passes `LoopbackCaller.isTrusted` before anything is answered, so no GET, not one
/// added later, is answered to a web browser.
///
/// The rule is the Kit's and tested there, and so is how a request is read from its bytes
/// (`HTTPRequest`, `httpRequestFailures`); this holds the server to both. A page opened from the
/// server's own address sends no `Origin` with a GET, so through 2.2.1 it could read `/v1/state`.
/// The app target can't be tested here, so the source is checked, comments stripped.
func browserRefusalFailures() -> [String] {
    let sources = Hook.repoRoot.appendingPathComponent("app/Sources/OpenWhisperer")
    var code: [String: String] = [:]
    let files = FileManager.default.enumerator(at: sources, includingPropertiesForKeys: nil)
    while let url = files?.nextObject() as? URL {
        guard url.pathExtension == "swift", let source = try? String(contentsOf: url, encoding: .utf8) else { continue }
        code[url.lastPathComponent] = oneSpaced(swiftCodeOnly(source))
    }
    func count(_ text: String, in code: String) -> Int { code.components(separatedBy: text).count - 1 }

    let server = code["TTSHTTPServer.swift"] ?? ""
    guard let receive = functionBody(named: "receive", in: server), let route = functionBody(named: "route", in: server) else {
        return ["TTSHTTPServer.receive() or route() not found"]
    }
    var failures: [String] = []

    // The Kit reads the request, from every byte that came, and route() gets what it read.
    let read = "if let req = HTTPRequest.parse(buf) { "
    if !receive.contains(read) || count("HTTPRequest", in: server) != 2 || !server.contains("_ req: HTTPRequest,") {
        failures.append("TTSHTTPServer must read a request in receive(), once and from all its bytes, with \(read)…, and hand it to route(): "
            + "the Kit's tests hold that no header is missed (httpRequestFailures), and nothing would hold a second way. If only the name `req` changed, write the new one here")
    }

    // The refusal is the first thing route() does, with all four values, no path let off, and it ends there.
    let refusal = "guard LoopbackCaller.isTrusted(method: req.method, origin: req.origin, host: req.host, fetchSite: req.fetchSite) else { "
        + #"respond(conn, "403 Forbidden","#
    let body = route.trimmingCharacters(in: .whitespaces)
    if !body.hasPrefix(refusal) {
        failures.append("TTSHTTPServer.route() must begin with: \(refusal)")
    } else if body.dropFirst(refusal.count).range(of: #"^[^{}]*(\{[^{}]*\}[^{}]*)*\breturn \}"#, options: .regularExpression) == nil {
        failures.append("TTSHTTPServer.route() must return once it has refused a request")
    }

    // Nothing is answered beside route(): what is asked for is looked at there and nowhere else.
    for asked in [#""GET""#, "req.method", "req.path"] where count(asked, in: server) != count(asked, in: route) {
        failures.append("TTSHTTPServer uses \(asked) outside route(), where no request has passed the refusal yet")
    }
    if count(#"case ("GET", "#, in: route) < 3 {
        failures.append("TTSHTTPServer.route() must answer each GET in a case (\"GET\", …) of its own: fewer than 3 found")
    }
    // One server in the app.
    let listeners = code.values.reduce(0) { $0 + count("NWListener(", in: $1) }
    if listeners != 1 || count("NWListener(", in: server) != 1 {
        failures.append("the app must open one NWListener, TTSHTTPServer's; found \(listeners): another one would answer without the refusal")
    }
    return failures
}

/// `code` with each run of spaces and line breaks as one space, so that where a line ends does not matter.
func oneSpaced(_ code: String) -> String {
    code.replacingOccurrences(of: #"\s+"#, with: " ", options: .regularExpression)
}
