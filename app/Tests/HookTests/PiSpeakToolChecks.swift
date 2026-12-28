import Foundation

/// Pi's `openwhisperer_speak` tool, run in node against a stubbed server: what it tells the model.
///
/// `/v1/audio/play` answers `{"status":"not_spoken","message":…}` when a reply can't be spoken now
/// (the voice's model downloading or failed, or a language Pocket TTS has no voice for). The tool
/// must pass that message on — the `speak` MCP tool's answer — and not claim "Speaking.". Before,
/// it never read the response at all. Any answer that is not 2xx (another program holding the
/// port, a path the app does not serve) must come back as an error, never "Speaking.": before
/// 2.1.1 the status was not read, so a 501 HTML page from a foreign server read as played.
/// Skipped when node is not on PATH or too old to strip types, like the other Pi checks.
///
/// It sends the text and the voice, and no name of who speaks (`from`): asked for one, the model
/// would invent it.
func piSpeakToolFailures() -> [String] {
    var failures: [String] = []
    let ext = Hook.repoRoot.appendingPathComponent("pi").appendingPathComponent("openwhisperer.ts")
    let sandbox = Hook.Sandbox()
    defer { sandbox.cleanup() }

    let notSpoken = "Not spoken: the German voice is still downloading (120 of 219 MB). Do not retry; reply in text only."
    let failed = { (code: Int) in
        "speak failed: http://localhost:\(TestPort.answering)/v1/audio/play answered HTTP \(code). Nothing was spoken. "
            + "Do not retry; reply in text only."
    }
    let cases: [(label: String, code: Int, reply: String, want: String, isError: Bool)] = [
        ("not spoken", 200, #"{"status":"not_spoken","message":"\#(notSpoken)"}"#, notSpoken, false),
        ("accepted", 202, #"{"status":"accepted"}"#, "Speaking.", false),
        ("no JSON body (an older app)", 200, "", "Speaking.", false),
        ("404 with a JSON body", 404, #"{"error":"Not found"}"#, failed(404), true),
        ("501 HTML (another server on the port)", 501, "<html><body>Unsupported method</body></html>", failed(501), true),
    ]
    for c in cases {
        switch piSpeak(ext, status: c.code, serverReply: c.reply, home: sandbox.home) {
        case .skipped:
            return failures
        case .failed(let why):
            failures.append("Pi speak tool [\(c.label)]: could not run in node: \(why)")
        case .said(let text, let isError, let takes, let sends):
            if takes != ["text"] || sends != ["input", "voice"] {
                failures.append("Pi speak tool [\(c.label)]: takes \(takes) and sends \(sends), expected the text, and the text with its voice")
            }
            if text != c.want {
                failures.append("Pi speak tool [\(c.label)]: told the model \(text.debugDescription), expected \(c.want.debugDescription)")
            }
            if isError != c.isError {
                failures.append("Pi speak tool [\(c.label)]: isError \(isError), expected \(c.isError)")
            }
        }
    }
    return failures
}

private enum PiSpeak {
    case skipped
    case failed(String)
    /// Also what the tool takes from the model, and the keys of what it sends the app.
    case said(String, isError: Bool, takes: [String], sends: [String])
}

/// Loads the extension (types stripped, its three packages stubbed), registers it with a fake Pi,
/// replaces `fetch` with one answering `serverReply` with HTTP `status`, and calls the speak tool once.
private let piSpeakHarness = """
    const { stripTypeScriptTypes } = require("node:module");
    if (typeof stripTypeScriptTypes !== "function") process.exit(0);
    const vm = require("node:vm");
    const src = require("node:fs").readFileSync(process.argv[1], "utf8");
    const serverReply = process.argv[2];
    const status = Number(process.argv[3]);
    (async () => {
      let sent = {};
      const context = vm.createContext({ process, console, fetch: async (_url, options) => {
        sent = JSON.parse(options.body);
        return {
          ok: status >= 200 && status < 300,
          status,
          json: async () => JSON.parse(serverReply),
        };
      } });
      const mod = new vm.SourceTextModule(stripTypeScriptTypes(src), { identifier: "openwhisperer.ts", context });
      await mod.link(async (specifier) => {
        const exports = specifier.startsWith("node:")
          ? require(specifier)
          : { Type: { Object: (fields) => fields, String: () => ({}) }, Text: class {} };
        const names = Object.keys(exports);
        return new vm.SyntheticModule(names, function () {
          for (const n of names) this.setExport(n, exports[n]);
        }, { context });
      });
      await mod.evaluate();
      let tool;
      mod.namespace.default({ registerTool: (t) => { tool = t; }, on: () => {} });
      const result = await tool.execute("call-1", { text: "Hallo zusammen." });
      process.stdout.write(JSON.stringify({ text: result.content[0].text, isError: result.isError === true,
        takes: Object.keys(tool.parameters).sort(), sends: Object.keys(sent).sort() }));
    })().catch((e) => { console.error(String(e && e.stack || e)); process.exit(3); });
    """

private func piSpeak(_ ext: URL, status: Int, serverReply: String, home: URL) -> PiSpeak {
    let proc = Process()
    proc.executableURL = URL(fileURLWithPath: "/usr/bin/env")
    proc.arguments = ["node", "--experimental-vm-modules", "--no-warnings", "-e", piSpeakHarness, ext.path, serverReply, String(status)]
    var env = ProcessInfo.processInfo.environment
    env["HOME"] = home.path
    for key in ["OW_TTS_VOICE", "OW_TTS_PERSONA", "OW_TTS_LANGUAGE"] { env.removeValue(forKey: key) }
    proc.environment = env
    let out = Pipe(), err = Pipe()
    proc.standardOutput = out
    proc.standardError = err
    guard (try? proc.run()) != nil else { return .skipped }
    let data = out.fileHandleForReading.readDataToEndOfFile()
    let errText = String(data: err.fileHandleForReading.readDataToEndOfFile(), encoding: .utf8) ?? ""
    proc.waitUntilExit()
    switch proc.terminationStatus {
    case 127: return .skipped                       // no node on PATH
    case 0 where data.isEmpty: return .skipped      // node too old to strip types
    case 0:
        guard let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let text = obj["text"] as? String, let isError = obj["isError"] as? Bool,
              let takes = obj["takes"] as? [String], let sends = obj["sends"] as? [String] else {
            return .failed("its output was not {text, isError, takes, sends}")
        }
        return .said(text, isError: isError, takes: takes, sends: sends)
    default:
        return .failed("node exit \(proc.terminationStatus): \(errText.split(separator: "\n").prefix(4).joined(separator: " / "))")
    }
}
