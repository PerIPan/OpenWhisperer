import Foundation
import OpenWhispererKit

/// What each voice id means, across the three places that read one:
///
/// - the app (Kit): `VoiceMigration.pocketID(forLegacy:)` maps a Kokoro or Supertonic-3 id to the
///   Pocket voice that now speaks it, `VoicePersona.forVoice` says which persona Settings shows,
///   and `TTSVoiceRouter.route` which reply language a voice carries;
/// - `hooks/voice-shared.sh`: `pocket_voice()`, `voice_persona_key()` and `resolve_language_line()`
///   decide what the model is told;
/// - `pi/openwhisperer.ts`: `resolveFlavor()` and `resolveLanguageLine()`, Pi's copy of both.
///
/// Owner, 3 Nov 2026: Pocket TTS is the only engine. A per-project `OW_TTS_VOICE` can still name a
/// Kokoro or Supertonic-3 voice; the app speaks it in the closest Pocket voice, so the nudge must
/// describe that voice. Without this check the hook could tell the model "write in Polish" for an
/// id Heart now speaks, or call a voice British that is now American Heart — and the existing
/// parity checks, which compare the maps' *arms*, would not notice, because the drift is in which
/// arm an id reaches.
///
/// The Pi half runs the extension's own functions in node (types stripped, its imports stubbed),
/// so it compares behaviour, not text. Skipped when node is not on PATH, like the syntax gate.
func voiceIDParityFailures() -> [String] {
    var failures: [String] = []
    let shared = Hook.hooksDir.appendingPathComponent("voice-shared.sh")
    let ext = Hook.repoRoot.appendingPathComponent("pi").appendingPathComponent("openwhisperer.ts")

    let ids: [String] = [
        "", "pocket:heart", "pocket:jane", "pocket:eve", "pocket:michael", "pocket:vera", "pocket:alba",
        "pocket:es:jane", "pocket:it:jane", "pocket:pt:jane", "pocket:nl:jane", "pocket:de:jane", "pocket:fr:jane",
        "POCKET:DE:Jane", "Pocket:Vera", "pocket:de:heart", "pocket:xx:jane", "pocket:en:jane", "pocket:nobody",
        "af_heart", "af_bella", "am_adam", "bf_emma", "bm_george", "ef_dora", "em_alex", "ff_siwis",
        "hf_alpha", "hm_omega", "if_sara", "im_nicola", "jf_alpha", "jm_kumo", "pf_dora", "pm_alex",
        "zf_xiaobei", "zm_yunxi", "AF_Heart", "af_v0_bella",
        "supertonic:nl:F1", "supertonic:de:M1", "supertonic:es:F2", "supertonic:it:M3", "supertonic:pt:F1",
        "supertonic:fr:M5", "supertonic:en:F1", "supertonic:en:M2", "supertonic:pl:F1", "supertonic:ru:M1",
        "supertonic:ko:F3", "supertonic:ja:M1", "supertonic:vi", "supertonic:DE:m1", "SUPERTONIC:uk:M4",
        "supertonic:deu:F1", "supertonic:1x:F1", "supertonic:",
        "xyz", "a_b", "af_", "af-heart", "afheart", "af_he-art", "american",
        // Whitespace inside an id: all three strip all of it (the hook with `tr -d '[:space:]'`,
        // Pi with `/\s+/g`), so "pocket: de:jane" is German jane everywhere, not only in the nudge.
        "pocket: de:jane", "pocket:de :jane", " pocket : fr : jane ", "pocket:\tvera", "af_ heart", "a f_bella",
        "supertonic: pl:F1", "supertonic:de: M1", "pocket:hea rt",
    ]

    // 1. The hook's mapping and persona key, against the Kit's. The mapping must name the voice
    //    the app speaks the id in (a stored Kokoro or Supertonic-3 id mapped, a Pocket id as it
    //    is), or no voice when the app has none for it (then both fall back to Heart).
    for id in ids {
        let kitVoice = PocketTTS.voice(forID: VoiceMigration.pocketID(forLegacy: id) ?? id)?.id
        let hookID = bash(shared, "pocket_voice", id)
        let hookVoice = PocketTTS.voice(forID: hookID)?.id
        if hookVoice != kitVoice {
            failures.append("pocket_voice('\(id)') = '\(hookID)', the app speaks \(kitVoice ?? "no voice of its own")")
        }
        // The `speak` tool and /v1/audio/* take the id through `MCPServer.validVoiceID`; an id the
        // hook gives a voice must reach that voice there too, or the nudge describes one voice
        // while the global voice speaks.
        if let kitVoice {
            let spoken = MCPServer.validVoiceID(id).map { TTSVoiceRouter.voice(for: $0).id }
            if spoken != kitVoice {
                failures.append("MCPServer.validVoiceID('\(id)') = \(MCPServer.validVoiceID(id) ?? "nil (the global voice speaks)"), but the id names \(kitVoice)")
            }
        }
        let kitKey = VoicePersona.forVoice(id)?.prefix.map(String.init) ?? ""
        let hookKey = bash(shared, "voice_persona_key", id)
        if hookKey != kitKey {
            failures.append("persona key for '\(id)': hook gives '\(hookKey)', Settings (VoicePersona.forVoice) shows '\(kitKey)'")
        }
    }

    // 2. The hook's reply-language line, against the language the app speaks the voice in.
    let sandbox = Hook.Sandbox()
    defer { sandbox.cleanup() }
    for id in ids {
        let line = bash(shared, "resolve_language_line", nil, env: ["OW_TTS_VOICE": id, "HOME": sandbox.home.path])
        let expected = TTSVoiceRouter.route(id).language.flatMap { code in
            TTSVoiceRegistry.groups.first { $0.voices.contains { TTSVoiceRouter.route($0.id).language == code } }?.name
        }
        if let expected {
            if !line.contains("in \(expected) by default") {
                failures.append("resolve_language_line for '\(id)': the app speaks it in \(expected), the hook says '\(line)'")
            }
        } else if !line.isEmpty {
            failures.append("resolve_language_line for '\(id)': the app speaks it in English (or the default voice), the hook says '\(line)'")
        }
    }

    // 3. Pi against the hook, for the same ids: persona line and language line, byte for byte
    //    (Pi's tool is `openwhisperer_speak`, the hook's `speak`).
    switch piLines(ext, ids: ids, home: sandbox.home) {
    case .skipped:
        break
    case .failed(let why):
        failures.append("pi/openwhisperer.ts could not be run in node: \(why)")
    case .lines(let pi):
        for id in ids {
            let hook = bash(shared, "resolve_flavor", nil, env: ["OW_TTS_VOICE": id, "HOME": sandbox.home.path])
                + "|" + bash(shared, "resolve_language_line", nil, env: ["OW_TTS_VOICE": id, "HOME": sandbox.home.path])
            let piLine = (pi[id] ?? "<missing>").replacingOccurrences(of: "`openwhisperer_speak`", with: "`speak`")
            if piLine != hook {
                failures.append("Pi and the hook disagree for OW_TTS_VOICE='\(id)':\n  hook: \(hook)\n  Pi:   \(piLine)")
            }
        }
    }
    return failures
}

/// Source the hook's shared script and run one of its functions; stdout without a trailing newline.
private func bash(_ shared: URL, _ function: String, _ arg: String?, env extra: [String: String] = [:]) -> String {
    let proc = Process()
    proc.executableURL = URL(fileURLWithPath: "/bin/bash")
    proc.arguments = ["-c", "source \"$1\"; shift; \(function) \"$@\"", "_", shared.path] + (arg.map { [$0] } ?? [])
    var env = ["PATH": "/usr/bin:/bin", "LANG": "en_US.UTF-8", "HOME": NSTemporaryDirectory()]
    for (k, v) in extra { env[k] = v }
    proc.environment = env
    let out = Pipe()
    proc.standardOutput = out
    proc.standardError = FileHandle.nullDevice
    guard (try? proc.run()) != nil else { return "<bash failed to start>" }
    let data = out.fileHandleForReading.readDataToEndOfFile()
    proc.waitUntilExit()
    var text = String(data: data, encoding: .utf8) ?? ""
    while text.hasSuffix("\n") { text.removeLast() }
    return text
}

/// Evaluates the Pi extension as a module (types stripped by node, its three packages stubbed) and
/// returns `resolveFlavor() + "|" + resolveLanguageLine()` per id. Nil when node is absent or too
/// old to strip types — the same condition the syntax gate in `PiNudgeParityChecks` skips on.
private let piHarness = """
    const { stripTypeScriptTypes } = require("node:module");
    if (typeof stripTypeScriptTypes !== "function") process.exit(0);
    const vm = require("node:vm");
    const src = require("node:fs").readFileSync(process.argv[1], "utf8");
    const ids = JSON.parse(process.argv[2]);
    const js = stripTypeScriptTypes(src) +
      "\\nexport { resolveFlavor as __flavor, resolveLanguageLine as __language };\\n";
    (async () => {
      const mod = new vm.SourceTextModule(js, { identifier: "openwhisperer.ts" });
      await mod.link(async (specifier) => {
        const exports = specifier.startsWith("node:")
          ? require(specifier)
          : { Type: { Object: () => ({}), String: () => ({}) }, Text: class {} };
        const names = Object.keys(exports);
        return new vm.SyntheticModule(names, function () {
          for (const n of names) this.setExport(n, exports[n]);
        });
      });
      await mod.evaluate();
      const out = {};
      for (const id of ids) {
        process.env.OW_TTS_VOICE = id;
        out[id] = mod.namespace.__flavor() + "|" + mod.namespace.__language();
      }
      process.stdout.write(JSON.stringify(out));
    })().catch((e) => { console.error(String(e && e.stack || e)); process.exit(3); });
    """

private enum PiRun {
    case skipped
    case failed(String)
    case lines([String: String])
}

private func piLines(_ ext: URL, ids: [String], home: URL) -> PiRun {
    guard let idsJSON = try? JSONSerialization.data(withJSONObject: ids),
          let idsArg = String(data: idsJSON, encoding: .utf8) else { return .failed("ids did not encode") }
    let proc = Process()
    proc.executableURL = URL(fileURLWithPath: "/usr/bin/env")
    proc.arguments = ["node", "--experimental-vm-modules", "--no-warnings", "-e", piHarness, ext.path, idsArg]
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
        guard let lines = (try? JSONSerialization.jsonObject(with: data)) as? [String: String] else {
            return .failed("its output was not a JSON object of strings")
        }
        return .lines(lines)
    default:
        return .failed("node exit \(proc.terminationStatus): \(errText.split(separator: "\n").prefix(4).joined(separator: " / "))")
    }
}
