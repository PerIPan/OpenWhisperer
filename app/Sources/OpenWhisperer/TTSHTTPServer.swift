import Foundation
import Network
import OpenWhispererKit

/// Tiny embedded HTTP/1.1 server (Network.framework, zero deps) ported from the former Python
/// TTS server for the bash hook. Loopback-only. Serves exactly what the hook + health
/// checks need:
///   GET  /v1/models        -> 200 minimal models JSON
///   POST /v1/audio/speech  -> 200 WAV (Pocket TTS) | 500 when Pocket can't say it
///   POST /v1/audio/play    -> 202 Accepted; plays sentence-by-sentence via the in-app player
///                             (200 {"status":"muted"|"not_spoken"} when nothing will play)
///   POST /mcp              -> MCP (Streamable HTTP) JSON-RPC; exposes the `speak` tool to agents
///
/// One request per connection (`Connection: close`), which is all `curl` (the hook) needs.
final class TTSHTTPServer {
    private let port: NWEndpoint.Port
    private let tts: TTSEngines
    private let playback: TTSPlaybackController
    private let queue = DispatchQueue(label: "tts.http.server")
    private var listener: NWListener?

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
    func start(bound: @escaping (Result<Void, Error>) -> Void) throws {
        let params = NWParameters.tcp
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
                guard !reported else { return }
                reported = true
                bound(.failure(err))
            default:
                break
            }
        }
        l.newConnectionHandler = { [weak self] conn in self?.accept(conn) }
        l.start(queue: queue)
        listener = l
    }

    func stop() {
        listener?.cancel()
        listener = nil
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
    /// Upper bound on answering a parsed request (see `receive`).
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
            guard let self else { return }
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
                self.queue.asyncAfter(deadline: .now() + Self.answerTimeout) { [weak answered = conn] in answered?.cancel() }
                self.route(conn, req)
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
        /// Present only when a browser sent the request. Any value at all means the caller is
        /// a web page, which no legitimate client of this server is.
        let origin: String?
        /// Used to reject DNS-rebinding, where a hostile name resolves to 127.0.0.1.
        let host: String?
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
                       origin: headerValue("origin:"), host: headerValue("host:"))
    }

    /// Whether the request came from something other than a web page pointed at us.
    ///
    /// `POST /mcp` with `Content-Type: text/plain` is a CORS *simple* request — no preflight —
    /// and `MCPServer` is stateless, so without this any site the user visits could `fetch`
    /// its way to the `speak` tool and talk through their speakers in their own voice. The MCP
    /// Streamable HTTP spec requires exactly this check for local servers.
    ///
    /// No legitimate client sends `Origin`: not curl, not the bash hooks, not Claude Code's or
    /// agy's MCP client, not Pi's `fetch` (Node/Bun omit it). A localhost origin is allowed
    /// anyway so a future local web client isn't locked out for no reason.
    private static func isTrustedCaller(_ req: Request) -> Bool {
        if let origin = req.origin?.lowercased(), !origin.isEmpty {
            let allowed = ["http://localhost", "http://127.0.0.1", "http://[::1]"]
            guard allowed.contains(where: { origin == $0 || origin.hasPrefix($0 + ":") }) else {
                return false
            }
        }
        // Rebinding defense: the attacker controls DNS, not the Host header the browser sends.
        // A missing Host is HTTP/1.0 or a raw socket — not a browser — so it is allowed.
        if let host = req.host?.lowercased(), !host.isEmpty {
            let name = host.hasPrefix("[") ? "[::1]" : String(host.split(separator: ":").first ?? "")
            guard ["localhost", "127.0.0.1", "[::1]"].contains(name) else { return false }
        }
        return true
    }

    private func route(_ conn: NWConnection, _ req: Request) {
        guard Self.isTrustedCaller(req) else {
            respond(conn, "403 Forbidden",
                    Data(#"{"error":"cross-origin requests are not allowed"}"#.utf8),
                    contentType: "application/json")
            return
        }
        switch (req.method, req.path.split(separator: "?").first.map(String.init) ?? req.path) {
        case ("GET", "/v1/models"):
            let json = #"{"object":"list","data":[{"id":"kyutai/pocket-tts","object":"model"}]}"#
            respond(conn, "200 OK", Data(json.utf8), contentType: "application/json")

        case ("POST", "/v1/audio/speech"):
            let json = try? JSONSerialization.jsonObject(with: req.body) as? [String: Any]
            let input = json?["input"] as? String ?? ""
            // Same validator the MCP `speak` tool uses, so the entry points agree on what a voice
            // id is. A `speed` in the body is ignored: Pocket TTS has no speed control.
            let voice = MCPServer.validVoiceID(json?["voice"] as? String) ?? Self.userVoice()
            Task { [tts] in
                do {
                    let wav = try await tts.synthesize(input, voice: voice)
                    self.respond(conn, "200 OK", wav, contentType: "audio/wav")
                } catch {
                    self.respond(conn, "500 Internal Server Error",
                                 Data(#"{"error":"TTS generation failed"}"#.utf8), contentType: "application/json")
                }
            }

        case ("POST", "/v1/audio/play"):
            // Fire-and-forget: hand the text to the in-app player and return immediately. The
            // player synthesizes sentence-by-sentence and queues sequential playback.
            let json = try? JSONSerialization.jsonObject(with: req.body) as? [String: Any]
            let input = json?["input"] as? String ?? ""
            // Same validator the MCP `speak` tool uses; a `speed` (an older Pi extension still
            // sends one) is ignored: Pocket TTS has no speed control.
            let voice = MCPServer.validVoiceID(json?["voice"] as? String) ?? Self.userVoice()
            // Muted (menubar): accept and drop, saying so. (Pi checks the mute file itself.)
            if FileManager.default.fileExists(atPath: Paths.ttsMuted.path) {
                respond(conn, "200 OK", Data(#"{"status":"muted"}"#.utf8), contentType: "application/json")
                return
            }
            // Can't be spoken now — its model not ready, or a language with no voice: say why,
            // as `speak` does, so Pi's tool tells the model instead of "Speaking.".
            if let message = tts.notSpokenReason(voice: voice, text: input) {
                tts.fetchIfIdle(voice: voice, text: input)
                let body = (try? JSONSerialization.data(withJSONObject: ["status": "not_spoken", "message": message]))
                    ?? Data(#"{"status":"not_spoken"}"#.utf8)
                respond(conn, "200 OK", body, contentType: "application/json")
                return
            }
            Task { [playback] in await playback.play(text: input, voice: voice) }
            respond(conn, "202 Accepted",
                    Data(#"{"status":"accepted"}"#.utf8), contentType: "application/json")

        case ("POST", "/mcp"):
            // Minimal MCP over Streamable HTTP. All JSON-RPC shaping is pure (OpenWhispererKit);
            // here we only map the outcome onto HTTP and perform the one side effect (playback).
            let muted = FileManager.default.fileExists(atPath: Paths.ttsMuted.path)
            let outcome = MCPServer().handle(req.body, isVoiceCached: VoiceCache.isCached, isMuted: muted,
                                             notSpoken: { [tts] voice, text in
                                                 tts.notSpokenReason(voice: voice ?? Self.userVoice(), text: text)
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
