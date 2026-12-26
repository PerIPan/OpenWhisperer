import Foundation

/// A voice server that fails after it has started must not stay "Running".
///
/// Through 2.1.2 only the first result of a start was reported; a later failure was logged and
/// nothing else, so every `speak` failed while Settings and the menubar showed nothing wrong. macOS
/// can't be made to end a listener on request, so the source is checked, comments stripped.
func serverDeathFailures() -> [String] {
    func code(_ file: String) -> String {
        let url = Hook.repoRoot.appendingPathComponent("app/Sources/OpenWhisperer/\(file)")
        return (try? String(contentsOf: url, encoding: .utf8)).map(swiftCodeOnly) ?? ""
    }
    func missing(_ steps: [String], in body: String) -> String? {
        var from = body.startIndex
        for step in steps {
            guard let found = body.range(of: step, range: from..<body.endIndex) else { return step }
            from = found.upperBound
        }
        return nil
    }
    let manager = code("ServerManager.swift")
    guard let start = functionBody(named: "start", in: code("TTSHTTPServer.swift")),
          let startAll = functionBody(named: "startAll", in: manager), let died = functionBody(named: "serverDied", in: manager) else {
        return ["TTSHTTPServer.start(), ServerManager.startAll() or ServerManager.serverDied() not found"]
    }
    var failures: [String] = []
    if let step = missing(["case .failed(let err):", "guard !reported else { return died(err) }", "bound(.failure(err))"], in: start) {
        failures.append("TTSHTTPServer.start() must report a failure after the start through died(): missing \(step)")
    }
    // The generation: a server the user stopped must not turn the status into an error.
    if let step = missing(["died: {", "DispatchQueue.main.async", "generation == self.startGeneration", "self.serverDied("], in: startAll) {
        failures.append("ServerManager.startAll() must hear of a server that died, on the main thread and only of its own: missing \(step)")
    }
    // Without `httpServer = nil` Try Again and Start Server do nothing.
    for step in ["httpServer?.stop()", "httpServer = nil", "listenerReady = false", "lastError = VoiceServerStatus.runFailure(", "status = .error"]
    where !died.contains(step) {
        failures.append("ServerManager.serverDied() must have \(step)")
    }
    return failures
}
