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
/// - The server is reached from the Mac itself only, as `/v1/state` and every other call.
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

    /// What to do when a harmless edit fails here.
    let inOneStep = "Nothing may stand inside a step: a log line goes in front of it or behind it. If only the wording changed, such as a name, write the new one here"

    // MARK: Look again, after the value is stored

    let post = "StateSignal.post()"
    let isMuted = "FileManager.default.fileExists(atPath: Paths.ttsMuted.path)"
    // The last of `stored` and the signal stand together: a condition, a `return` or a delay between them
    // is a signal that is missed or late, and the reader keeps a state that is not true.
    let signals: [(value: String, body: String?, stored: [String])] = [
        ("recording", functionBody(named: "publishDictating", in: dictation), ["Self.dictating.withLock { $0 = now }"]),
        ("dictation and target", functionBody(named: "publishDictation", in: dictation), ["newestDictation.withLock { $0 = dictation }"]),
        // With the bracket that ends the second branch: both branches come here.
        ("muted", functionBody(named: "setRepliesMuted", in: dictation),
         [#""".write(to: Paths.ttsMuted, atomically: true"#, "removeItem(at: Paths.ttsMuted) } repliesMuted = \(isMuted)"]),
        // With who speaks, for the overlay, between the two.
        ("speaking", block(after: "private var queue = ReplyQueue() { didSet", in: player),
         ["mirror.withLock { $0 = now } TTSPlaybackState.shared.setCallerName(now.current?.callerName)"]),
    ]
    for (value, body, stored) in signals {
        guard let body else {
            failures.append("the place where \(value) is stored was not found")
            continue
        }
        if let step = missing(stored.dropLast() + [stored[stored.count - 1] + " " + post], in: body) {
            failures.append("\(value): \(post) must come directly after the value is stored, at once and always "
                + "(\(stored.joined(separator: ", then "))); missing: \(step). \(inOneStep)")
        }
        if count(post, in: body) != 1 { failures.append("\(value): \(post) must be called once, found \(count(post, in: body)) times") }
    }
    // `target` alone sends none: its dictation is not stored yet, and both come in one line.
    if inApp(post) != signals.count {
        failures.append("\(post) belongs in \(signals.count) places, one for each value (dictation and target together); found \(inApp(post))")
    }
    // Nothing leaves setRepliesMuted() between the file and the signal; it ends early only when nothing changes.
    let muting = (functionBody(named: "setRepliesMuted", in: dictation) ?? "").trimmingCharacters(in: .whitespaces)
    if !muting.hasPrefix("guard mute != repliesMuted else { return }") || muting.range(of: #"\breturn\b.*\breturn\b"#, options: .regularExpression) != nil {
        failures.append("setRepliesMuted() must have no return but that of its first guard: to mute and to unmute both end in \(post)")
    }
    // The mute file has one writer, or a change of it would send nothing.
    if inApp("to: Paths.ttsMuted,") != 1 || inApp("removeItem(at: Paths.ttsMuted)") != 1 {
        failures.append("only setRepliesMuted() may write or remove Paths.ttsMuted: it is what tells the stream")
    }
    // That every signal is heard, at once and on the thread that posts it, is tested in the Kit
    // (`stateSignalFailures`). A test can't see a condition that is always true in a test, so the two are held whole.
    for (name, only) in [("post", "NotificationCenter.default.post(name: name, object: nil)"),
                         ("observe", "NotificationCenter.default.addObserver(forName: name, object: nil, queue: nil) { _ in heard() }")]
    where functionBody(named: name, in: signal)?.trimmingCharacters(in: .whitespaces) != only {
        failures.append("StateSignal.\(name)() must do this and nothing else, with no condition and no delay: \(only). "
            + "If only the wording changed, such as a name, write the new one here")
    }

    // MARK: The server hears it

    guard let start = functionBody(named: "start", in: server), let stop = functionBody(named: "stop", in: server),
          let receive = functionBody(named: "receive", in: server),
          let route = functionBody(named: "route", in: server),
          let open = functionBody(named: "openStream", in: server), let tell = functionBody(named: "tellReaders", in: server),
          let send = functionBody(named: "send", in: server), let gone = functionBody(named: "endStreamWhenGone", in: server),
          let end = functionBody(named: "endStream", in: server), let close = functionBody(named: "closeStreams", in: server) else {
        return failures + ["TTSHTTPServer: a function of the stream was not found"]
    }
    // What must stand together is one step: a condition around a statement can't be seen between two steps.
    let steps: [(name: String, body: String, steps: [String])] = [
        // On its own queue, where the state is read: a line can't be older than the state.
        ("start", start, ["tcp.noDelay = true", "NWParameters(tls: nil, tcp: tcp)",
                          // The one line that keeps other computers out: they can write `Host: localhost` themselves.
                          "params.requiredInterfaceType = .loopback let l = try NWListener(using: params, on: port)",
                          "stateObserver = StateSignal.observe { [weak self] in self?.queue.async { self?.tellReaders() } } l.start(queue: queue)"]),
        // `self`, not weak: the manager lets go of the server right after stop().
        ("stop", stop, ["listener?.cancel()", "listener = nil stateObserver.map(StateSignal.forget) stateObserver = nil queue.async { self.closeStreams() }"]),
        // Who asks when the server is gone sees the end at once, and does not wait for `requestTimeout`.
        ("receive", receive, ["[weak self] data, _, isComplete, error in guard let self else { return conn.cancel() }"]),
        ("route", route, [#"case ("GET", "/v1/events"): guard req.events == "1" else { respond(conn, "400 Bad Request""#,
                          "X-OpenWhisperer-Events: 1", "return }", "openStream(on: conn, for: caller, limit: limit)"]),
        // A refusal is never a 200, and is not counted for the Integrations light: no stream ends there. The
        // head and the first line go in one write.
        ("openStream", open, ["switch readers.join(state: state) { case .failure(let refusal): respond(conn, \"503 Service Unavailable\"",
                              "case .success(let (id, line)): limit.cancel() streams[id] = (conn, caller) "
                                  + "Self.integrationCalls.streamOpened(by: caller)",
                              "HTTP/1.1 200 OK", "Content-Type: application/x-ndjson", "Cache-Control: no-store",
                              #"Connection: close\r\n\r\n"#, "send(Data(head.utf8) + line, to: id) endStreamWhenGone(id, conn)"]),
        // The next line is asked for each time one is out, however many read.
        ("send", send, ["guard error == nil else { return self.endStream(id) } "
                            + "if let next = self.readers.sent(id, state: self.state) { self.send(next, to: id) }"]),
        ("endStreamWhenGone", gone, ["conn.receive(",
                                     "guard isComplete || error != nil else { return self.endStreamWhenGone(id, conn) } self.endStream(id)"]),
        // The connection ends whoever read there, a known program or not.
        ("endStream", end, ["readers.leave(id)", "= streams.removeValue(forKey: id) else { return } conn.cancel()"]),
    ]
    for (name, body, steps) in steps {
        if let step = missing(steps, in: body) {
            failures.append("TTSHTTPServer.\(name)() must do, in this order: \(steps.joined(separator: " … ")); missing: \(step). "
                + inOneStep)
        }
    }
    // One loop each and nothing in front of it, such as a count of readers that lets one go unheard.
    for (name, body, loop) in [("tellReaders", tell, "for (id, line) in readers.changed(state: state) { send(line, to: id) }"),
                               ("closeStreams", close, "for id in readers.stop() { endStream(id) }")]
    where body.trimmingCharacters(in: .whitespaces) != loop {
        failures.append("TTSHTTPServer.\(name)() must do this and nothing else: \(loop)")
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

    return failures + readmeContractFailures()
}

/// README.md tells the authors of other programs what `/v1/state`, `/v1/events` and `from` do, and they
/// build on it. A reader that does not know the rules, the third above all, goes deaf and nothing says so.
private func readmeContractFailures() -> [String] {
    let readme = (try? String(contentsOf: Hook.repoRoot.appendingPathComponent("README.md"), encoding: .utf8)) ?? ""
    let lines = readme.components(separatedBy: "\n")
    var failures: [String] = []
    for text in [
        "`GET /v1/events`", "X-OpenWhisperer-Events: 1", "\(StateReaders.limit) connections",
        "the server refuses every GET that carries a `Sec-Fetch-Site` header, with 403.", "`403` for a web browser, as above.",
    ] where !readme.contains(text) {
        failures.append("README.md must tell other programs of the stream: \(text) is missing")
    }
    // The design's, word for word.
    let rules = """
        Rules for a reader:

        1. Only the last line counts. Look at the time in `dictation`, in every line.
        2. Ignore keys you do not know, and skip a line without `app`: it is something newer.
        3. No line for a minute: connect again. The connection ended: wait a second, read `tts_port`, connect.
        4. Anything but 200: ask `/v1/state` as before, and try the stream again in a minute.
        5. `recording:true` alone can be a shortcut (Ctrl+C with Ctrl as the key). Wait 0.2 s before showing it.
        6. When the answer of another call contradicts the last line (hcGUI asks `/v1/state` before each `play`), connect again.
        """
    for rule in rules.components(separatedBy: "\n") where !rule.isEmpty && !lines.contains(rule) {
        failures.append("README.md must have the rule for a reader of the stream, on a line of its own: \(rule)")
    }

    // The samples hold the keys the app answers with, no more and no fewer.
    func keys(_ json: Any?) -> [String] { (json as? [String: Any])?.keys.sorted() ?? [] }
    func object(_ json: String) -> [String: Any]? { (try? JSONSerialization.jsonObject(with: Data(json.utf8))) as? [String: Any] }
    /// The first JSON object in the first line that begins with `start`.
    func sample(in start: String) -> [String: Any]? {
        guard let line = lines.first(where: { $0.hasPrefix(start) }),
              let found = line.range(of: "\\{[^`]*\\}", options: .regularExpression) else { return nil }
        return object(String(line[found]))
    }
    let state = StateReport(version: nil, recording: false, speaking: false, muted: false, autoSubmit: false, handsFree: false, storedFocus: nil,
                            dictation: .init(writtenAt: Date(), enter: true), target: nil)
    let answered = object(String(decoding: state.json, as: UTF8.self))
    for (what, want, got) in [
        ("the answer of /v1/state", answered, sample(in: "- `GET /v1/state` → ")),
        ("the first line of /v1/events", answered, sample(in: "{\"app\"")),
        ("`dictation`", answered?["dictation"], sample(in: "  - `dictation`:")),
    ] as [(String, Any?, [String: Any]?)] where keys(want).isEmpty || keys(want) != keys(got) {
        failures.append("README.md: the sample of \(what) must have the keys \(keys(want)), found \(keys(got))")
    }

    let from = lines.first { $0.hasPrefix("  - `from` is optional:") } ?? ""
    if !from.contains("the name of who speaks, \(SpeakerName.maxLength) characters at most.") {
        failures.append("README.md must say of `from` that it is optional, and how long a name is at most (\(SpeakerName.maxLength) characters)")
    }
    return failures
}
