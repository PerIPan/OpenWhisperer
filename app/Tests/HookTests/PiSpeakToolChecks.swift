import Foundation

/// Pi's `openwhisperer_speak` tool, run in node against a stubbed server: what it tells the model.
///
/// `/v1/audio/play` answers `{"status":"not_spoken","message":…}` when a reply can't be spoken now
/// (the voice's model downloading or failed, or a language Pocket TTS has no voice for). The tool
/// must pass that message on — the `speak` MCP tool's answer — and not claim "Speaking.". Before,
/// it never read the response at all. Skipped when node is not on PATH or too old to strip types,
/// like the other Pi checks.
func piSpeakToolFailures() -> [String] {
    var failures: [String] = []
    let ext = Hook.repoRoot.appendingPathComponent("pi").appendingPathComponent("openwhisperer.ts")
    let sandbox = Hook.Sandbox()
    defer { sandbox.cleanup() }

    let notSpoken = "Not spoken: the German voice is still downloading (120 of 219 MB). Do not retry; reply in text only."
    let cases: [(label: String, reply: String, want: String)] = [
        ("not spoken", #"{"status":"not_spoken","message":"\#(notSpoken)"}"#, notSpoken),
        ("accepted", #"{"status":"accepted"}"#, "Speaking."),
        ("no JSON body (an older app)", "", "Speaking."),
    ]
    for c in cases {
        switch piSpeak(ext, serverReply: c.reply, home: sandbox.home) {
        case .skipped:
            return failures
        case .failed(let why):
            failures.append("Pi speak tool [\(c.label)]: could not run in node: \(why)")
        case .said(let text):
            if text != c.want {
                failures.append("Pi speak tool [\(c.label)]: told the model \(text.debugDescription), expected \(c.want.debugDescription)")
            }
        }
    }
    return failures
}

private enum PiSpeak {
    case skipped
    case failed(String)
    case said(String)
}

/// Loads the extension (types stripped, its three packages stubbed), registers it with a fake Pi,
/// replaces `fetch` with one answering `serverReply`, and calls the speak tool once.
private let piSpeakHarness = """
    const { stripTypeScriptTypes } = require("node:module");
    if (typeof stripTypeScriptTypes !== "function") process.exit(0);
    const vm = require("node:vm");
    const src = require("node:fs").readFileSync(process.argv[1], "utf8");
    const serverReply = process.argv[2];
    (async () => {
      const context = vm.createContext({ process, console, fetch: async () => ({
        json: async () => JSON.parse(serverReply),
      }) });
      const mod = new vm.SourceTextModule(stripTypeScriptTypes(src), { identifier: "openwhisperer.ts", context });
      await mod.link(async (specifier) => {
        const exports = specifier.startsWith("node:")
          ? require(specifier)
          : { Type: { Object: () => ({}), String: () => ({}) }, Text: class {} };
        const names = Object.keys(exports);
        return new vm.SyntheticModule(names, function () {
          for (const n of names) this.setExport(n, exports[n]);
        }, { context });
      });
      await mod.evaluate();
      let tool;
      mod.namespace.default({ registerTool: (t) => { tool = t; }, on: () => {} });
      const result = await tool.execute("call-1", { text: "Hallo zusammen." });
      process.stdout.write(JSON.stringify(result.content[0].text));
    })().catch((e) => { console.error(String(e && e.stack || e)); process.exit(3); });
    """

private func piSpeak(_ ext: URL, serverReply: String, home: URL) -> PiSpeak {
    let proc = Process()
    proc.executableURL = URL(fileURLWithPath: "/usr/bin/env")
    proc.arguments = ["node", "--experimental-vm-modules", "--no-warnings", "-e", piSpeakHarness, ext.path, serverReply]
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
        guard let text = try? JSONSerialization.jsonObject(with: data, options: [.fragmentsAllowed]) as? String else {
            return .failed("its output was not a JSON string")
        }
        return .said(text)
    default:
        return .failed("node exit \(proc.terminationStatus): \(errText.split(separator: "\n").prefix(4).joined(separator: " / "))")
    }
}
