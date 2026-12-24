import Foundation
import OpenWhispererKit

/// Shared harness for the bash-hook integration tests. Each test runs a hook script in an
/// isolated temp `HOME` (so `$HOME/Library/Application Support/OpenWhisperer` is a sandbox), then
/// asserts on exit code, stdout and the files left there. This is the Swift port of the deleted
/// pytest suite (subprocess + HOME override), kept dependency-free so it builds under Command
/// Line Tools.
enum Hook {
    /// Repo root, derived from this file's compile-time path: app/Tests/HookTests/ → repo.
    static let repoRoot: URL = URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent()   // HookTests
        .deletingLastPathComponent()   // Tests
        .deletingLastPathComponent()   // app
        .deletingLastPathComponent()   // repo root
    static let hooksDir = repoRoot.appendingPathComponent("hooks")

    struct Result {
        let exit: Int32
        let stdout: String
    }

    /// A throwaway sandbox: a temp HOME with the App Support dir. Its `tts_port` names a port of
    /// the tests' own where something answers, so no test reaches an app on this Mac.
    final class Sandbox {
        let home: URL
        let appSupport: URL
        private let fm = FileManager.default
        private var voiceTurns: VoiceTurns { VoiceTurns(folder: appSupport.appendingPathComponent("voice_turns")) }

        init() {
            let base = fm.temporaryDirectory.appendingPathComponent("owhook-\(UUID().uuidString)")
            home = base
            appSupport = base.appendingPathComponent("Library/Application Support/OpenWhisperer")
            try? fm.createDirectory(at: appSupport, withIntermediateDirectories: true)
            writePort(TestPort.answering)
        }

        func writePort(_ port: Int) {
            try? String(port).write(to: appSupport.appendingPathComponent("tts_port"), atomically: true, encoding: .utf8)
        }

        /// The app is not running: nothing answers on the stored port.
        func stopServer() { writePort(TestPort.closed()) }

        /// Record a dictation the way the app does (`VoiceTurns`), which proves Swift/bash parity
        /// for the hash, the file's name and its place.
        func writeVoiceTurn(forPrompt prompt: String, timestamp: Int? = nil) {
            _ = try? voiceTurns.record(prompt, now: timestamp.map { Date(timeIntervalSince1970: TimeInterval($0)) } ?? Date())
        }

        /// The single file 2.1.1 and earlier wrote.
        func writeOldVoiceTurn(forPrompt prompt: String, timestamp: Int = Int(Date().timeIntervalSince1970)) {
            let body = VoiceSignal.signalContents(hash: VoiceSignal.canonicalHash(prompt), timestamp: timestamp)
            try? body.write(to: appSupport.appendingPathComponent("voice_turn"), atomically: true, encoding: .utf8)
        }

        func writeTtsStyle(_ style: String) {
            try? style.write(to: appSupport.appendingPathComponent("tts_style"),
                             atomically: true, encoding: .utf8)
        }

        /// The selected TTS voice (`tts_voice`); voice-context.sh reads its persona (the
        /// speaker's accent) and, for jane in the six other languages, its reply language.
        func writeTtsVoice(_ voice: String) {
            try? voice.write(to: appSupport.appendingPathComponent("tts_voice"),
                             atomically: true, encoding: .utf8)
        }

        /// Response mode: voice (default) | text | always.
        func writeTtsLanguage(_ code: String) {
            try? code.write(to: appSupport.appendingPathComponent("tts_language"), atomically: true, encoding: .utf8)
        }

        /// "Mute Spoken Replies" (menubar): the flag's presence silences every agent.
        func writeMuted() {
            try? "".write(to: appSupport.appendingPathComponent("tts_muted"), atomically: true, encoding: .utf8)
        }

        func writeResponseMode(_ mode: String) {
            try? mode.write(to: appSupport.appendingPathComponent("tts_response_mode"),
                            atomically: true, encoding: .utf8)
        }

        /// Legacy pre-rename settings file; the hook still falls back to it.
        func writeLegacyVoiceDetail(_ style: String) {
            try? style.write(to: appSupport.appendingPathComponent("voice_detail"),
                             atomically: true, encoding: .utf8)
        }

        /// Write a minimal agy `transcript_full.jsonl` fixture: one `USER_EXPLICIT` line per
        /// entry in `userTexts`, each wrapped exactly as agy wraps a real submitted prompt
        /// (`<USER_REQUEST>\n<text>\n</USER_REQUEST>\n<ADDITIONAL_METADATA>...`). The hook always
        /// reads the LAST `USER_EXPLICIT` entry, so a multi-entry fixture proves it ignores
        /// earlier turns. Returns the transcript file's path.
        func writeAgyTranscript(_ userTexts: [String]) -> URL {
            let path = home.appendingPathComponent("transcript_full.jsonl")
            var lines: [String] = []
            for (i, text) in userTexts.enumerated() {
                let stamp = String(format: "2026-07-06T09:12:%02dZ", i)
                let content = "<USER_REQUEST>\n\(text)\n</USER_REQUEST>\n<ADDITIONAL_METADATA>\nThe current local time is: \(stamp).\n</ADDITIONAL_METADATA>"
                let obj: [String: Any] = [
                    "step_index": i, "source": "USER_EXPLICIT", "type": "text",
                    "status": "done", "created_at": stamp, "content": content,
                ]
                let data = try! JSONSerialization.data(withJSONObject: obj)
                lines.append(String(data: data, encoding: .utf8)!)
            }
            try? lines.joined(separator: "\n").write(to: path, atomically: true, encoding: .utf8)
            return path
        }

        func markerExists(session: String) -> Bool {
            fm.fileExists(atPath: appSupport.appendingPathComponent("speak_pending")
                .appendingPathComponent(Self.sanitize(session)).path)
        }

        /// Whether any dictation still waits, in either form.
        func voiceTurnExists() -> Bool {
            fm.fileExists(atPath: appSupport.appendingPathComponent("voice_turn").path)
                || !((try? fm.contentsOfDirectory(atPath: voiceTurns.folder.path)) ?? []).isEmpty
        }

        func cleanup() { try? fm.removeItem(at: home) }

        /// Mirror of the hooks' `tr -c 'A-Za-z0-9_.-' '_'` session-id sanitization.
        static func sanitize(_ s: String) -> String {
            String(s.map { c in
                let ok = c.isASCII && (c.isLetter || c.isNumber || "_.-".contains(c))
                return ok ? c : "_"
            })
        }
    }

    /// Run a hook script with the sandbox's HOME, feeding `stdin`, returning exit + stdout.
    static func run(_ name: String, args: [String] = [], stdin: String, sandbox: Sandbox, env extra: [String: String] = [:]) -> Result {
        let proc = Process()
        proc.executableURL = URL(fileURLWithPath: "/bin/bash")
        proc.arguments = [hooksDir.appendingPathComponent(name).path] + args
        var env = ["HOME": sandbox.home.path, "PATH": "/usr/bin:/bin:/usr/local/bin", "LANG": "en_US.UTF-8"]
        for (k, v) in extra { env[k] = v }
        proc.environment = env

        let inPipe = Pipe(), outPipe = Pipe()
        proc.standardInput = inPipe
        proc.standardOutput = outPipe
        proc.standardError = Pipe()   // discard hook stderr

        do { try proc.run() } catch {
            return Result(exit: -1, stdout: "RUN ERROR: \(error)")
        }
        inPipe.fileHandleForWriting.write(Data(stdin.utf8))
        try? inPipe.fileHandleForWriting.close()
        let out = outPipe.fileHandleForReading.readDataToEndOfFile()
        proc.waitUntilExit()
        return Result(exit: proc.terminationStatus, stdout: String(data: out, encoding: .utf8) ?? "")
    }
}

/// Local ports for the tests, never 8000, which the user's own app may hold.
enum TestPort {
    /// One where something accepts connections for as long as the tests run.
    static let answering: Int = {
        let (fd, port) = bound()
        listen(fd, 128)
        Thread.detachNewThread {
            while true {
                let connection = accept(fd, nil, nil)
                if connection >= 0 { close(connection) }
            }
        }
        return port
    }()

    /// One that was free a moment ago, so nothing answers on it.
    static func closed() -> Int {
        let (fd, port) = bound()
        close(fd)
        return port
    }

    private static func bound() -> (fd: Int32, port: Int) {
        let fd = socket(AF_INET, SOCK_STREAM, 0)
        var address = sockaddr_in()
        address.sin_family = sa_family_t(AF_INET)
        address.sin_addr.s_addr = inet_addr("127.0.0.1")
        var size = socklen_t(MemoryLayout<sockaddr_in>.size)
        let port: Int? = withUnsafeMutablePointer(to: &address) {
            $0.withMemoryRebound(to: sockaddr.self, capacity: 1) {
                bind(fd, $0, size) == 0 && getsockname(fd, $0, &size) == 0
            }
        } ? Int(UInt16(bigEndian: address.sin_port)) : nil
        guard fd >= 0, let port, port != 8000 else { fatalError("no free local port for the tests") }
        return (fd, port)
    }
}
