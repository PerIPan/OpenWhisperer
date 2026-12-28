import Foundation

/// Who may use the app's local server (`TTSHTTPServer`).
///
/// It listens on this Mac only, but a web page open in a browser on this Mac reaches it too, and
/// `POST /mcp` is a request a browser sends without asking first. So a page could make the app
/// speak: through 2.1.1 one served from `http://localhost:3000` still could.
public enum LoopbackCaller {
    /// - Parameters:
    ///   - origin: the `Origin` header, nil when the request has none. Browsers add it to every
    ///     POST a page sends. No client of the app does: curl, URLSession, node's `fetch` (Pi), and
    ///     the MCP clients of Claude Code, Codex and Antigravity.
    ///   - host: the `Host` header. A name that is not this Mac's means a page whose own domain
    ///     was pointed at 127.0.0.1; none means a raw socket, not a browser.
    public static func isTrusted(origin: String?, host: String?) -> Bool {
        guard origin == nil else { return false }
        guard let host = host?.lowercased(), !host.isEmpty else { return true }
        let name = host.hasPrefix("[") ? "[::1]" : String(host.split(separator: ":").first ?? "")
        return ["localhost", "127.0.0.1", "[::1]"].contains(name)
    }
}

/// What `/v1/audio/speech` and `/v1/audio/play` are asked to say.
public struct SpeechRequest: Equatable, Sendable {
    public let input: String
    /// Checked like the `speak` tool's; nil means the voice chosen in Settings.
    public let voice: String?
    /// `from`: who speaks, for the overlay (`SpeakerName`); nil without a name that can be shown.
    /// Whatever it holds, the text is taken.
    public let callerName: String?

    /// Nil when the body is not a JSON object or holds no text. Pocket's program fails on empty
    /// text, and three failed runs in a row pause the voice for every agent. A `speed` is ignored:
    /// Pocket TTS has no speed control.
    public init?(body: Data) {
        guard let json = (try? JSONSerialization.jsonObject(with: body)) as? [String: Any],
              let input = json["input"] as? String,
              !input.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return nil }
        self.input = input
        voice = MCPServer.validVoiceID(json["voice"] as? String)
        callerName = SpeakerName.cleaned(json["from"] as? String)
    }
}

/// The one text `/v1/audio/stop` is asked to stop.
public struct StopRequest: Equatable, Sendable {
    /// What `/v1/audio/play` answered (`ReplyQueue`).
    public let id: String

    /// Nil when the body is not a JSON object or holds no id. That is refused, never read as "stop
    /// everything": it would silence another agent's words.
    public init?(body: Data) {
        guard let json = (try? JSONSerialization.jsonObject(with: body)) as? [String: Any],
              let id = json["id"] as? String,
              !id.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return nil }
        self.id = id
    }
}
