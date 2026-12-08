import Foundation

/// The embedded server's 10 s timeout covers the request's arrival, never its answer.
///
/// `TTSHTTPServer.accept` drops a connection that has not sent a whole request within
/// `requestTimeout`, so `while :; do nc localhost 8000 & done` can't hold sockets open. Through
/// 2.1.0 that timer cancelled the connection unconditionally, so `/v1/audio/speech` — which
/// answers only after the whole text is synthesized, a stock voice download included (up to
/// 60 s) — was cut at 10 s and curl got an empty reply. The timer is now a `DispatchWorkItem`
/// that `receive` cancels once the request parses, before routing it.
///
/// The app target is not unit-testable here (no XCTest), so the source itself is checked, with
/// comments stripped so a comment can never stand in for the code.
func ttsServerTimeoutFailures() -> [String] {
    let path = Hook.repoRoot.appendingPathComponent("app/Sources/OpenWhisperer/TTSHTTPServer.swift")
    guard let text = try? String(contentsOf: path, encoding: .utf8) else {
        return ["TTSHTTPServer.swift could not be read at \(path.path)"]
    }
    let code = swiftCodeOnly(text)
    var failures: [String] = []

    if let accept = functionBody(named: "accept", in: code) {
        // The old shape: a trailing closure nothing can cancel.
        if accept.range(of: #"asyncAfter\([^\n]*\)[ \t]*\{"#, options: .regularExpression) != nil {
            failures.append("TTSHTTPServer.accept(): the request timeout must be a cancellable work item (asyncAfter(…, execute: deadline)), not a trailing closure")
        }
        if accept.range(of: #"asyncAfter\([^\n]*execute:\s*deadline\s*\)"#, options: .regularExpression) == nil {
            failures.append("TTSHTTPServer.accept() must schedule the request timeout as `asyncAfter(…, execute: deadline)`")
        }
        // The work item must still drop the connection: an empty block would pass the checks
        // above and silently remove the guard against connections that never send a request.
        if accept.range(of: #"DispatchWorkItem\s*\{[^}]*conn\??\.cancel\(\)"#, options: .regularExpression) == nil {
            failures.append("TTSHTTPServer.accept(): the timeout work item must cancel the connection (conn?.cancel())")
        }
        if !accept.contains("deadline: deadline") {
            failures.append("TTSHTTPServer.accept() must hand the timeout to receive(…, deadline: deadline)")
        }
    } else {
        failures.append("TTSHTTPServer.swift: func accept() not found")
    }

    if let receive = functionBody(named: "receive", in: code) {
        if let parsed = receive.range(of: "Self.parse("),
           let routed = receive.range(of: "route(", range: parsed.upperBound..<receive.endIndex) {
            if !receive[parsed.upperBound..<routed.lowerBound].contains("Self.answerTimeout") {
                failures.append("TTSHTTPServer.receive() must bound the answer with Self.answerTimeout once the request parses: a client that never reads would hold the connection until quit")
            }
            if !receive[parsed.upperBound..<routed.lowerBound].contains("deadline.cancel()") {
                failures.append("TTSHTTPServer.receive() must call deadline.cancel() once the request parses, before route(): otherwise a slow /v1/audio/speech answer is cut at 10 s")
            }
        } else {
            failures.append("TTSHTTPServer.receive() must parse the request and then route() it")
        }
    } else {
        failures.append("TTSHTTPServer.swift: func receive() not found")
    }

    return failures
}
