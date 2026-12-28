import Foundation
import Network
import OpenWhispererKit

/// Tiny embedded HTTP/1.1 server (Network.framework, zero deps) ported from the former Python
/// TTS server for the bash hook. Loopback-only. Serves exactly what the hook, the health
/// checks and other programs on this Mac need:
///   GET  /v1/models        -> 200 minimal models JSON
///   GET  /v1/state         -> 200 what the app is doing now (`StateReport`)
///   GET  /v1/events        -> 200 the same as a line, at once and again at each change, until the
///                             connection ends (`StateReaders`) | 400 without `X-OpenWhisperer-Events: 1`
///                             | 503 with too many reading
///   POST /v1/audio/speech  -> 200 WAV (Pocket TTS) | 400 without text | 500 when Pocket can't say it
///                             | 503 with too many waiting; one is made at a time
///   POST /v1/audio/play    -> 202 {"status":"accepted","id":…}; plays sentence-by-sentence via the
///                             in-app player (200 {"status":"muted"|"not_spoken"} when nothing will play)
///   POST /v1/audio/stop    -> 200 {"status":"stopped"|"not_playing"}; stops the one text with that id
///                             | 400 without an id
///   POST /mcp              -> MCP (Streamable HTTP) JSON-RPC; exposes the `speak` tool to agents
///
/// A request from a web browser is answered 403, whatever it asks for (`LoopbackCaller`).
///
/// One request per connection (`Connection: close`), which is all `curl` (the hook) needs.
///
/// Sendable by hand: what changes is used on `queue` only, and `listener` by who starts and stops it.
final class TTSHTTPServer: @unchecked Sendable {
    private let port: NWEndpoint.Port
    private let tts: TTSEngines
    private let playback: TTSPlaybackController
    private let queue = DispatchQueue(label: "tts.http.server")
    private var listener: NWListener?

    /// When each known integration last called, for Settings → Agents. Kept when the server starts
    /// again; nobody reads it in `--serve-tts`.
    static let integrationCalls = IntegrationCalls()

    init(port: UInt16, tts: TTSEngines, playback: TTSPlaybackController) {
        self.port = NWEndpoint.Port(rawValue: port)!
        self.tts = tts
        self.playback = playback
    }

    /// Start listening. Throws only when Network.framework rejects the parameters; the bind
    /// itself is **asynchronous**, and a port already in use arrives later as `.failed`. So the
    /// outcome is reported through `bound`, exactly once, on the server's own queue: `.success`
    /// on the first `.ready`, `.failure` on `.failed` before that. Callers must not treat a
    /// non-throwing return as a bound port — 2.0.8's first cut did, and would have re-pointed
    /// every agent at a port another process owned.
    ///
    /// `died` hears of a listener that fails after its `.ready`, on the same queue. It answers no
    /// request any more and does not come back by itself.
    func start(bound: @escaping (Result<Void, Error>) -> Void, died: @escaping (Error) -> Void) throws {
        // `noDelay`: a line of the stream does not wait until the one before it is acknowledged.
        let tcp = NWProtocolTCP.Options()
        tcp.noDelay = true
        let params = NWParameters(tls: nil, tcp: tcp)
        params.allowLocalEndpointReuse = true
        params.requiredInterfaceType = .loopback  // localhost only
        let l = try NWListener(using: params, on: port)
        let boundPort = port.rawValue
        var reported = false
        l.stateUpdateHandler = { state in
            switch state {
            case .ready:
                guard !reported else { return }
                reported = true
                bound(.success(()))
            case .failed(let err):
                // Surface a bind failure (e.g. port already in use) instead of silently
                // appearing healthy while the endpoint is dead.
                NSLog("TTSHTTPServer: listener failed on port \(boundPort): \(err)")
                guard !reported else { return died(err) }
                reported = true
                bound(.failure(err))
            default:
                break
            }
        }
        l.newConnectionHandler = { [weak self] conn in self?.accept(conn) }
        stateObserver = StateSignal.observe { [weak self] in self?.queue.async { self?.tellReaders() } }
        l.start(queue: queue)
        listener = l
    }

    func stop() {
        listener?.cancel()
        listener = nil
        stateObserver.map(StateSignal.forget)
        stateObserver = nil
        // `self`, not weak: the manager lets go of the server at once, and a stream left open would
        // look to its reader like an app in which nothing happens.
        queue.async { self.closeStreams() }
    }

    // MARK: - Connection handling

    /// How long a connection may sit without completing a request before it is dropped.
    /// `while :; do nc localhost 8000 & done` otherwise holds NWConnections and file
    /// descriptors open indefinitely. Hook requests complete in milliseconds.
    ///
    /// It covers only the arrival of the request, never the answer: `receive` cancels it once
    /// the request parses. `/v1/audio/speech` answers after the whole text is synthesized,
    /// which can download a stock voice first (up to 60 s) and is held to Pocket's own run
    /// limit. Through 2.1.0 this timer cut such a reply at 10 s, and curl got an empty reply.
    private static let requestTimeout: TimeInterval = 10
    /// Upper bound on answering a parsed request (see `receive`), a WAV's wait for its turn included.
    /// Lifted for the stream only (`openStream`).
    private static let answerTimeout: TimeInterval = 300

    private func accept(_ conn: NWConnection) {
        conn.start(queue: queue)
        // Runs on `queue`, as every receive callback does: once `receive` has cancelled it,
        // it can no longer fire.
        let deadline = DispatchWorkItem { [weak conn] in conn?.cancel() }
        queue.asyncAfter(deadline: .now() + Self.requestTimeout, execute: deadline)
        receive(conn, buffer: Data(), deadline: deadline)
    }

    /// Accumulate bytes until the full request (headers + Content-Length body) is present.
    private func receive(_ conn: NWConnection, buffer: Data, deadline: DispatchWorkItem) {
        conn.receive(minimumIncompleteLength: 1, maximumLength: 1 << 16) { [weak self] data, _, isComplete, error in
            guard let self else { return conn.cancel() }  // stopped: nobody is left to answer
            var buf = buffer
            if let data { buf.append(data) }
            // Loopback hook bodies are tiny; cap accumulation so a malformed/huge Content-Length
            // can't grow the buffer unbounded.
            guard buf.count <= 1 << 20 else {
                self.respond(conn, "413 Payload Too Large", Data())
                return
            }
            if let req = Self.parse(buf) {
                deadline.cancel()  // the request is in; its answer may take longer than 10 s
                // …but not forever: a client that never reads a long WAV would otherwise hold the
                // connection and the audio until the app quits (the send never completes).
                // `answerTimeout` covers a stock-voice download (60 s) plus synthesis with room.
                // Cancelling a connection that already finished is a no-op.
                let limit = DispatchWorkItem { [weak answered = conn] in answered?.cancel() }
                self.queue.asyncAfter(deadline: .now() + Self.answerTimeout, execute: limit)
                self.route(conn, req, limit: limit)
            } else if isComplete || error != nil {
                self.respond(conn, "400 Bad Request", Data())
            } else {
                self.receive(conn, buffer: buf, deadline: deadline)
            }
        }
    }

    private struct Request {
        let method: String
        let path: String
        let body: Data
        /// With the method, these decide whether a web browser sent the request (`LoopbackCaller`).
        let origin: String?
        let host: String?
        let fetchSite: String?
        /// Who calls, if it says so. Only for `integrationCalls`: never logged, never stored.
        let userAgent: String?
        /// "1" from a program that means to read the stream.
        let events: String?
    }

    /// Parse an HTTP request from `buf`, returning nil if more bytes are still needed.
    private static func parse(_ buf: Data) -> Request? {
        guard let sep = buf.range(of: Data("\r\n\r\n".utf8)) else { return nil }
        guard let header = String(data: buf[buf.startIndex..<sep.lowerBound], encoding: .utf8) else { return nil }
        let lines = header.components(separatedBy: "\r\n")
        let request = lines.first?.components(separatedBy: " ") ?? []
        guard request.count >= 2 else { return nil }

        func headerValue(_ name: String) -> String? {
            // First occurrence wins — a smuggled duplicate must not override the real one.
            lines.dropFirst().first { $0.lowercased().hasPrefix(name) }
                .map { String($0.dropFirst(name.count)).trimmingCharacters(in: .whitespaces) }
        }

        var contentLength = 0
        for line in lines.dropFirst() where line.lowercased().hasPrefix("content-length:") {
            contentLength = Int(line.dropFirst("content-length:".count).trimmingCharacters(in: .whitespaces)) ?? 0
        }
        // A negative Content-Length satisfies the `>=` check below and then traps in
        // `subdata` (lowerBound > upperBound), killing the whole in-process menubar app.
        // One `nc` packet was enough.
        guard contentLength >= 0 else { return nil }
        let bodyStart = sep.upperBound
        guard buf.distance(from: bodyStart, to: buf.endIndex) >= contentLength else { return nil }
        let body = buf.subdata(in: bodyStart..<buf.index(bodyStart, offsetBy: contentLength))
        return Request(method: request[0], path: request[1], body: body,
                       origin: headerValue("origin:"), host: headerValue("host:"),
                       fetchSite: headerValue("sec-fetch-site:"),
                       userAgent: headerValue("user-agent:"), events: headerValue("x-openwhisperer-events:"))
    }

    /// `limit` ends the connection after `answerTimeout`.
    private func route(_ conn: NWConnection, _ req: Request, limit: DispatchWorkItem) {
        guard LoopbackCaller.isTrusted(method: req.method, origin: req.origin, host: req.host, fetchSite: req.fetchSite) else {
            respond(conn, "403 Forbidden",
                    Data(#"{"error":"requests from web browsers are not allowed"}"#.utf8),
                    contentType: "application/json")
            return
        }
        let caller = Self.integrationCalls.note(userAgent: req.userAgent)
        switch (req.method, req.path.split(separator: "?").first.map(String.init) ?? req.path) {
        case ("GET", "/v1/models"):
            let json = #"{"object":"list","data":[{"id":"kyutai/pocket-tts","object":"model"}]}"#
            respond(conn, "200 OK", Data(json.utf8), contentType: "application/json")

        case ("GET", "/v1/state"):
            respond(conn, "200 OK", state().json, contentType: "application/json")

        case ("GET", "/v1/events"):
            // A page's image, link or form can't send a header of ours, and no browser gets this far.
            guard req.events == "1" else {
                respond(conn, "400 Bad Request", Data(#"{"error":"send the header X-OpenWhisperer-Events: 1"}"#.utf8),
                        contentType: "application/json")
                return
            }
            openStream(on: conn, for: caller, limit: limit)

        case ("POST", "/v1/audio/speech"):
            guard let request = SpeechRequest(body: req.body) else { return refuseWithoutText(conn) }
            makeWav(of: request.input, voice: request.voice ?? Self.userVoice(), for: conn)

        case ("POST", "/v1/audio/play"):
            // Fire-and-forget: hand the text to the in-app player and return immediately. The
            // player synthesizes sentence-by-sentence and queues sequential playback.
            guard let request = SpeechRequest(body: req.body) else { return refuseWithoutText(conn) }
            let input = request.input, voice = request.voice ?? Self.userVoice()
            // Muted (menubar): accept and drop, saying so. (Pi checks the mute file itself.)
            if FileManager.default.fileExists(atPath: Paths.ttsMuted.path) {
                respond(conn, "200 OK", Data(#"{"status":"muted"}"#.utf8), contentType: "application/json")
                return
            }
            // Can't be spoken now — its model not ready, or a language with no voice: say why,
            // as `speak` does, so Pi's tool tells the model instead of "Speaking.".
            if let message = tts.notSpokenReason(voice: voice, text: input) {
                tts.fetchIfIdle(voice: voice, text: input)
                respondNotSpoken(conn, message)
                return
            }
            // Answered once the text is in the queue, so an id always names a text that is there.
            Task { [playback] in
                guard let id = await playback.play(text: input, voice: voice, callerName: request.callerName) else {
                    self.respondNotSpoken(conn, ReplyQueue.fullMessage)
                    return
                }
                self.respond(conn, "202 Accepted", Data(#"{"status":"accepted","id":"\#(id)"}"#.utf8),
                             contentType: "application/json")
            }

        case ("POST", "/v1/audio/stop"):
            guard let request = StopRequest(body: req.body) else {
                respond(conn, "400 Bad Request",
                        Data(#"{"error":"send JSON with the \"id\" that /v1/audio/play answered"}"#.utf8),
                        contentType: "application/json")
                return
            }
            Task { [playback] in
                let status = await playback.stop(id: request.id) ? "stopped" : "not_playing"
                self.respond(conn, "200 OK", Data(#"{"status":"\#(status)"}"#.utf8), contentType: "application/json")
            }

        case ("POST", "/mcp"):
            // Minimal MCP over Streamable HTTP. All JSON-RPC shaping is pure (OpenWhispererKit);
            // here we only map the outcome onto HTTP and perform the one side effect (playback).
            let muted = FileManager.default.fileExists(atPath: Paths.ttsMuted.path)
            let outcome = MCPServer().handle(req.body, isVoiceCached: VoiceCache.isCached, isMuted: muted,
                                             notSpoken: { [tts, playback] voice, text in
                                                 tts.notSpokenReason(voice: voice ?? Self.userVoice(), text: text)
                                                     ?? (playback.isFull ? ReplyQueue.fullMessage : nil)
                                             })
            switch outcome {
            case .json(let data):
                respond(conn, "200 OK", data, contentType: "application/json")
            case .accepted:
                respond(conn, "202 Accepted", Data())
            case .speak(let response, let text, let voice):
                Task { [playback] in await playback.play(text: text, voice: voice ?? Self.userVoice()) }
                respond(conn, "200 OK", response, contentType: "application/json")
            case .notSpoken(let response, let text, let voice):
                // The reply says why; start the model it needs, so a later reply is spoken.
                tts.fetchIfIdle(voice: voice ?? Self.userVoice(), text: text)
                respond(conn, "200 OK", response, contentType: "application/json")
            }

        case ("GET", "/mcp"):
            // We don't offer the optional server→client SSE stream; say so rather than bare 404.
            respond(conn, "405 Method Not Allowed",
                    Data(#"{"error":"method_not_allowed","error_description":"GET not supported; use POST"}"#.utf8),
                    contentType: "application/json")

        default:
            // Return a JSON error object so MCP clients probing OAuth discovery endpoints
            // (e.g. /.well-known/oauth-authorization-server) receive valid JSON 404 rather than
            // an empty body that triggers JSON parse EOF errors during auth discovery.
            respond(conn, "404 Not Found",
                    Data(#"{"error":"not_found"}"#.utf8),
                    contentType: "application/json")
        }
    }

    /// Asked once a second for hours, so it only reads: four values behind locks and four small files.
    /// It waits for neither the main thread nor the player.
    ///
    /// A dictation stores its target, then itself, and turns `recording` false last. They are read the
    /// other way round, so a dictation is never missing beside the `recording` false that ended it, and
    /// never comes with the target of the one before.
    private func state() -> StateReport {
        func isPresent(_ file: URL) -> Bool { FileManager.default.fileExists(atPath: file.path) }
        return StateReport(
            version: Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String,
            recording: DictationManager.isDictating,
            speaking: playback.isSpeaking,
            muted: isPresent(Paths.ttsMuted),
            autoSubmit: isPresent(Paths.autoSubmitFlag),
            handsFree: InteractionMode.load() == .handsFree,
            storedFocus: try? String(contentsOf: Paths.autoFocusApp, encoding: .utf8),
            dictation: DictationManager.lastDictation,
            target: DictationManager.lastTarget)
    }

    // MARK: - The stream (`GET /v1/events`)

    /// Who reads the stream, and what each was sent last. This and `streams` are used on `queue` only.
    private var readers = StateReaders()
    /// Each reader's connection, and the known program that reads there, by the reader's number.
    private var streams: [Int: (conn: NWConnection, caller: Integration?)] = [:]
    /// Used by who starts and stops the server, as `listener` is.
    private var stateObserver: (any NSObjectProtocol)?

    /// The answer has no length: it ends with the connection. While nothing changes, nothing runs for a
    /// reader, no timer either.
    private func openStream(on conn: NWConnection, for caller: Integration?, limit: DispatchWorkItem) {
        switch readers.join(state: state) {
        case .failure(let refusal):
            respond(conn, "503 Service Unavailable", Data(#"{"error":"\#(refusal.message)"}"#.utf8), contentType: "application/json")
        case .success(let (id, line)):
            limit.cancel()
            streams[id] = (conn, caller)
            Self.integrationCalls.streamOpened(by: caller)
            var head = "HTTP/1.1 200 OK\r\n"
            head += "Content-Type: application/x-ndjson\r\n"
            head += "Cache-Control: no-store\r\n"
            head += "Connection: close\r\n\r\n"
            // In one write: a reader that has the head has the state too.
            send(Data(head.utf8) + line, to: id)
            endStreamWhenGone(id, conn)
        }
    }

    /// Something may have changed (`StateSignal`).
    private func tellReaders() {
        for (id, line) in readers.changed(state: state) { send(line, to: id) }
    }

    private func send(_ data: Data, to id: Int) {
        streams[id]?.conn.send(content: data, completion: .contentProcessed { [weak self] error in
            guard let self else { return }
            guard error == nil else { return self.endStream(id) }
            if let next = self.readers.sent(id, state: self.state) { self.send(next, to: id) }
        })
    }

    /// Sees a reader leave, and lets go of what it still sends. One that closes only its sending side
    /// looks the same, as in `dropWavWhenGone`.
    private func endStreamWhenGone(_ id: Int, _ conn: NWConnection) {
        conn.receive(minimumIncompleteLength: 1, maximumLength: 1 << 10) { [weak self] _, _, isComplete, error in
            guard let self else { return }
            guard isComplete || error != nil else { return self.endStreamWhenGone(id, conn) }
            self.endStream(id)
        }
    }

    /// The only place where a stream ends. Told more than once: the send and the receive of a
    /// connection both end with it.
    private func endStream(_ id: Int) {
        readers.leave(id)
        guard let (conn, caller) = streams.removeValue(forKey: id) else { return }
        conn.cancel()
        Self.integrationCalls.streamEnded(by: caller)
    }

    /// The server stops, and is gone after this: who asks from now on, on a connection that was already
    /// open, gets no answer and the end of the connection (`receive`). While a WAV that is being made
    /// still holds the server, the stream is refused with 503.
    private func closeStreams() {
        for id in readers.stop() { endStream(id) }
    }

    // MARK: - WAVs (`/v1/audio/speech`)

    /// The texts to make a WAV of. One run at a time: each takes about 500 MB, and 16 at once all
    /// ran past their time limit, which pauses the voice for every agent (measured, 24 Dec 2026).
    /// Replies are not held up by it: the player has its own queue. This, `wavClients` and `wavRun`
    /// are used on `queue` only.
    private var wavs = ReplyQueue()
    /// Who waits for each text's WAV, by the text's id, until it is answered or has left.
    private var wavClients: [String: NWConnection] = [:]
    private var wavRun: Task<Void, Never>?

    private func makeWav(of text: String, voice: String, for conn: NWConnection) {
        guard let id = wavs.add(text: text, voice: voice) else {
            let error = #"{"error":"\#(ReplyQueue.maxWaiting) texts are already waiting for their audio; try again when fewer are waiting"}"#
            return respond(conn, "503 Service Unavailable", Data(error.utf8), contentType: "application/json")
        }
        wavClients[id] = conn
        dropWavWhenGone(id, conn)
        if wavs.current == nil { startNextWav() }
    }

    private func startNextWav() {
        guard let item = wavs.next() else { return }
        wavRun = Task { [tts, queue] in
            let wav = try? await tts.synthesize(item.text, voice: item.voice)
            queue.async { self.wavEnded(item.id, wav) }
        }
    }

    private func wavEnded(_ id: String, _ wav: Data?) {
        // A dropped one has already made room for the next.
        guard wavs.current?.id == id, let conn = wavClients.removeValue(forKey: id) else { return }
        if let wav {
            respond(conn, "200 OK", wav, contentType: "audio/wav")
        } else {
            respond(conn, "500 Internal Server Error", Data(#"{"error":"TTS generation failed"}"#.utf8),
                    contentType: "application/json")
        }
        startNextWav()
    }

    /// Nobody reads the WAV of a client that has left (Ctrl+C on `speak.sh`, or `answerTimeout`):
    /// its text is taken out of the queue, and the speech program is stopped if it is at it. A
    /// client that closes only its sending side looks the same and is dropped too; curl does not.
    private func dropWavWhenGone(_ id: String, _ conn: NWConnection) {
        conn.receive(minimumIncompleteLength: 1, maximumLength: 1 << 10) { [weak self] _, _, isComplete, error in
            guard let self, self.wavClients[id] != nil else { return }  // answered
            guard isComplete || error != nil else { return self.dropWavWhenGone(id, conn) }
            self.wavClients[id] = nil
            conn.cancel()
            guard self.wavs.remove(id: id) == .current else { return }
            self.wavRun?.cancel()
            self.startNextWav()
        }
    }

    private func respondNotSpoken(_ conn: NWConnection, _ message: String) {
        let body = (try? JSONSerialization.data(withJSONObject: ["status": "not_spoken", "message": message]))
            ?? Data(#"{"status":"not_spoken"}"#.utf8)
        respond(conn, "200 OK", body, contentType: "application/json")
    }

    private func refuseWithoutText(_ conn: NWConnection) {
        respond(conn, "400 Bad Request", Data(#"{"error":"send JSON with the text to speak in \"input\""}"#.utf8),
                contentType: "application/json")
    }

    /// The user's selected TTS voice (global `tts_voice` pref), or the default (Heart). Used when a
    /// request omits a voice — notably the `speak` MCP tool, which the model calls with text only.
    private static func userVoice() -> String {
        let v = (try? String(contentsOf: Paths.ttsVoice, encoding: .utf8))?
            .trimmingCharacters(in: .whitespacesAndNewlines)
        return (v?.isEmpty == false) ? v! : TTSVoiceRouter.defaultVoice
    }

    private func respond(_ conn: NWConnection, _ status: String, _ body: Data, contentType: String = "text/plain") {
        var head = "HTTP/1.1 \(status)\r\n"
        head += "Content-Type: \(contentType)\r\n"
        head += "Content-Length: \(body.count)\r\n"
        head += "Connection: close\r\n\r\n"
        var resp = Data(head.utf8)
        resp.append(body)
        conn.send(content: resp, completion: .contentProcessed { _ in conn.cancel() })
    }
}
