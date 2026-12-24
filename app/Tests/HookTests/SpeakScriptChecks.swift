import Foundation

/// `scripts/speak.sh`, run with stubbed `curl` and `afplay`: README's TTS troubleshooting step.
///
/// Before 2.1.1 it was silent and exited 0 whatever happened: a 500 from the server (Pocket can't
/// say the text, e.g. its model still downloading) was saved as the .wav and afplay's error hidden;
/// no server, no jq, the same. And `mktemp /tmp/tts_XXXXXX.wav` is a fixed name on macOS (only
/// trailing Xs are replaced), so one leftover file (an empty text, a Ctrl+C) made every later run
/// fail, silently. These checks hold: exit 1 with a reason on stderr when nothing is spoken, exit 0
/// when the clip played, no temp file left behind, runs that keep working after a leftover, and
/// the bundled jq used when the system has none.
func speakScriptFailures() -> [String] {
    var failures: [String] = []
    let script = Hook.repoRoot.appendingPathComponent("scripts").appendingPathComponent("speak.sh")
    let env = SpeakEnv()
    defer { env.cleanup() }

    // Played: exit 0, afplay got the server's bytes, nothing left in TMPDIR.
    var r = env.run(script, curl: "ok")
    if r.exit != 0 { failures.append("speak.sh [200]: exit \(r.exit), expected 0 (stderr: \(r.stderr))") }
    if !env.afplayLog().contains("FAKEWAV") { failures.append("speak.sh [200]: afplay did not get the server's audio") }
    if !env.tmpLeft().isEmpty { failures.append("speak.sh [200]: left \(env.tmpLeft()) in TMPDIR") }

    // A second run works too (the fixed mktemp name failed here once a file was left).
    env.reset()
    r = env.run(script, curl: "ok")
    if r.exit != 0 { failures.append("speak.sh [second run]: exit \(r.exit), expected 0 (stderr: \(r.stderr))") }

    // A leftover from the old script's fixed name, and an empty text, change nothing.
    env.reset()
    try? Data().write(to: env.tmp.appendingPathComponent("tts_XXXXXX.wav"))
    r = env.run(script, curl: "ok")
    if r.exit != 0 { failures.append("speak.sh [leftover tts_XXXXXX.wav]: exit \(r.exit), expected 0 (stderr: \(r.stderr))") }
    try? FileManager.default.removeItem(at: env.tmp.appendingPathComponent("tts_XXXXXX.wav"))
    env.reset()
    r = env.run(script, curl: "ok", text: "")
    if r.exit != 0 || !env.tmpLeft().isEmpty {
        failures.append("speak.sh [empty text]: exit \(r.exit), left \(env.tmpLeft()); expected exit 0 and nothing left")
    }

    // Not spoken: exit 1, the reason on stderr, afplay never handed the error body, nothing left.
    let notSpoken: [(label: String, curl: String, afplayRC: Int32, want: String)] = [
        ("500", "500", 0, "HTTP 500"),
        ("server down", "down", 0, "no answer from"),
        ("afplay fails", "ok", 1, "afplay could not play"),
    ]
    for c in notSpoken {
        env.reset()
        r = env.run(script, curl: c.curl, afplayRC: c.afplayRC)
        if r.exit != 1 { failures.append("speak.sh [\(c.label)]: exit \(r.exit), expected 1") }
        if !r.stderr.contains("speak.sh: not spoken:") || !r.stderr.contains(c.want) {
            failures.append("speak.sh [\(c.label)]: stderr \(r.stderr.debugDescription) does not say \(c.want.debugDescription)")
        }
        if c.curl != "ok" && !env.afplayLog().isEmpty {
            failures.append("speak.sh [\(c.label)]: afplay was run on a reply that is not audio")
        }
        if !env.tmpLeft().isEmpty { failures.append("speak.sh [\(c.label)]: left \(env.tmpLeft()) in TMPDIR") }
    }

    // The stored port, and 8000 for anything the app could not have stored.
    let support = env.root.appendingPathComponent("Library/Application Support/OpenWhisperer")
    try? FileManager.default.createDirectory(at: support, withIntermediateDirectories: true)
    for (stored, want) in [("9123\n", 9123), ("80", 8000), ("70000", 8000), ("123456", 8000), ("80a0", 8000)] {
        try? stored.write(to: support.appendingPathComponent("tts_port"), atomically: true, encoding: .utf8)
        env.reset()
        _ = env.run(script, curl: "ok")
        if !env.curlLog().contains("http://localhost:\(want)/v1/audio/speech") {
            failures.append("speak.sh [tts_port \(stored.debugDescription)]: expected port \(want), curl got \(env.curlLog().debugDescription)")
        }
    }

    // No jq on PATH: the app's bundled one (Resources/jq, next to scripts/) is used; without it,
    // exit 1 and say so. Skipped when this Mac has no jq to stand in for the bundled one.
    if let jq = SpeakEnv.which("jq") {
        let resources = env.root.appendingPathComponent("Resources")
        let bundledScript = resources.appendingPathComponent("scripts").appendingPathComponent("speak.sh")
        try? FileManager.default.createDirectory(at: bundledScript.deletingLastPathComponent(),
                                                 withIntermediateDirectories: true)
        try? FileManager.default.copyItem(at: script, to: bundledScript)
        env.reset()
        r = env.run(bundledScript, curl: "ok", jqOnPath: false)
        if r.exit != 1 || !r.stderr.contains("jq not found") {
            failures.append("speak.sh [no jq anywhere]: exit \(r.exit), stderr \(r.stderr.debugDescription); expected exit 1 naming jq")
        }
        try? FileManager.default.createSymbolicLink(atPath: resources.appendingPathComponent("jq").path,
                                                    withDestinationPath: jq)
        env.reset()
        r = env.run(bundledScript, curl: "ok", jqOnPath: false)
        if r.exit != 0 || !env.curlLog().contains(#""input": "hello""#) {
            failures.append("speak.sh [bundled jq]: exit \(r.exit), curl got \(env.curlLog().debugDescription); expected the bundled jq to build the request")
        }
    }
    return failures
}

/// A temp root with stub `curl`/`afplay`, a TMPDIR to watch, and a jq-free tools dir.
private final class SpeakEnv {
    let root: URL
    let tmp: URL
    private let bin: URL
    private let tools: URL
    private let fm = FileManager.default

    init() {
        root = fm.temporaryDirectory.appendingPathComponent("owspeak-\(UUID().uuidString)")
        tmp = root.appendingPathComponent("tmp")
        bin = root.appendingPathComponent("bin")
        tools = root.appendingPathComponent("tools")
        for d in [tmp, bin, tools] { try? fm.createDirectory(at: d, withIntermediateDirectories: true) }
        // curl: records its arguments, answers per STUB_CURL like the real one with -o/-w.
        write("curl", """
            #!/bin/bash
            out=""; prev=""
            for a in "$@"; do [ "$prev" = "-o" ] && out="$a"; prev="$a"; done
            printf '%s\\n' "$*" >> "\(root.path)/curl.log"
            case "$STUB_CURL" in
              ok)   printf 'RIFF....WAVEfmt FAKEWAV' > "$out"; printf 200 ;;
              500)  printf '{"error":"TTS generation failed"}' > "$out"; printf 500 ;;
              down) printf 000; exit 7 ;;
            esac
            """)
        // afplay: logs what it was handed, exits STUB_AFPLAY_RC.
        write("afplay", """
            #!/bin/bash
            f="${@: -1}"
            [ -f "$f" ] && cat "$f" >> "\(root.path)/afplay.log"
            exit "${STUB_AFPLAY_RC:-0}"
            """)
        // The external tools speak.sh needs, without jq (for the no-jq cases).
        for t in ["/usr/bin/tr", "/usr/bin/dirname", "/usr/bin/mktemp", "/usr/bin/head", "/bin/cat", "/bin/rm"] {
            try? fm.createSymbolicLink(atPath: tools.appendingPathComponent((t as NSString).lastPathComponent).path,
                                       withDestinationPath: t)
        }
    }

    private func write(_ name: String, _ body: String) {
        let url = bin.appendingPathComponent(name)
        try? (body + "\n").write(to: url, atomically: true, encoding: .utf8)
        try? fm.setAttributes([.posixPermissions: 0o755], ofItemAtPath: url.path)
    }

    struct Result { let exit: Int32; let stderr: String }

    func run(_ script: URL, curl: String, afplayRC: Int32 = 0, text: String = "hello",
             jqOnPath: Bool = true) -> Result {
        let proc = Process()
        proc.executableURL = URL(fileURLWithPath: "/bin/bash")
        proc.arguments = [script.path]
        proc.environment = [
            "HOME": root.path, "TMPDIR": tmp.path, "LANG": "en_US.UTF-8",
            "PATH": jqOnPath ? "\(bin.path):/usr/bin:/bin:/opt/homebrew/bin" : "\(bin.path):\(tools.path)",
            "STUB_CURL": curl, "STUB_AFPLAY_RC": String(afplayRC),
        ]
        let inPipe = Pipe(), errPipe = Pipe()
        proc.standardInput = inPipe
        proc.standardOutput = Pipe()
        proc.standardError = errPipe
        do { try proc.run() } catch { return Result(exit: -1, stderr: "RUN ERROR: \(error)") }
        inPipe.fileHandleForWriting.write(Data(text.utf8))
        try? inPipe.fileHandleForWriting.close()
        let err = errPipe.fileHandleForReading.readDataToEndOfFile()
        proc.waitUntilExit()
        return Result(exit: proc.terminationStatus, stderr: String(data: err, encoding: .utf8) ?? "")
    }

    func afplayLog() -> String { (try? String(contentsOf: root.appendingPathComponent("afplay.log"), encoding: .utf8)) ?? "" }
    func curlLog() -> String { (try? String(contentsOf: root.appendingPathComponent("curl.log"), encoding: .utf8)) ?? "" }
    func tmpLeft() -> [String] { (try? fm.contentsOfDirectory(atPath: tmp.path)) ?? [] }

    /// Clears the logs between runs (TMPDIR is left as is: a run must leave it empty).
    func reset() {
        try? fm.removeItem(at: root.appendingPathComponent("afplay.log"))
        try? fm.removeItem(at: root.appendingPathComponent("curl.log"))
    }

    func cleanup() { try? fm.removeItem(at: root) }

    static func which(_ name: String) -> String? {
        for dir in ["/usr/bin", "/opt/homebrew/bin", "/usr/local/bin"] {
            let p = "\(dir)/\(name)"
            if FileManager.default.isExecutableFile(atPath: p) { return p }
        }
        return nil
    }
}
