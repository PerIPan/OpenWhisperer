import Foundation

/// Who may use the app's local server (`TTSHTTPServer`).
///
/// It listens on this Mac only, but a web page open in a browser on this Mac reaches it too, and
/// `POST /mcp` is a request a browser sends without asking first. So a page could make the app
/// speak: through 2.1.1 one served from `http://localhost:3000` still could.
///
/// Two headers tell a browser, and a page can neither add nor leave out either:
/// - `Origin` is on every POST a page sends, so **the POST calls rely on it alone.** A page opened
///   from the server's own address (`python3 -m http.server` uses port 8000 too) sends none with a GET.
/// - `Sec-Fetch-Site` is on every request a browser sends to `localhost` or 127.0.0.1, an address
///   typed by hand included. **It refuses every request but a POST.** A POST with it is let through:
///   whether each agent's client leaves it out was not checked, and refusing one would silence it.
///
/// This is what the Fetch and Fetch Metadata standards say. No browser was tried.
public enum LoopbackCaller {
    /// - Parameters:
    ///   - method: the request's method as it came (`GET`, `POST`).
    ///   - origin: the `Origin` header, nil when the request has none. Browsers add it to every
    ///     POST a page sends. No client of the app does: curl, URLSession, node's `fetch` (Pi), and
    ///     the MCP clients of Claude Code, Codex and Antigravity.
    ///   - host: the `Host` header. A name that is not this Mac's means a page whose own domain
    ///     was pointed at 127.0.0.1; none means a raw socket, not a browser.
    ///   - fetchSite: the `Sec-Fetch-Site` header, nil when the request has none. Any value refuses.
    ///     Never ask this of `Sec-Fetch-Mode`: node's `fetch` (Pi) sends that one.
    public static func isTrusted(method: String, origin: String?, host: String?, fetchSite: String?) -> Bool {
        guard origin == nil, method == "POST" || fetchSite == nil else { return false }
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

    /// Nil when the body is not a JSON object or holds no text. Pocket's program fails on empty
    /// text, and three failed runs in a row pause the voice for every agent. A `speed` is ignored:
    /// Pocket TTS has no speed control.
    public init?(body: Data) {
        guard let json = (try? JSONSerialization.jsonObject(with: body)) as? [String: Any],
              let input = json["input"] as? String,
              !input.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return nil }
        self.input = input
        voice = MCPServer.validVoiceID(json["voice"] as? String)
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
