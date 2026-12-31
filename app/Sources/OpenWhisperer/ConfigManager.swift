import Foundation
import SwiftUI
import OpenWhispererKit

// MARK: - Platform

enum Platform: String, CaseIterable {
    case claudeCode = "claudeCode"
    case codexCLI = "codexCLI"
    case pi = "pi"
    case antigravity = "antigravity"

    var label: String {
        switch self {
        case .claudeCode: return "Claude Code"
        case .codexCLI: return "Codex CLI"
        case .pi: return "Pi"
        case .antigravity: return "Antigravity"
        }
    }

    /// The same agent in the Kit, which knows its files.
    var agent: AgentSetup.Agent {
        switch self {
        case .claudeCode: return .claudeCode
        case .codexCLI: return .codexCLI
        case .pi: return .pi
        case .antigravity: return .antigravity
        }
    }

    static func load() -> Platform {
        guard let raw = try? String(contentsOf: Paths.selectedPlatform, encoding: .utf8)
            .trimmingCharacters(in: .whitespacesAndNewlines),
              let p = Platform(rawValue: raw) else { return .claudeCode }
        return p
    }

    func save() {
        try? rawValue.write(to: Paths.selectedPlatform, atomically: true, encoding: .utf8)
    }
}

enum ConfigManager {

    // MARK: - Claude Code: settings.json

    static func showClaudeMCPInstructions() {
        let window = InstructionWindow(
            title: "Step 1: Claude Code voice (hook + speak tool)",
            instructions: """
            OpenWhisperer adds voice to Claude Code in two pieces. "Connect" writes
            both; to do it by hand:

            1) UserPromptSubmit hook (in ~/.claude/settings.json). It nudges Claude to
               speak a summary first on dictated turns:

               {
                 "hooks": {
                   "UserPromptSubmit": [{
                     "hooks": [{ "type": "command", "command": "\(HookCommand.guarded(Paths.voiceContextHook.path))" }]
                   }]
                 }
               }

            2) The `speak` MCP tool (in ~/.claude.json). It lets Claude play that summary:

               claude mcp add --scope user --transport http \\
                 OpenWhisperer \(mcpURL)

            Then RESTART Claude Code so it loads the tool. Verify with:  /mcp
            """
        )
        window.show()
    }

    // MARK: - Codex CLI: config.toml + hooks.json

    static func showCodexConfigInstructions() {
        let window = InstructionWindow(
            title: "Step 1: Codex voice (config.toml + hooks.json + hook trust)",
            instructions: """
            OpenWhisperer adds voice to Codex in two pieces. "Connect" writes both;
            to do it by hand:

            1) The `speak` MCP tool (in ~/.codex/config.toml):

               [mcp_servers.OpenWhisperer]
               url = "\(mcpURL)"

            2) UserPromptSubmit hook (in ~/.codex/hooks.json, merged with any hooks
               already there). It nudges Codex to speak a summary first on dictated turns:

               {
                 "hooks": {
                   "UserPromptSubmit": [{
                     "hooks": [{ "type": "command", "command": "\(HookCommand.guarded(Paths.voiceContextHook.path))", "timeout": 30 }]
                   }]
                 }
               }

            Older versions put the hook inline in config.toml; Codex warns when a
            layer has both, so "Connect" moves it over.

            IMPORTANT, hook trust: Codex silently ignores untrusted hooks. The
            first time you run `codex` after this, approve trusting the
            OpenWhisperer hook when prompted, or the spoken summary won't fire.

            By default only voice-dictated turns are spoken; typed turns stay silent. Change this in Settings → Voice under “Speak”.
            """
        )
        window.show()
    }

    // MARK: - Pi: extension

    static func showPiInstructions() {
        let window = InstructionWindow(
            title: "Step 1: Pi voice (extension)",
            instructions: """
            "Connect" copies one extension into Pi's extensions folder. It
            registers an `openwhisperer_speak` tool and a per-turn voice nudge,
            and talks to OpenWhisperer's local TTS server over HTTP.

            Pi can use MCP tools since its release 0.99.0. An extension is used
            all the same: it knows when a prompt was dictated, an MCP tool does not.

            To do it by hand, copy the extension:

              cp "\(Paths.piExtensionSource.path)" \\
                 "\(Paths.piExtensionDest.path)"

            Then run /reload in Pi (or restart it) to load it.

            By default only voice-dictated turns are spoken; typed turns stay silent. Change this in Settings → Voice under “Speak”.
            """
        )
        window.show()
    }

    /// At launch: replace an installed Pi extension that differs from the bundled one — an upgrade
    /// otherwise leaves Pi on the old app's copy (`PiExtensionCopy`). Through Connect's own idempotent path. A symlinked install (a developer pointing Pi at a checkout) is left alone.
    /// Pi loads the new copy on its next start or `/reload`.
    static func refreshPiExtensionIfStale() {
        let dest = Paths.piExtensionDest
        if (try? FileManager.default.destinationOfSymbolicLink(atPath: dest.path)) != nil { return }
        guard PiExtensionCopy.isStale(installed: try? Data(contentsOf: dest),
                                      bundled: try? Data(contentsOf: Paths.piExtensionSource)) else { return }
        let result = agentSetup.connect(.pi)
        NSLog("Pi extension: installed copy was older than this app's; \(result.success ? "replaced" : "not replaced: \(result.message)")")
    }

    // MARK: - Antigravity CLI (agy): mcp_config.json + hooks.json

    static func showAntigravityInstructions() {
        let window = InstructionWindow(
            title: "Step 1: Antigravity CLI voice (mcp_config.json + hooks.json)",
            instructions: """
            OpenWhisperer adds voice to Antigravity CLI (agy) in two pieces. "Connect"
            writes both; to do it by hand:

            1) The `speak` MCP tool (in ~/.gemini/config/mcp_config.json). It uses
               the endpoint Claude and Codex talk to, over agy's SSE transport:

               {
                 "mcpServers": {
                   "openwhisperer": { "serverUrl": "\(mcpURL)" }
                 }
               }

            2) The PreInvocation hook (in ~/.gemini/config/hooks.json). It nudges the
               model to speak a summary first on dictated turns:

               {
                 "openwhisperer": {
                   "PreInvocation": [
                     { "type": "command", "command": \(jsonString(HookCommand.guardedAnsweringJSON(Paths.agyPreInvocationHook.path))), "timeout": 10 }
                   ]
                 }
               }

            Start a NEW agy session afterward so it picks up both changes.

            By default only voice-dictated turns are spoken; typed turns stay silent. Change this in Settings → Voice under “Speak”.
            """
        )
        window.show()
    }

    /// `text` as a JSON string, quotes included.
    private static func jsonString(_ text: String) -> String {
        (try? JSONSerialization.data(withJSONObject: text, options: [.fragmentsAllowed, .withoutEscapingSlashes]))
            .map { String(decoding: $0, as: UTF8.self) } ?? "\"\(text)\""
    }

    // MARK: - Connecting agents (AgentSetup, Kit)

    /// The `speak` MCP endpoint every agent is pointed at — on the port the server last bound.
    static var mcpURL: String { TTSPort.mcpURL(port: TTSPort.stored) }

    static var agentSetup: AgentSetup {
        let volume = try? Bundle.main.bundleURL.resourceValues(forKeys: [.volumeIsReadOnlyKey])
        let fm = FileManager.default
        return AgentSetup(files: Paths.agentFiles, app: .init(
            promptHook: Paths.voiceContextHook.path,
            agyHook: Paths.agyPreInvocationHook.path,
            piExtension: Paths.piExtensionSource,
            speakURL: mcpURL,
            placeProblem: HookCommand.placeProblem(
                bundlePath: Bundle.main.bundlePath,
                volumeIsReadOnly: volume?.volumeIsReadOnly ?? false,
                scriptExists: fm.isExecutableFile(atPath: Paths.voiceContextHook.path)
                    && fm.isExecutableFile(atPath: Paths.agyPreInvocationHook.path))))
    }

    static func applyHook(for platform: Platform) -> (success: Bool, message: String) {
        let result = agentSetup.connect(platform.agent)
        if result.success, platform == .codexCLI { codexHookRepaired = false }
        return result
    }

    static func disconnect(_ platform: Platform) -> (success: Bool, message: String) {
        agentSetup.disconnect(platform.agent)
    }

    static func connection(for platform: Platform) -> AgentConnection {
        agentSetup.connection(of: platform.agent)
    }

    static func checkHookConfigured(for platform: Platform) -> Bool {
        connection(for: platform) == .connected
    }

    /// Our Codex hook was rewritten at this launch, so Codex asks for approval again. Read and
    /// written on the main thread.
    private(set) static var codexHookRepaired = false

    /// At launch: an entry of ours whose hook file is gone (the app was moved or renamed) points
    /// to this copy of the app again. One that works is never rewritten.
    static func repairAgentHooks() {
        let setup = agentSetup
        for platform in Platform.allCases where setup.repairHook(of: platform.agent) {
            NSLog("\(platform.label): the hook pointed to a file that is gone; it now points to this app")
            if platform == .codexCLI { codexHookRepaired = true }
        }
    }

    /// After the TTS port changed: re-point every agent that already has our MCP server. Narrower
    /// than Connect on purpose, which would bring back a server the user removed.
    static func reapplyConnectedAgents() {
        for line in agentSetup.repointServers() { NSLog("TTS port: \(line)") }
    }

    static func showHookInstructions(for platform: Platform) {
        switch platform {
        case .claudeCode: showClaudeMCPInstructions()
        case .codexCLI: showCodexConfigInstructions()
        case .pi: showPiInstructions()
        case .antigravity: showAntigravityInstructions()
        }
    }

    // MARK: - Migration

    /// Upgrade from 1.x: remove the `## Voice Mode` section those versions had the user add to
    /// CLAUDE.md or Codex's instructions.md. Only that section (`VoiceMigration`), with a copy of
    /// the file kept beside it.
    static func migrateRemoveVoiceTags() {
        for path in [".claude/CLAUDE.md", ".codex/instructions.md"] {
            do {
                if try VoiceMigration.removeOldVoiceSection(in: Paths.agentFiles.home.appendingPathComponent(path)) {
                    NSLog("Removed the old Voice Mode section from ~/\(path); the file as it was is ~/\(path).openwhisperer-backup")
                }
            } catch {
                NSLog("~/\(path) left alone: \(error)")
            }
        }
    }

    /// One-shot: rename the legacy `voice_detail` settings file to `tts_style` so
    /// existing installs keep their spoken-summary style after the rename.
    static func migrateVoiceDetailToTtsStyle() {
        let fm = FileManager.default
        guard !fm.fileExists(atPath: Paths.ttsStyle.path),
              fm.fileExists(atPath: Paths.legacyVoiceDetail.path) else { return }
        try? fm.moveItem(at: Paths.legacyVoiceDetail, to: Paths.ttsStyle)
    }

    /// Owner, 3 Nov 2026: Kokoro and Supertonic-3 are removed; Pocket TTS is the only engine. A
    /// stored `tts_voice` naming one of their voices moves to the closest Pocket voice
    /// (`VoiceMigration.pocketID(forLegacy:)`: one of Pocket's six other languages → its jane,
    /// otherwise female → Heart, male → Michael), once — the usual old-state check: afterwards the
    /// file names a Pocket voice, and no Kokoro or Supertonic voice can be chosen again. Said once
    /// in the log, and kept for Diagnostics (`Paths.voiceMovedNote`).
    ///
    /// Replaces 2.0.9's `migrateAfHeartToPocketHeart` (af_heart → Heart, marker
    /// `.migrated-pocket-heart`), which this covers. Per-project `OW_TTS_VOICE` overrides are not
    /// rewritten — they live in each repository's own settings — but are mapped the same way
    /// wherever a voice is read (`TTSVoiceRouter`).
    static func migrateVoiceToPocket() {
        guard let current = try? String(contentsOf: Paths.ttsVoice, encoding: .utf8),
              let moved = VoiceMigration.pocketID(forLegacy: current) else { return }
        let old = current.trimmingCharacters(in: .whitespacesAndNewlines)
        try? moved.write(to: Paths.ttsVoice, atomically: true, encoding: .utf8)
        try? "\(old) → \(moved)".write(to: Paths.voiceMovedNote, atomically: true, encoding: .utf8)
        NSLog("Voice moved from \(old) to \(moved): Kokoro and Supertonic-3 were removed (3 Nov 2026); Pocket TTS is the only engine")
    }

    /// One-shot: make English the stored dictation language when nothing is stored.
    ///
    /// Auto-detect used to be the implicit default (a missing `stt_language` file leaves
    /// `DecodingOptions.detectLanguage` on). It is now an explicit choice instead: detection
    /// costs a decoder pass and is least reliable on short clips, which is most of what
    /// dictation produces, and the owner measured fewer errors with English pinned
    /// (2026-08-01). **Do not restore Auto-detect as the default.**
    ///
    /// Writing the file rather than defaulting in the reader keeps Settings honest — the
    /// picker shows the language actually in force instead of an invisible fallback. A
    /// stored value of any kind, `auto` included, is left alone.
    static func migrateDefaultSTTLanguage() {
        let stored = try? String(contentsOf: Paths.sttLanguage, encoding: .utf8)
        guard let language = STTLanguages.defaultedLanguage(existing: stored) else { return }
        // Unlike the other migrations — which only rewrite files that already exist — this
        // one creates a file, and on a first-ever launch Application Support/OpenWhisperer
        // doesn't exist yet (`ensureDirectories()` runs later, from ServerManager/Setup).
        // Without this the write fails silently and the whole first session runs on
        // auto-detect, which is the behavior this migration exists to replace.
        Paths.ensureDirectories()
        try? language.write(to: Paths.sttLanguage, atomically: true, encoding: .utf8)
    }

    /// One-shot: the `text` response mode was removed (no sensible use case). Rewrite any
    /// persisted `tts_response_mode` == "text" to the default "voice" so the picker and hook agree.
    static func migrateRemoveTextResponseMode() {
        guard let raw = try? String(contentsOf: Paths.ttsResponseMode, encoding: .utf8),
              raw.trimmingCharacters(in: .whitespacesAndNewlines) == "text" else { return }
        try? "voice".write(to: Paths.ttsResponseMode, atomically: true, encoding: .utf8)
    }

    /// One-shot upgrade cleanup: remove our obsolete Stop hook from ~/.claude/settings.json so an
    /// old install doesn't keep a dead `tts-hook.sh` entry (the script no longer ships).
    static func migrateRemoveClaudeStopHook() {
        agentSetup.removeOldClaudeStopHook()
    }

    /// One-shot for installs whose Codex hook still sits inline in ~/.codex/config.toml: move it
    /// to ~/.codex/hooks.json (Codex warns while a layer carries both). Runs the same idempotent
    /// apply Connect does, so a fresh or already-migrated install is a no-op.
    static func migrateCodexInlineHook() {
        let setup = agentSetup
        guard setup.codexHookIsInline else { return }
        let result = setup.connect(.codexCLI)
        NSLog("Codex: moving the hook from config.toml to hooks.json: \(result.message)")
    }

    // MARK: - Diagnostics

    static func testTTS(port: Int, completion: @escaping (Bool) -> Void) {
        guard let url = URL(string: "http://localhost:\(port)/v1/models") else {
            completion(false)
            return
        }
        var request = URLRequest(url: url, timeoutInterval: 3)
        request.httpMethod = "GET"
        URLSession.shared.dataTask(with: request) { _, response, _ in
            let ok = (response as? HTTPURLResponse)?.statusCode == 200
            DispatchQueue.main.async { completion(ok) }
        }.resume()
    }

    // MARK: - Clean Temp Files

    /// Remove stale TTS temp files, lock files, and PID files. Returns count of files removed.
    static func cleanTempFiles() -> Int {
        let fm = FileManager.default
        var count = 0

        // Clean TTS temp dir: ~/tmp or $TMPDIR/claude-tts-<uid>
        let uid = getuid()
        let tmpBase = NSTemporaryDirectory()
        let ttsTmpDir = (tmpBase as NSString).appendingPathComponent("claude-tts-\(uid)")
        if let files = try? fm.contentsOfDirectory(atPath: ttsTmpDir) {
            for file in files where file.hasPrefix("tts_") && file.hasSuffix(".wav") {
                try? fm.removeItem(atPath: (ttsTmpDir as NSString).appendingPathComponent(file))
                count += 1
            }
        }

        // Clean lock/pid/config files in app support (includes legacy two-server/queue artifacts)
        let cleanFiles = [
            Paths.appSupport.appendingPathComponent("tts_hook.pid"),
            Paths.appSupport.appendingPathComponent("tts_playing.lock"),
            Paths.appSupport.appendingPathComponent("tts_hook.lock"),
            Paths.appSupport.appendingPathComponent("whisper.pid"),
            Paths.appSupport.appendingPathComponent("tts.pid"),
            Paths.appSupport.appendingPathComponent("tts_queue"),
            Paths.serverLog,
        ]
        for url in cleanFiles {
            if fm.fileExists(atPath: url.path) {
                try? fm.removeItem(at: url)
                count += 1
            }
        }

        return count
    }

    // MARK: - View Logs (individual)

    static func showLog(name: String, url: URL) {
        // Read only last 32KB to avoid memory spike on large logs (BUG-16)
        var content = ""
        if let fileHandle = try? FileHandle(forReadingFrom: url) {
            defer { fileHandle.closeFile() }
            let fileSize = fileHandle.seekToEndOfFile()
            let readStart: UInt64 = fileSize > 32768 ? fileSize - 32768 : 0
            fileHandle.seek(toFileOffset: readStart)
            let rawData = fileHandle.readDataToEndOfFile()
            // Try UTF-8 first, fall back to lossy Latin-1
            let decoded = String(data: rawData, encoding: .utf8)
                ?? String(data: rawData, encoding: .isoLatin1)
                ?? "(unable to read log)"
            if decoded == "(unable to read log)" {
                content = decoded
            } else {
                let lines = decoded.components(separatedBy: "\n")
                let cleanLines = readStart > 0 ? Array(lines.dropFirst()) : lines
                let tail = cleanLines.suffix(80).joined(separator: "\n")
                content = tail.isEmpty ? "(empty)" : tail
            }
        } else {
            content = "(no log file yet)"
        }

        let window = InstructionWindow(
            title: "\(name) Log",
            instructions: content
        )
        window.show()
    }
}

// MARK: - Instruction Window

class InstructionWindow: NSObject, NSWindowDelegate {
    private let title: String
    private let instructions: String
    private var window: NSWindow?

    // Keep alive until window closes — all access on main thread (BUG-10)
    private static var activeWindows: [InstructionWindow] = []

    init(title: String, instructions: String) {
        self.title = title
        self.instructions = instructions
    }

    func show() {
        DispatchQueue.main.async { [self] in
            // Append on main thread to avoid data race (BUG-10)
            InstructionWindow.activeWindows.append(self)

            let w = make()
            w.delegate = self
            w.makeKeyAndOrderFront(nil)
            NSApp.activate()

            self.window = w
        }
    }

    /// The window, not yet on screen.
    func make() -> NSWindow {
        let w = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 820, height: 520),
            styleMask: [.titled, .closable, .resizable],
            backing: .buffered,
            defer: false
        )
        w.title = title
        w.center()
        w.isReleasedWhenClosed = false
        w.contentView = NSHostingView(rootView: InstructionView(title: title, instructions: instructions).owWindowBackdrop())
        ThemeManager.style(w)
        return w
    }

    func windowWillClose(_ notification: Notification) {
        let cleanup = { InstructionWindow.activeWindows.removeAll { $0 === self } }
        if Thread.isMainThread { cleanup() } else { DispatchQueue.main.async(execute: cleanup) }
    }
}

struct InstructionView: View {
    let title: String
    let instructions: String
    @State private var copied = false

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            ScrollView {
                Text(instructions)
                    .font(.system(.body, design: .monospaced))
                    .textSelection(.enabled)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(ThemeManager.drawsLines ? 0 : 12)
            }

            HStack {
                let copy = Button(action: {
                    NSPasteboard.general.clearContents()
                    NSPasteboard.general.setString(instructions, forType: .string)
                    copied = true
                    DispatchQueue.main.asyncAfter(deadline: .now() + 2) { copied = false }
                }) {
                    Label(copied ? "Copied!" : "Copy to Clipboard", systemImage: copied ? "checkmark" : "doc.on.doc")
                        .font(OWFont.body(11))
                }
                if ThemeManager.drawsLines { copy.buttonStyle(OWRowButtonStyle()) } else { copy }
                Spacer()
            }
        }
        .padding(16)
        .owGlassCard(inset: 8)
    }
}
