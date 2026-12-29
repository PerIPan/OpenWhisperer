import Foundation

/// What `MCPServer.handle` decided to do with one JSON-RPC message. The pure layer shapes the
/// reply; the HTTP layer performs the I/O (send the body, or play audio for a `speak` call).
public enum MCPOutcome: PrintsNoText {
    /// Send this JSON body as `200 application/json` (a JSON-RPC result or error).
    case json(Data)
    /// Send `202 Accepted` with an empty body (JSON-RPC notification — nothing to reply).
    case accepted
    /// Send `response` (200) AND play `text` aloud (optionally in `voice`). The one side effect.
    case speak(response: Data, text: String, voice: String?)
    /// Send `response` (200), which says the reply was **not** spoken and why; play nothing. The
    /// HTTP layer may start fetching the model `text` in `voice` needs, so a later reply is spoken.
    case notSpoken(response: Data, text: String, voice: String?)

    public var description: String {
        switch self {
        case .json(let data): return "answer of \(data.count) bytes"
        case .accepted: return "accepted"
        case .speak(_, let text, _): return "speak a text of \(text.count) characters"
        case .notSpoken(_, let text, _): return "not spoken: a text of \(text.count) characters"
        }
    }
}

/// Pure, transport-free dispatch for the minimal slice of MCP that Claude Code needs to register
/// the in-app `speak` tool over Streamable HTTP: `initialize`, `notifications/initialized`,
/// `tools/list`, `tools/call`. Stateless (no session header). All JSON shaping lives here so it
/// is unit-testable under CLT; `TTSHTTPServer` owns only the socket and the playback side effect.
public struct MCPServer {
    public static let protocolVersion = "2025-11-25"

    public init() {}

    /// What `speak` answers while the user has muted spoken replies (menubar → Mute Spoken
    /// Replies). Phrased for the model: don't retry, don't claim you spoke.
    public static let mutedMessage =
        "Not spoken: the user has muted spoken replies in OpenWhisperer. Do not retry; reply in text only."

    /// - Parameter isMuted: the `tts_muted` flag. When set, `speak` returns `mutedMessage` and
    ///   produces no `.speak` side effect; every other method is unaffected.
    /// - Parameter notSpoken: asked for a `speak` call that isn't muted, with the validated voice
    ///   (nil: the user's own) and the text: why it can't be spoken now — the voice's model not
    ///   ready, a language with no voice (`PocketReadiness`) — or nil when it can. Must answer at
    ///   once (the app reads a snapshot); a message makes the outcome `.notSpoken`.
    public func handle(_ body: Data, isVoiceCached: (String) -> Bool = { _ in false },
                       isMuted: Bool = false,
                       notSpoken: (_ voice: String?, _ text: String) -> String? = { _, _ in nil }) -> MCPOutcome {
        guard let msg = (try? JSONSerialization.jsonObject(with: body)) as? [String: Any] else {
            return .json(Self.errorResponse(id: NSNull(), code: -32700, message: "Parse error"))
        }
        let method = msg["method"] as? String ?? ""
        let id = msg["id"]  // absent for notifications; NSNumber/String for requests

        // A message with no `id` (or any `notifications/*` method) is a notification: just ack it.
        if id == nil || method.hasPrefix("notifications/") {
            return .accepted
        }
        let requestID = id!
        let params = msg["params"] as? [String: Any] ?? [:]

        switch method {
        case "initialize":
            // Echo the client's requested protocol version when it sends one, so we interop with
            // whatever Claude Code release connects; fall back to ours otherwise.
            let version = (params["protocolVersion"] as? String) ?? Self.protocolVersion
            return .json(Self.resultResponse(id: requestID, result: [
                "protocolVersion": version,
                "capabilities": ["tools": [String: Any]()],
                "serverInfo": ["name": "OpenWhisperer", "version": "1.0"],
            ]))

        case "ping":
            return .json(Self.resultResponse(id: requestID, result: [String: Any]()))

        case "tools/list":
            let speak: [String: Any] = [
                "name": "speak",
                "description": "Synthesize and play the given text aloud through OpenWhisperer's "
                    + "local voice (text-to-speech). Fire-and-forget: returns immediately while audio plays; subsequent requests are automatically queued by the engine to play sequentially and gaplessly. To orchestrate a multi-actor conversation or dialogue, do NOT write scripts or add delays/sleeps; instead, call this tool sequentially multiple times with different voice IDs (discovered using the list_voices tool).",
                "inputSchema": [
                    "type": "object",
                    "properties": [
                        "text": ["type": "string", "description": "The text to speak aloud."],
                        "voice": ["type": "string", "description": "Optional voice id: an English voice of the form 'pocket:<name>' (e.g., 'pocket:heart', 'pocket:michael') or a voice in another language of the form 'pocket:<lang>:<name>' (e.g., 'pocket:de:jane' for German); English, Spanish, Italian, Portuguese, Dutch, German and French have voices. Discover available IDs using list_voices. Pass different voice IDs in consecutive speak calls to script multi-character dialogue without external code."],
                    ],
                    "required": ["text"],
                ],
                // Codex asks for approval before a tool that says neither of these two.
                "annotations": [
                    "title": "Speak", "readOnlyHint": false, "destructiveHint": false,
                    "idempotentHint": false, "openWorldHint": false,
                ],
                // Claude Code leaves MCP tools out of the model's context until it searches for
                // them; the nudge asks for `speak` as the first action.
                "_meta": ["anthropic/alwaysLoad": true],
            ]
            let listVoices: [String: Any] = [
                "name": "list_voices",
                "description": "Retrieve the list of available text-to-speech voices, including their language, region, gender, and local cache status. Use these voice IDs in the 'speak' tool's 'voice' parameter to orchestrate multi-voice/multi-actor conversations.",
                "inputSchema": [
                    "type": "object",
                    "properties": [String: Any]()
                ],
                "annotations": [
                    "title": "List voices", "readOnlyHint": true, "destructiveHint": false,
                    "idempotentHint": true, "openWorldHint": false,
                ],
            ]
            return .json(Self.resultResponse(id: requestID, result: ["tools": [speak, listVoices]]))

        case "tools/call":
            let name = params["name"] as? String ?? ""
            let args = params["arguments"] as? [String: Any] ?? [:]
            if name == "list_voices" {
                let voiceList = TTSVoiceRegistry.allVoices.map { voice -> [String: Any] in
                    return [
                        "id": voice.id,
                        "name": voice.name,
                        "language": voice.language,
                        "region": voice.region,
                        "gender": voice.gender,
                        "cached": isVoiceCached(voice.id)
                    ]
                }
                let voiceData = (try? JSONSerialization.data(withJSONObject: ["voices": voiceList], options: [.prettyPrinted])) ?? Data()
                let response = Self.resultResponse(id: requestID, result: [
                    "content": [["type": "text", "text": String(data: voiceData, encoding: .utf8) ?? ""]],
                    "isError": false,
                ])
                return .json(response)
            }
            guard name == "speak" else {
                return .json(Self.toolError(id: requestID, message: "Unknown tool: \(name)"))
            }
            guard let text = args["text"] as? String,
                  !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
                return .json(Self.toolError(id: requestID, message: "Missing required argument: text"))
            }
            if isMuted {
                return .json(Self.resultResponse(id: requestID, result: [
                    "content": [["type": "text", "text": Self.mutedMessage]],
                    "isError": false,
                ]))
            }
            // A `speed` argument (older hooks and clients still send one) is ignored: Pocket TTS,
            // the only engine since 3 Nov 2026, has no speed control.
            let voice = Self.validVoiceID(args["voice"] as? String)
            if let message = notSpoken(voice, text) {
                let response = Self.resultResponse(id: requestID, result: [
                    "content": [["type": "text", "text": message]],
                    "isError": false,
                ])
                return .notSpoken(response: response, text: text, voice: voice)
            }
            let response = Self.resultResponse(id: requestID, result: [
                "content": [["type": "text", "text": "Speaking."]],
                "isError": false,
            ])
            return .speak(response: response, text: text, voice: voice)

        default:
            return .json(Self.errorResponse(id: requestID, code: -32601, message: "Method not found: \(method)"))
        }
    }

    // MARK: - JSON-RPC envelope helpers

    private static func resultResponse(id: Any, result: [String: Any]) -> Data {
        encode(["jsonrpc": "2.0", "id": id, "result": result])
    }

    private static func errorResponse(id: Any, code: Int, message: String) -> Data {
        encode(["jsonrpc": "2.0", "id": id, "error": ["code": code, "message": message]])
    }

    /// A tool-level failure: a successful JSON-RPC result whose payload is flagged `isError`.
    private static func toolError(id: Any, message: String) -> Data {
        resultResponse(id: id, result: ["content": [["type": "text", "text": message]], "isError": true])
    }

    /// Validate a caller-supplied voice id, returning its canonical spelling or nil.
    ///
    /// Public because the REST endpoints on `TTSHTTPServer` must apply the same rule — they
    /// used to take `voice` straight from the JSON body, so the three entry points to the same
    /// synthesis path disagreed on what a voice id is.
    public static func validVoiceID(_ raw: String?) -> String? {
        guard let raw else { return nil }
        // All whitespace goes, inside too, as the hook and Pi strip it (`PocketTTS.normalizedID`).
        let voice = PocketTTS.normalizedID(raw)
        guard !voice.isEmpty else { return nil }

        // Only a voice Pocket actually has is accepted, canonical and lowercase, so the model
        // echoing `pocket:Heart` or `pocket:DE:jane` still lands on the voice.
        if PocketTTS.isPocketID(voice) {
            return PocketTTS.voice(forID: voice)?.id
        }

        // A Kokoro or Supertonic-3 id (both engines removed, owner, 3 Nov 2026) is still accepted:
        // a per-project OW_TTS_VOICE may name one, and dropping it would put that project back on
        // the global voice. It passes normalized but unmapped; `TTSVoiceRouter` maps it to the
        // closest Pocket voice where the line is spoken, and the app logs that once.
        if VoiceMigration.pocketID(forLegacy: voice) != nil { return voice }
        return nil
    }

    /// The id is the caller's: one like -1e309 was read as minus infinity, and to write that raises an
    /// Objective-C exception, which `try?` does not catch and which ends the app.
    private static func encode(_ obj: [String: Any]) -> Data {
        (JSONSerialization.isValidJSONObject(obj) ? try? JSONSerialization.data(withJSONObject: obj) : nil) ?? Data(#"{"jsonrpc":"2.0","id":null,"error":{"code":-32603,"message":"Internal error"}}"#.utf8)
    }
}
