import Foundation

/// Every request passes `LoopbackCaller.isTrusted` before anything is answered, so no GET, not one
/// added later, is answered to a web browser.
///
/// The rule is the Kit's and tested there; this holds the server to it. A page opened from the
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
    guard let parse = functionBody(named: "parse", in: server), let route = functionBody(named: "route", in: server) else {
        return ["TTSHTTPServer.parse() or route() not found"]
    }
    var failures: [String] = []

    // The headers as they came: read anywhere else, changed, or not at all, the rule would decide on nothing.
    let headers = #"origin: headerValue("origin:"), host: headerValue("host:"), fetchSite: headerValue("sec-fetch-site:"),"#
    if !parse.contains(headers) {
        failures.append("TTSHTTPServer.parse() must have \(headers)")
    }
    // How a header is found. A browser writes `Origin`, the names above are lowercase: a search that minds
    // the case finds none, and lets every page in. So does one that takes "null" for no header.
    let found = "func headerValue(_ name: String) -> String? { lines.dropFirst().first { $0.lowercased().hasPrefix(name) } "
        + ".map { String($0.dropFirst(name.count)).trimmingCharacters(in: .whitespaces) } }"
    if !parse.contains(found) || !parse.contains(#"let lines = header.components(separatedBy: "\r\n")"#) {
        failures.append("TTSHTTPServer.parse() must find a header in the request's lines, whatever its case, and hand on its value as it came: \(found)")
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
