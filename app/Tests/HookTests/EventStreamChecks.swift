import Foundation
import OpenWhispererKit

/// `GET /v1/events`: the same as `GET /v1/state`, as a line, at each change.
///
/// Who is sent which line is `StateReaders` (Kit, tested there). This holds the app to the rest:
///
/// - Every value says "look again" **after** it is stored. A signal before it can make the server read
///   the old value, and nothing tells it to look again: the reader keeps a state that is not true.
/// - While nothing changes, nothing runs for a reader: no timer.
/// - Only this call has no time limit, only for a reader that was taken.
/// - A stream ends in one place, and a server that stops ends them all.
///
/// In which order `state()` reads is held by `newestDictationFailures`. The app target can't be tested
/// here, so the source is checked, comments stripped.
func eventStreamFailures() -> [String] {
    let sources = Hook.repoRoot.appendingPathComponent("app/Sources")
    let code = Dictionary(swiftFiles(in: sources).map { ($0.name, oneSpaced($0.code)) }) { first, _ in first }
    let server = code["TTSHTTPServer.swift"] ?? "", signal = code["StateSignal.swift"] ?? ""
    let dictation = code["DictationManager.swift"] ?? "", player = code["TTSPlaybackController.swift"] ?? ""
    var failures: [String] = []
    func count(_ text: String, in code: String) -> Int { code.components(separatedBy: text).count - 1 }
    func inApp(_ text: String) -> Int { code.values.reduce(0) { $0 + count(text, in: $1) } }
    /// The first of `steps` that is not there, or not after the ones before it.
    func missing(_ steps: [String], in body: String) -> String? {
        var from = body.startIndex
        for step in steps {
            guard let found = body.range(of: step, range: from..<body.endIndex) else { return step }
            from = found.upperBound
        }
        return nil
    }

    // MARK: Look again, after the value is stored

    let post = "StateSignal.post()"
    let isMuted = "FileManager.default.fileExists(atPath: Paths.ttsMuted.path)"
    let signals: [(value: String, body: String?, stored: [String])] = [
        ("recording", functionBody(named: "publishDictating", in: dictation), ["Self.dictating.withLock { $0 = now }"]),
        ("dictation and target", functionBody(named: "publishDictation", in: dictation), ["newestDictation.withLock { $0 = dictation }"]),
        ("muted", functionBody(named: "setRepliesMuted", in: dictation),
         [#""".write(to: Paths.ttsMuted, atomically: true"#, "removeItem(at: Paths.ttsMuted)", "repliesMuted = \(isMuted)"]),
        ("speaking", block(after: "private var queue = ReplyQueue() { didSet", in: player), ["mirror.withLock { $0 = now }"]),
    ]
    for (value, body, stored) in signals {
        guard let body else {
            failures.append("the place where \(value) is stored was not found")
            continue
        }
        if let step = missing(stored + [post], in: body) {
            failures.append("\(value): \(post) must come after the value is stored (\(stored.joined(separator: ", then "))); missing: \(step)")
        }
        if count(post, in: body) != 1 { failures.append("\(value): \(post) must be called once, found \(count(post, in: body)) times") }
        // A signal that goes out in a later step, or only sometimes, is one that can be missed.
        let last = body.range(of: post).map { body[..<$0.lowerBound] } ?? ""
        if last.hasSuffix("async { ") || last.range(of: #"\bif [^{}]*\{ $"#, options: .regularExpression) != nil {
            failures.append("\(value): \(post) must be called at once and always")
        }
    }
    // `target` alone sends none: its dictation is not stored yet, and both come in one line.
    if inApp(post) != signals.count {
        failures.append("\(post) belongs in \(signals.count) places, one for each value (dictation and target together); found \(inApp(post))")
    }
    // The mute file has one writer, or a change of it would send nothing.
    if inApp("to: Paths.ttsMuted,") != 1 || inApp("removeItem(at: Paths.ttsMuted)") != 1 {
        failures.append("only setRepliesMuted() may write or remove Paths.ttsMuted: it is what tells the stream")
    }
    if !signal.contains("NotificationCenter.default.post(name: name, object: nil)") || !signal.contains("object: nil, queue: nil)") {
        failures.append("StateSignal must carry no value and be heard on the thread that posts it")
    }

    // MARK: The server hears it

    guard let start = functionBody(named: "start", in: server), let stop = functionBody(named: "stop", in: server),
          let route = functionBody(named: "route", in: server), let parse = functionBody(named: "parse", in: server),
          let open = functionBody(named: "openStream", in: server), let tell = functionBody(named: "tellReaders", in: server),
          let send = functionBody(named: "send", in: server), let gone = functionBody(named: "endStreamWhenGone", in: server),
          let end = functionBody(named: "endStream", in: server), let close = functionBody(named: "closeStreams", in: server) else {
        return failures + ["TTSHTTPServer: a function of the stream was not found"]
    }
    let steps: [(name: String, body: String, steps: [String])] = [
        // On its own queue, where the state is read: a line can't be older than the state.
        ("start", start, ["tcp.noDelay = true", "NWParameters(tls: nil, tcp: tcp)",
                          "StateSignal.observe { [weak self] in self?.queue.async { self?.tellReaders() } }", "l.start(queue: queue)"]),
        ("tellReaders", tell, ["for (id, line) in readers.changed(state: state) { send(line, to: id) }"]),
        // `self`, not weak: the manager lets go of the server right after stop().
        ("stop", stop, ["listener?.cancel()", "StateSignal.forget", "queue.async { self.closeStreams() }"]),
        ("closeStreams", close, ["for id in readers.stop() { endStream(id) }"]),
        ("route", route, [#"case ("GET", "/v1/events"): guard req.events == "1" else { respond(conn, "400 Bad Request""#,
                          "X-OpenWhisperer-Events: 1", "return }", "openStream(on: conn, for: caller, limit: limit)"]),
        ("parse", parse, [#"events: headerValue("x-openwhisperer-events:")"#]),
        // A refusal is never a 200. The head and the first line go in one write.
        ("openStream", open, ["switch readers.join(state: state) { case .failure(let refusal): respond(conn, \"503 Service Unavailable\"",
                              "case .success(let (id, line)):", "limit.cancel()", "streams[id] = (conn, caller)", "HTTP/1.1 200 OK",
                              "Content-Type: application/x-ndjson", "Cache-Control: no-store", #"Connection: close\r\n\r\n"#,
                              "send(Data(head.utf8) + line, to: id)", "endStreamWhenGone(id, conn)"]),
        ("send", send, ["guard error == nil else { return self.endStream(id) }",
                        "if let next = self.readers.sent(id, state: self.state) { self.send(next, to: id) }"]),
        ("endStreamWhenGone", gone, ["conn.receive(", "guard isComplete || error != nil else { return self.endStreamWhenGone(id, conn) }",
                                     "self.endStream(id)"]),
        ("endStream", end, ["readers.leave(id)", "streams.removeValue(forKey: id)", "conn.cancel()"]),
    ]
    for (name, body, steps) in steps {
        if let step = missing(steps, in: body) {
            failures.append("TTSHTTPServer.\(name)() must do, in this order: \(steps.joined(separator: " … ")); missing: \(step)")
        }
    }
    if open.lowercased().contains("content-length") {
        failures.append("the stream has no length: it ends with its connection")
    }

    // One place for each: who reads, which connection is kept, how it ends.
    for (text, body, name) in [("readers.join(", open, "openStream"), ("streams[id] = ", open, "openStream"),
                               ("streams.removeValue(", end, "endStream"), ("readers.leave(", end, "endStream"),
                               ("readers.stop()", close, "closeStreams"), ("limit.cancel()", open, "openStream")]
    where count(text, in: server) != 1 || !body.contains(text) {
        failures.append("TTSHTTPServer must have \(text) once, in \(name)()")
    }

    // MARK: Nothing runs while nothing changes

    let timers = #"\b(Timer|asyncAfter|DispatchSource\w*|DispatchWorkItem\(|Task|sleep|usleep|schedule\w*|repeating|TimelineView)\b"#
    let stream = [open.replacingOccurrences(of: "limit.cancel()", with: ""), tell, send, gone, end, close, signal, code["StateReaders.swift"] ?? "Timer"]
    for body in stream {
        if let found = body.range(of: timers, options: .regularExpression) {
            failures.append("the stream must have no timer and no task of its own, found \(body[found]): while nothing changes, the app does nothing for a reader")
        }
    }
    // The two limits on a request, and no clock beside them.
    if count("asyncAfter(", in: server) != 2 || server.range(of: #"\b(Timer|DispatchSource\w*|sleep|usleep)\b"#, options: .regularExpression) != nil {
        failures.append("TTSHTTPServer must run no clock but its two limits (requestTimeout, answerTimeout)")
    }

    // MARK: The README

    let readme = (try? String(contentsOf: Hook.repoRoot.appendingPathComponent("README.md"), encoding: .utf8)) ?? ""
    for text in ["`GET /v1/events`", "X-OpenWhisperer-Events: 1", "\(StateReaders.limit) connections"] where !readme.contains(text) {
        failures.append("README.md must tell other programs of the stream: \(text) is missing")
    }
    return failures
}
