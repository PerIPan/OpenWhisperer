import Foundation

/// `POST /v1/audio/speech` makes one WAV at a time, and stops when its client has left.
///
/// Through 2.1.2 every request started a run of its own: 16 at once took 11 s each against a limit
/// of 5, and three runs killed by that limit pause the voice for every agent (measured, 24 Dec
/// 2026). The order and the cap are `ReplyQueue`'s (Kit, tested there); this holds the server to
/// it. The app target can't be tested here, so the source is checked, comments stripped.
func wavQueueFailures() -> [String] {
    let file = Hook.repoRoot.appendingPathComponent("app/Sources/OpenWhisperer/TTSHTTPServer.swift")
    guard let text = try? String(contentsOf: file, encoding: .utf8) else { return ["\(file.path) not readable"] }
    let code = swiftCodeOnly(text)
    var failures: [String] = []
    if code.components(separatedBy: "tts.synthesize(").count != 2 {
        failures.append("TTSHTTPServer must call tts.synthesize( in one place, startNextWav(): any other is a run beside the queue")
    }
    let steps: [(name: String, steps: [String])] = [
        ("makeWav", ["guard let id = wavs.add(", "503 Service Unavailable", "wavClients[id] = conn", "dropWavWhenGone(id, conn)",
                     "if wavs.current == nil { startNextWav() }"]),
        ("startNextWav", ["guard let item = wavs.next() else { return }", "wavRun = Task", "tts.synthesize(", "queue.async", "wavEnded("]),
        // By id: a dropped WAV has already made room, and its late end must not start another run.
        ("wavEnded", ["guard wavs.current?.id == id", "startNextWav()"]),
        // A client that left is taken out whether its text waits or runs; only its own run is stopped.
        ("dropWavWhenGone", ["conn.receive(", "guard isComplete || error != nil else", "wavClients[id] = nil",
                             "guard self.wavs.remove(id: id) == .current else { return }", "self.wavRun?.cancel()", "self.startNextWav()"]),
    ]
    for (name, steps) in steps {
        guard let body = functionBody(named: name, in: code) else {
            failures.append("TTSHTTPServer.\(name)() not found")
            continue
        }
        var from = body.startIndex
        for step in steps {
            guard let found = body.range(of: step, range: from..<body.endIndex) else {
                failures.append("TTSHTTPServer.\(name)() must do, in this order: \(steps.joined(separator: ", ")); missing: \(step)")
                break
            }
            from = found.upperBound
        }
    }
    return failures
}
