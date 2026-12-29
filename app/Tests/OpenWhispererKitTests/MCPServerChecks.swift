import Foundation
import OpenWhispererKit

/// Checks for `MCPServer` — the pure JSON-RPC dispatch behind the in-app `speak` MCP tool.
/// Locks the wire shapes Claude Code's Streamable HTTP client expects (protocol `2025-11-25`).
func mcpServerFailures() -> [String] {
    var failures: [String] = []
    let server = MCPServer()

    func decode(_ data: Data) -> [String: Any]? {
        (try? JSONSerialization.jsonObject(with: data)) as? [String: Any]
    }
    func req(_ json: String) -> MCPOutcome { server.handle(Data(json.utf8)) }

    // initialize → echoes id, advertises tools capability + serverInfo, returns a protocol version.
    if case let .json(data) = req(#"{"jsonrpc":"2.0","id":1,"method":"initialize","params":{"protocolVersion":"2025-11-25","capabilities":{},"clientInfo":{"name":"Claude Code","version":"1"}}}"#),
       let r = decode(data) {
        if (r["jsonrpc"] as? String) != "2.0" { failures.append("initialize: jsonrpc != \"2.0\"") }
        if (r["id"] as? Int) != 1 { failures.append("initialize: id not echoed") }
        let result = r["result"] as? [String: Any]
        if (result?["protocolVersion"] as? String) != "2025-11-25" { failures.append("initialize: protocolVersion wrong") }
        if (result?["capabilities"] as? [String: Any])?["tools"] == nil { failures.append("initialize: missing capabilities.tools") }
        if ((result?["serverInfo"] as? [String: Any])?["name"] as? String)?.isEmpty != false { failures.append("initialize: missing serverInfo.name") }
    } else {
        failures.append("initialize: expected .json outcome")
    }

    // initialize echoes a *different* requested version → compatibility across Claude Code releases.
    if case let .json(data) = req(#"{"jsonrpc":"2.0","id":2,"method":"initialize","params":{"protocolVersion":"2025-06-18","capabilities":{}}}"#),
       let result = decode(data)?["result"] as? [String: Any] {
        if (result["protocolVersion"] as? String) != "2025-06-18" { failures.append("initialize: did not echo requested protocolVersion") }
    } else {
        failures.append("initialize(alt version): expected .json outcome")
    }

    // notifications/initialized → 202, nothing to reply.
    if case .accepted = req(#"{"jsonrpc":"2.0","method":"notifications/initialized"}"#) {} else {
        failures.append("notifications/initialized: expected .accepted")
    }

    // tools/list → advertises `speak` with a required `text` and an optional `voice`.
    if case let .json(data) = req(#"{"jsonrpc":"2.0","id":3,"method":"tools/list","params":{}}"#),
       let result = decode(data)?["result"] as? [String: Any],
       let tools = result["tools"] as? [[String: Any]],
       let speak = tools.first(where: { ($0["name"] as? String) == "speak" }) {
        let schema = speak["inputSchema"] as? [String: Any]
        if (schema?["required"] as? [String])?.contains("text") != true { failures.append("tools/list: speak.required missing \"text\"") }
        let props = schema?["properties"] as? [String: Any]
        if props?["text"] == nil { failures.append("tools/list: speak missing text property") }
        if props?["voice"] == nil { failures.append("tools/list: speak missing voice property") }
        // Pocket TTS has no speed (3 Nov 2026: the only engine), so the tool offers none.
        if props?["speed"] != nil { failures.append("tools/list: speak still offers speed, which nothing applies") }
        // Nor who speaks (`from` of `/v1/audio/play`): asked for a name, a model would invent one.
        if props.map({ Set($0.keys) }) != ["text", "voice"] {
            failures.append("tools/list: speak takes a text and a voice only, got \(props?.keys.sorted() ?? [])")
        }
        // A model reading the schema must not be pointed at ids of removed engines.
        let voiceDescription = (props?["voice"] as? [String: Any])?["description"] as? String ?? ""
        for dead in ["Kokoro", "supertonic", "af_heart", "bf_emma"] where voiceDescription.contains(dead) {
            failures.append("tools/list: speak.voice description still names \(dead)")
        }
        if !voiceDescription.contains("pocket:heart") || !voiceDescription.contains("pocket:de:jane") {
            failures.append("tools/list: speak.voice description should show a Pocket id in each shape")
        }
        // Exact JSON: Claude Code loads `speak` without a search only for this key set to `true`
        // (code.claude.com/docs/en/mcp), and Codex runs a tool without asking first only when it
        // says it is neither destructive nor open-world.
        func json(_ value: Any?) -> String {
            value.flatMap { try? JSONSerialization.data(withJSONObject: $0, options: [.sortedKeys, .withoutEscapingSlashes]) }
                .map { String(decoding: $0, as: UTF8.self) } ?? "none"
        }
        func expect(_ got: Any?, _ want: String, _ what: String) {
            if json(got) != want { failures.append("tools/list: \(what): \(json(got)), expected \(want)") }
        }
        expect(speak["_meta"], #"{"anthropic/alwaysLoad":true}"#, "speak._meta")
        expect(speak["annotations"],
               #"{"destructiveHint":false,"idempotentHint":false,"openWorldHint":false,"readOnlyHint":false,"title":"Speak"}"#,
               "speak.annotations")
        let listVoices = tools.first { ($0["name"] as? String) == "list_voices" }
        expect(listVoices?["annotations"],
               #"{"destructiveHint":false,"idempotentHint":true,"openWorldHint":false,"readOnlyHint":true,"title":"List voices"}"#,
               "list_voices.annotations")
    } else {
        failures.append("tools/list: expected speak tool in .json outcome")
    }

    // tools/call speak (text + voice) → .speak side effect. A speed from an older hook or client is
    // accepted and ignored; a Kokoro id from a per-project override passes as given — the router
    // maps it to the closest Pocket voice where it is spoken.
    switch req(#"{"jsonrpc":"2.0","id":4,"method":"tools/call","params":{"name":"speak","arguments":{"text":"hello there","voice":"af_bella","speed":1.25}}}"#) {
    case let .speak(response, text, voice):
        if text != "hello there" { failures.append("tools/call: text not passed through") }
        if voice != "af_bella" { failures.append("tools/call: voice not passed through") }
        if let r = decode(response)?["result"] as? [String: Any] {
            if (r["isError"] as? Bool) != false { failures.append("tools/call: isError should be false") }
            if ((r["content"] as? [[String: Any]])?.first?["type"] as? String) != "text" { failures.append("tools/call: content[0].type != \"text\"") }
        } else { failures.append("tools/call: response not decodable") }
    default:
        failures.append("tools/call(speak): expected .speak outcome")
    }

    // A client that sends `from` all the same: it is no part of what is said or answered.
    if case let .speak(response, text, voice) = req(#"{"jsonrpc":"2.0","id":43,"method":"tools/call","params":{"name":"speak","arguments":{"text":"hello there","from":"atlas"}}}"#) {
        if text != "hello there" || voice != nil || String(decoding: response, as: UTF8.self).contains("atlas") {
            failures.append("tools/call: `from` must be ignored, got text \(text.debugDescription), voice \(voice ?? "nil"), answer \(String(decoding: response, as: UTF8.self))")
        }
    } else {
        failures.append("tools/call(with from): expected .speak outcome")
    }

    // Muted (#51): speak plays nothing and TELLS the model, so it neither retries nor claims
    // it spoke. A success, not an error — muting is the user's choice, not a failure.
    switch server.handle(Data(#"{"jsonrpc":"2.0","id":40,"method":"tools/call","params":{"name":"speak","arguments":{"text":"hello"}}}"#.utf8), isMuted: true) {
    case .speak:
        failures.append("tools/call(muted): must not produce a .speak side effect")
    case let .json(data):
        let r = decode(data)?["result"] as? [String: Any]
        if (r?["isError"] as? Bool) != false { failures.append("tools/call(muted): isError should be false") }
        let text = (r?["content"] as? [[String: Any]])?.first?["text"] as? String ?? ""
        if !text.contains("muted") { failures.append("tools/call(muted): result should say replies are muted, got \(text.debugDescription)") }
    case .accepted, .notSpoken:
        failures.append("tools/call(muted): expected a .json result")
    }

    // Not ready (the voice's model downloading, failed, resting…) or a language with no voice:
    // `speak` says so in the muted message's shape instead of "Speaking.", plays nothing, and hands
    // the HTTP layer the voice and text (it starts the model's fetch). The app decides the message
    // from the voice the call names (nil = the user's) and the text.
    var asked: [(String?, String)] = []
    let notReady = server.handle(
        Data(#"{"jsonrpc":"2.0","id":42,"method":"tools/call","params":{"name":"speak","arguments":{"text":"Hallo zusammen.","voice":"POCKET:de:jane"}}}"#.utf8),
        notSpoken: { voice, text in asked.append((voice, text)); return "Not spoken: the German voice is still downloading. Do not retry; reply in text only." })
    switch notReady {
    case let .notSpoken(response, text, voice):
        let r = decode(response)?["result"] as? [String: Any]
        let said = (r?["content"] as? [[String: Any]])?.first?["text"] as? String ?? ""
        if !said.hasPrefix("Not spoken: the German voice") { failures.append("tools/call(not ready): result should carry the app's message, got \(said.debugDescription)") }
        if (r?["isError"] as? Bool) != false { failures.append("tools/call(not ready): isError should be false") }
        if text != "Hallo zusammen." || voice != "pocket:de:jane" { failures.append("tools/call(not ready): text/voice not handed on (\(text), \(voice ?? "nil"))") }
    default:
        failures.append("tools/call(not ready): expected .notSpoken")
    }
    if asked.count != 1 || asked.first?.0 != "pocket:de:jane" || asked.first?.1 != "Hallo zusammen." {
        failures.append("tools/call(not ready): notSpoken should be asked once with the validated voice and the text")
    }
    // Ready: notSpoken answers nil and the call speaks as before.
    if case .speak = server.handle(Data(#"{"jsonrpc":"2.0","id":43,"method":"tools/call","params":{"name":"speak","arguments":{"text":"hi"}}}"#.utf8),
                                   notSpoken: { _, _ in nil }) {} else {
        failures.append("tools/call(ready): expected .speak")
    }
    // Muted wins over not ready, and the readiness isn't even asked.
    var askedWhileMuted = false
    if case .json = server.handle(Data(#"{"jsonrpc":"2.0","id":44,"method":"tools/call","params":{"name":"speak","arguments":{"text":"hi"}}}"#.utf8),
                                  isMuted: true, notSpoken: { _, _ in askedWhileMuted = true; return "x" }) {} else {
        failures.append("tools/call(muted, not ready): expected the muted .json result")
    }
    if askedWhileMuted { failures.append("tools/call(muted): readiness asked although muted") }
    // ...but only speak is muted: list_voices still answers.
    if case .speak = server.handle(Data(#"{"jsonrpc":"2.0","id":41,"method":"tools/call","params":{"name":"list_voices","arguments":{}}}"#.utf8), isMuted: true) {
        failures.append("tools/call(muted list_voices): unexpected .speak")
    }

    // Pocket voice ids pass validation canonically; an unknown Pocket name does not.
    if MCPServer.validVoiceID("pocket:Heart") != "pocket:heart" { failures.append("validVoiceID: pocket:Heart should canonicalize to pocket:heart") }
    if MCPServer.validVoiceID(" pocket:vera ") != "pocket:vera" { failures.append("validVoiceID: pocket:vera") }
    if MCPServer.validVoiceID("pocket:nobody") != nil { failures.append("validVoiceID: unknown pocket voice should be rejected") }
    if MCPServer.validVoiceID("POCKET:De:Jane") != "pocket:de:jane" { failures.append("validVoiceID: pocket:de:jane canonical") }
    if MCPServer.validVoiceID("pocket:pl:jane") != nil { failures.append("validVoiceID: no Polish model, rejected") }
    // Whitespace inside an id goes too, as the hook and Pi strip it: the nudge for "pocket: de:jane"
    // says German, so German jane must speak it, not the global voice.
    if MCPServer.validVoiceID("pocket: de:jane") != "pocket:de:jane" { failures.append("validVoiceID: inner whitespace") }
    if MCPServer.validVoiceID("pocket:\tvera") != "pocket:vera" { failures.append("validVoiceID: inner tab") }
    // Removed engines' ids (3 Nov 2026) still pass, normalized but unmapped, for the router to map.
    if MCPServer.validVoiceID("af_heart") != "af_heart" { failures.append("validVoiceID: a Kokoro id passes unmapped") }
    if MCPServer.validVoiceID("af_ heart") != "af_heart" { failures.append("validVoiceID: a Kokoro id with inner whitespace") }
    if MCPServer.validVoiceID(" supertonic:nl:F1 ") != "supertonic:nl:f1" { failures.append("validVoiceID: a Supertonic id passes unmapped") }

    // tools/call speak without voice → nil (handler must not invent one).
    switch req(#"{"jsonrpc":"2.0","id":5,"method":"tools/call","params":{"name":"speak","arguments":{"text":"hi"}}}"#) {
    case let .speak(_, text, voice):
        if text != "hi" { failures.append("tools/call(no voice): text wrong") }
        if voice != nil { failures.append("tools/call(no voice): voice should be nil") }
    default:
        failures.append("tools/call(no voice): expected .speak outcome")
    }

    // tools/call speak with a persona/display voice name → ignore it so playback falls back to
    // the user's configured voice instead of forwarding an invalid synthesis voice.
    switch req(#"{"jsonrpc":"2.0","id":6,"method":"tools/call","params":{"name":"speak","arguments":{"text":"hello","voice":"British English"}}}"#) {
    case let .speak(_, text, voice):
        if text != "hello" { failures.append("tools/call(display voice): text wrong") }
        if voice != nil { failures.append("tools/call(display voice): voice should be nil") }
    default:
        failures.append("tools/call(display voice): expected .speak outcome")
    }
    switch req(#"{"jsonrpc":"2.0","id":7,"method":"tools/call","params":{"name":"speak","arguments":{"text":"hello","voice":"british_english"}}}"#) {
    case let .speak(_, _, voice):
        if voice != nil { failures.append("tools/call(display voice slug): voice should be nil") }
    default:
        failures.append("tools/call(display voice slug): expected .speak outcome")
    }
    switch req(#"{"jsonrpc":"2.0","id":8,"method":"tools/call","params":{"name":"speak","arguments":{"text":"hello","voice":"12_voice"}}}"#) {
    case let .speak(_, _, voice):
        if voice != nil { failures.append("tools/call(invalid voice prefix): voice should be nil") }
    default:
        failures.append("tools/call(invalid voice prefix): expected .speak outcome")
    }

    // tools/call speak with missing text → tool error, and crucially NOT a playback.
    switch req(#"{"jsonrpc":"2.0","id":9,"method":"tools/call","params":{"name":"speak","arguments":{}}}"#) {
    case let .json(data):
        if ((decode(data)?["result"] as? [String: Any])?["isError"] as? Bool) != true { failures.append("tools/call(missing text): expected isError true") }
    case .speak, .notSpoken:
        failures.append("tools/call(missing text): must NOT play")
    case .accepted:
        failures.append("tools/call(missing text): expected .json error")
    }

    // Blank text is no text: "Speaking." would be untrue.
    if case .speak = req(#"{"jsonrpc":"2.0","id":14,"method":"tools/call","params":{"name":"speak","arguments":{"text":" \n"}}}"#) {
        failures.append("tools/call(blank text): must NOT play")
    }

    // tools/call unknown tool → tool error.
    switch req(#"{"jsonrpc":"2.0","id":10,"method":"tools/call","params":{"name":"nope","arguments":{"text":"x"}}}"#) {
    case let .json(data):
        if ((decode(data)?["result"] as? [String: Any])?["isError"] as? Bool) != true { failures.append("tools/call(unknown tool): expected isError true") }
    default:
        failures.append("tools/call(unknown tool): expected .json error")
    }

    // unknown method → JSON-RPC error -32601, id echoed.
    if case let .json(data) = req(#"{"jsonrpc":"2.0","id":11,"method":"resources/list","params":{}}"#),
       let r = decode(data) {
        if (r["id"] as? Int) != 11 { failures.append("unknown method: id not echoed") }
        if ((r["error"] as? [String: Any])?["code"] as? Int) != -32601 { failures.append("unknown method: code != -32601") }
    } else {
        failures.append("unknown method: expected .json error")
    }

    // Malformed JSON body → parse error -32700.
    if case let .json(data) = req("not json"),
       let err = decode(data)?["error"] as? [String: Any] {
        if (err["code"] as? Int) != -32700 { failures.append("malformed: code != -32700") }
    } else {
        failures.append("malformed: expected .json parse error")
    }

    // tools/list → advertises `list_voices`
    if case let .json(data) = req(#"{"jsonrpc":"2.0","id":12,"method":"tools/list","params":{}}"#),
       let result = decode(data)?["result"] as? [String: Any],
       let tools = result["tools"] as? [[String: Any]],
       let listVoices = tools.first(where: { ($0["name"] as? String) == "list_voices" }) {
        let schema = listVoices["inputSchema"] as? [String: Any]
        if schema?["properties"] == nil { failures.append("tools/list: list_voices inputSchema properties missing") }
    } else {
        failures.append("tools/list: expected list_voices tool in .json outcome")
    }

    // tools/call list_voices → returns the serialized voices list with correct cached state
    let mockIsCached: (String) -> Bool = { $0 == "pocket:heart" }
    switch server.handle(Data(#"{"jsonrpc":"2.0","id":13,"method":"tools/call","params":{"name":"list_voices"}}"#.utf8), isVoiceCached: mockIsCached) {
    case let .json(data):
        if let r = decode(data)?["result"] as? [String: Any],
           let content = r["content"] as? [[String: Any]],
           let text = content.first?["text"] as? String,
           let bodyData = text.data(using: .utf8),
           let voicesObj = (try? JSONSerialization.jsonObject(with: bodyData)) as? [String: Any],
           let voicesList = voicesObj["voices"] as? [[String: Any]] {
            // Pocket's 12: six English, jane in six more languages.
            if voicesList.count != TTSVoiceRegistry.allVoices.count { failures.append("list_voices tool: expected every registry voice (\(TTSVoiceRegistry.allVoices.count)), got \(voicesList.count)") }
            if !voicesList.contains(where: { ($0["id"] as? String) == "pocket:nl:jane" && ($0["language"] as? String) == "Dutch" }) {
                failures.append("list_voices tool: missing the Dutch pocket:nl:jane voice")
            }
            if voicesList.contains(where: { (($0["id"] as? String) ?? "").hasPrefix("supertonic:") || ($0["id"] as? String) == "af_heart" }) {
                failures.append("list_voices tool: lists a removed engine's voice")
            }
            if let heart = voicesList.first(where: { ($0["id"] as? String) == "pocket:heart" }) {
                if (heart["cached"] as? Bool) != true { failures.append("list_voices tool: pocket:heart cached should be true") }
            } else { failures.append("list_voices tool: missing pocket:heart") }
            if let jane = voicesList.first(where: { ($0["id"] as? String) == "pocket:jane" }) {
                if (jane["cached"] as? Bool) != false { failures.append("list_voices tool: pocket:jane cached should be false") }
            } else { failures.append("list_voices tool: missing pocket:jane") }
        } else { failures.append("list_voices tool: invalid response shape") }
    default:
        failures.append("list_voices tool: expected .json outcome")
    }

    // An id that is no finite number: JSONSerialization reads -1e309 as minus infinity, and raises an
    // Objective-C exception when it is to write one. `try?` does not catch that, so one such request ended
    // the whole app. Without the guard in `encode` this check does not fail: it ends the test runner.
    for id in ["-1e309", "[-1e400]", #"{"a":[-1e400]}"#] {
        for method in ["ping", "no/such/method"] {
            guard case let .json(data) = req(#"{"jsonrpc":"2.0","id":\#(id),"method":"\#(method)"}"#), let r = decode(data),
                  r["id"] is NSNull, ((r["error"] as? [String: Any])?["code"] as? Int) == -32603 else {
                failures.append("\(method) with the id \(id): expected the answer \"Internal error\" (-32603) with the id null")
                continue
            }
        }
    }
    // Every other id comes back as it was sent, a very large one too.
    for id in ["0", "-7", "1.5", #""x""#, "null", "true", "123456789012345678901234567890", "-1e308", #"["a",1]"#] {
        guard case let .json(data) = req(#"{"jsonrpc":"2.0","id":\#(id),"method":"ping"}"#), let r = decode(data), r["result"] != nil,
              let sent = decode(Data(#"{"id":\#(id)}"#.utf8))?["id"] as? NSObject, sent.isEqual(r["id"]) else {
            failures.append("ping with the id \(id): the id must come back as it was sent")
            continue
        }
    }

    return failures
}
