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
/// This is what the Fetch and Fetch Metadata standards say, and what Chromium 156, Firefox 160 and the
/// WebKit of macOS 27.2.1 did (28 Dec 2026, without a display; how is in AGENTS.md). Safari was not tried.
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
        // The whole address: a browser sends no `Sec-Fetch-Site` to `http://[::]:8000`, the address
        // `python3 -m http.server` prints, and through 2.2.1 any other in brackets passed too.
        if host.hasPrefix("[") { return host == "[::1]" || host.hasPrefix("[::1]:") }
        return ["localhost", "127.0.0.1"].contains(String(host.split(separator: ":").first ?? ""))
    }
}

/// What `/v1/audio/speech` and `/v1/audio/play` are asked to say.
public struct SpeechRequest: Equatable, Sendable, PrintsNoText {
    public let input: String
    /// Checked like the `speak` tool's; nil means the voice chosen in Settings.
    public let voice: String?
    /// `from`: who speaks, for the overlay (`SpeakerName`); nil without a name that can be shown.
    /// A damaged name never costs the text.
    public let callerName: String?

    public var description: String {
        "text (\(input.count) characters, \(callerName == nil ? "no name" : "with a name"))"
    }

    /// Nil when the body is not a JSON object or holds no text. Pocket's program fails on empty
    /// text, and three failed runs in a row pause the voice for every agent. A `speed` is ignored:
    /// Pocket TTS has no speed control.
    public init?(body: Data) {
        guard let json = Self.json(body),
              let input = json["input"] as? String,
              !input.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return nil }
        self.input = input
        voice = MCPServer.validVoiceID(json["voice"] as? String)
        callerName = SpeakerName.cleaned(json["from"] as? String)
    }

    /// `body` as JSON, also when `from` holds half a character: a name cut between the two halves of
    /// an emoji ("\ud83d", as JavaScript cuts), or one that is not UTF-8. `JSONSerialization` refuses
    /// the whole body for it, and the text would be lost for its name.
    ///
    /// What is broken becomes a mark, and no name keeps one (`SpeakerName`). A text that is broken itself
    /// is refused, as without this. It is read with two marks, and is whole when both give the same:
    /// one mark alone could be a character of the text.
    private static func json(_ body: Data) -> [String: Any]? {
        if let json = try? JSONSerialization.jsonObject(with: body) { return json as? [String: Any] }
        guard canBeMended(body) else { return nil }
        func read(mark: Unicode.Scalar) -> [String: Any]? {
            (try? JSONSerialization.jsonObject(with: Data(mended(body, with: mark).utf8))) as? [String: Any]
        }
        let json = read(mark: "\u{E000}")
        return json?["input"] as? String == read(mark: "\u{E001}")?["input"] as? String ? json : nil
    }

    /// Whether `mended` could change anything: a byte that is not UTF-8, or the start of an escaped half
    /// (`\ud`). Any other body stays as it is, and unreadable. So one that is no JSON at all is refused
    /// after a look, 4 ms for 1 MB: the repair takes 250 ms, on the queue where the server answers everybody.
    private static func canBeMended(_ body: Data) -> Bool {
        var bytes = body.makeIterator(), utf8 = UTF8()
        var last: (Unicode.Scalar, Unicode.Scalar) = (" ", " ")
        while true {
            switch utf8.decode(&bytes) {
            case .scalarValue(let scalar):
                if last == ("\\", "u"), scalar == "d" || scalar == "D" { return true }
                last = (last.1, scalar)
            case .error: return true
            case .emptyInput: return false
            }
        }
    }

    /// `body` with `mark` for each byte that is not UTF-8, and for each half of an emoji without its other half.
    private static func mended(_ body: Data, with mark: Unicode.Scalar) -> String {
        var text = String.UnicodeScalarView()
        var bytes = body.makeIterator(), utf8 = UTF8()
        reading: while true {
            switch utf8.decode(&bytes) {
            case .scalarValue(let scalar): text.append(scalar)
            case .error: text.append(mark)
            case .emptyInput: break reading
            }
        }
        // From the left, one escape at a time: `\\` is a backslash, so `\\ud83d` is five letters and no emoji,
        // and two halves that belong together are taken together.
        let escape = #/\\\\|\\u[dD][89abAB][0-9a-fA-F]{2}\\u[dD][c-fC-F][0-9a-fA-F]{2}|(?<half>\\u[dD][89a-fA-F][0-9a-fA-F]{2})/#
            .matchingSemantics(.unicodeScalar)
        return String(text).replacing(escape) { $0.half == nil ? String($0.0) : String(mark) }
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
