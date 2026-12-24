import Foundation
import OpenWhispererKit

/// Checks for `AgentSetup` on a temporary home: connecting, disconnecting and judging each agent
/// changes our own entries and nothing else.
func agentSetupFailures() -> [String] {
    var failures: [String] = []
    let fm = FileManager.default
    let url = "http://localhost:8123/mcp"

    /// A home folder, a copy of the app in it, and the setup for both.
    struct Fixture {
        let home: URL
        let bundle: URL
        var app: AgentSetup.App
        var setup: AgentSetup { AgentSetup(files: AgentFiles(home: home), app: app) }
        var hook: String { app.promptHook }

        init(_ folder: URL, url: String) throws {
            home = folder.appendingPathComponent("home")
            bundle = folder.appendingPathComponent("My Apps/OpenWhisperer.app")
            let hooks = bundle.appendingPathComponent("Contents/Resources/hooks")
            try FileManager.default.createDirectory(at: home, withIntermediateDirectories: true)
            try FileManager.default.createDirectory(at: hooks, withIntermediateDirectories: true)
            for name in ["voice-context.sh", "agy-previnvocation.sh"] {
                let file = hooks.appendingPathComponent(name)
                try Data("#!/bin/bash\n".utf8).write(to: file)
                try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: file.path)
            }
            let pi = bundle.appendingPathComponent("Contents/Resources/openwhisperer.ts")
            try Data("// extension".utf8).write(to: pi)
            app = .init(promptHook: hooks.appendingPathComponent("voice-context.sh").path,
                        agyHook: hooks.appendingPathComponent("agy-previnvocation.sh").path,
                        piExtension: pi, speakURL: url, placeProblem: nil)
        }

        func write(_ text: String, _ path: String) throws {
            let file = home.appendingPathComponent(path)
            try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
            try Data(text.utf8).write(to: file)
        }
        func text(_ path: String) -> String? { try? String(contentsOf: home.appendingPathComponent(path), encoding: .utf8) }
        func json(_ path: String) -> NSDictionary? {
            (try? Data(contentsOf: home.appendingPathComponent(path)))
                .flatMap { try? JSONSerialization.jsonObject(with: $0) as? NSDictionary }
        }
        /// Every file under the home folder with its content.
        func snapshot() -> [String: Data] {
            var all: [String: Data] = [:]
            for case let path as String in FileManager.default.enumerator(atPath: home.path) ?? .init() {
                if let data = try? Data(contentsOf: home.appendingPathComponent(path)) { all[path] = data }
            }
            return all
        }
    }

    func expect(_ cond: Bool, _ name: String, _ detail: @autoclosure () -> String = "") {
        if !cond { failures.append("AgentSetup.\(name)" + (detail().isEmpty ? "" : ": \(detail())")) }
    }
    func inHome(_ body: (Fixture) throws -> Void) {
        withTemporaryFolder { try body(Fixture($0, url: url)) }
    }
    func dictionary(_ text: String) -> NSDictionary? {
        try? JSONSerialization.jsonObject(with: Data(text.utf8)) as? NSDictionary
    }

    // An empty home: connect, connected; disconnect, nothing of ours left.
    for agent in AgentSetup.Agent.allCases {
        inHome { f in
            expect(f.setup.connection(of: agent) == .notConnected, "\(agent).startsNotConnected", "\(f.setup.connection(of: agent))")
            let connected = f.setup.connect(agent)
            expect(connected.success && f.setup.connection(of: agent) == .connected, "\(agent).connects", "\(connected), \(f.setup.connection(of: agent))")
            let files = f.snapshot()
            let again = f.setup.connect(agent)
            expect(again.success && f.snapshot() == files, "\(agent).connectTwiceChangesNothing")
            let gone = f.setup.disconnect(agent)
            expect(gone.success && f.setup.connection(of: agent) == .notConnected, "\(agent).disconnects", "\(gone), \(f.setup.connection(of: agent))")
            for (path, data) in f.snapshot() {
                expect(!String(decoding: data, as: UTF8.self).lowercased().contains("whisperer"), "\(agent).disconnectLeftSomething", path)
            }
            let nothing = f.setup.disconnect(agent)
            expect(nothing.success && nothing.message.hasPrefix("Nothing"), "\(agent).disconnectTwice", nothing.message)
        }
    }
    inHome { f in
        _ = f.setup.connect(.claudeCode)
        expect(fileMode(f.home.appendingPathComponent(".claude.json")) == 0o600, "claude.newAccountFileIsPrivate")
        expect(f.setup.disconnect(.claudeCode).message
                == "Disconnected. Removed the hook from ~/.claude/settings.json and the speak tool from ~/.claude.json.", "disconnectNamesWhatWent",
               f.setup.disconnect(.claudeCode).message)
    }

    // Beside other tools' entries: theirs come through a connect and a disconnect unchanged.
    inHome { f in
        let settings = #"{"model":"opus","hooks":{"UserPromptSubmit":[{"hooks":[{"type":"command","command":"/bin/lint"}]}],"Stop":[{"hooks":[{"type":"command","command":"/bin/ding"}]}]}}"#
        let account = #"{"oauthAccount":{"id":7},"mcpServers":{"other":{"type":"http","url":"x"}}}"#
        try f.write(settings, ".claude/settings.json")
        try f.write(account, ".claude.json")
        expect(f.setup.connect(.claudeCode).success && f.setup.connection(of: .claudeCode) == .connected, "claude.connectsBesideOthers")
        expect((f.json(".claude.json")?["oauthAccount"] as? NSDictionary)?["id"] as? Int == 7, "claude.keepsAccount")
        _ = f.setup.disconnect(.claudeCode)
        expect(f.json(".claude/settings.json") == dictionary(settings), "claude.settingsAsBefore", f.text(".claude/settings.json") ?? "")
        expect(f.json(".claude.json") == dictionary(account), "claude.accountAsBefore", f.text(".claude.json") ?? "")
    }
    inHome { f in
        let toml = "model = \"o3\" # mine\n\n[mcp_servers.other]\nurl = \"x\"\n"
        let hooks = #"{"hooks":{"SessionStart":[{"hooks":[{"type":"command","command":"/bin/herdr"}]}]}}"#
        try f.write(toml, ".codex/config.toml")
        try f.write(hooks, ".codex/hooks.json")
        expect(f.setup.connect(.codexCLI).success && f.setup.connection(of: .codexCLI) == .connected, "codex.connectsBesideOthers")
        _ = f.setup.disconnect(.codexCLI)
        expect(f.text(".codex/config.toml") == toml, "codex.configAsBefore", f.text(".codex/config.toml").debugDescription)
        expect(f.json(".codex/hooks.json") == dictionary(hooks), "codex.hooksAsBefore")
    }
    inHome { f in
        let hooks = #"{"other":{"Stop":[{"type":"command","command":"/bin/ding"}]}}"#
        let config = #"{"mcpServers":{"other":{"serverUrl":"x"}}}"#
        try f.write(hooks, ".gemini/config/hooks.json")
        try f.write(config, ".gemini/config/mcp_config.json")
        expect(f.setup.connect(.antigravity).success && f.setup.connection(of: .antigravity) == .connected, "antigravity.connectsBesideOthers")
        _ = f.setup.disconnect(.antigravity)
        expect(f.json(".gemini/config/hooks.json") == dictionary(hooks), "antigravity.hooksAsBefore")
        expect(f.json(".gemini/config/mcp_config.json") == dictionary(config), "antigravity.configAsBefore")
    }

    // A file that can't be read or parsed stops everything, the agent's other file included.
    let broken: [(AgentSetup.Agent, String, String)] = [
        (.claudeCode, ".claude/settings.json", "{\"env\": "), (.claudeCode, ".claude.json", "{\"a\": "),
        (.claudeCode, ".claude.json", #"{"mcpServers": []}"#), (.claudeCode, ".claude/settings.json", #"{"hooks": []}"#),
        (.codexCLI, ".codex/hooks.json", "[]"), (.antigravity, ".gemini/config/hooks.json", "{"),
        (.antigravity, ".gemini/config/mcp_config.json", "nonsense"),
        (.codexCLI, ".codex/config.toml", "[mcp_servers]\nOpenWhisperer = { url = \"http://localhost:8000/mcp\" }\n"),
    ]
    for (agent, path, content) in broken {
        inHome { f in
            try f.write(content, path)
            let before = f.snapshot()
            let result = f.setup.connect(agent)
            expect(!result.success && result.message.contains("~/\(path)"), "refusalNamesFile", "\(path): \(result)")
            expect(f.snapshot() == before, "refusalWritesNothing", "\(path) \(content)")
        }
    }
    inHome { f in
        try f.write("model = \"o3\"\n", ".codex/config.toml")
        let file = f.home.appendingPathComponent(".codex/config.toml")
        try fm.setAttributes([.posixPermissions: 0o000], ofItemAtPath: file.path)
        let result = f.setup.connect(.codexCLI)
        expect(!result.success && result.message.contains("can't be read"), "codex.unreadableConfigRefused", result.message)
        expect(!fm.fileExists(atPath: f.home.appendingPathComponent(".codex/hooks.json").path), "codex.unreadableConfigWritesNoHook")
        if case .unreadable = f.setup.connection(of: .codexCLI) {} else { expect(false, "codex.unreadableConfigShown") }
        try fm.setAttributes([.posixPermissions: 0o600], ofItemAtPath: file.path)
        expect(f.text(".codex/config.toml") == "model = \"o3\"\n", "codex.unreadableConfigKept")
    }

    // "Connected" needs both halves, ours and current. Anything less names what is wrong.
    func incomplete(_ name: String, _ agent: AgentSetup.Agent, _ words: String, _ change: (Fixture) throws -> AgentSetup) {
        inHome { f in
            _ = f.setup.connect(agent)
            let state = try change(f).connection(of: agent)
            expect(state == .incomplete(words), name, "\(state)")
        }
    }
    incomplete("claude.speakToolMissing", .claudeCode, "the speak tool is missing") { f in
        try f.write("{}", ".claude.json"); return f.setup
    }
    incomplete("claude.hookMissing", .claudeCode, "the hook is missing") { f in
        try f.write("{}", ".claude/settings.json"); return f.setup
    }
    incomplete("claude.appGone", .claudeCode, "the hook points to a file that is not there") { f in
        try fm.moveItem(at: f.bundle, to: f.bundle.deletingLastPathComponent().appendingPathComponent("Moved.app")); return f.setup
    }
    incomplete("claude.otherCopy", .claudeCode, "the hook belongs to another copy of the app") { f in
        let other = f.home.deletingLastPathComponent().appendingPathComponent("Other.app/Contents/Resources/hooks/voice-context.sh")
        try fm.createDirectory(at: other.deletingLastPathComponent(), withIntermediateDirectories: true)
        try fm.copyItem(atPath: f.hook, toPath: other.path)
        var moved = f
        moved.app.promptHook = other.path
        return moved.setup
    }
    for agent in [AgentSetup.Agent.claudeCode, .codexCLI, .antigravity] {
        incomplete("\(agent).portChanged", agent, "the speak tool has another address") { f in
            var moved = f
            moved.app.speakURL = "http://localhost:9000/mcp"
            return moved.setup
        }
        // After a port change the server follows; an agent without it is left alone.
        inHome { f in
            _ = f.setup.connect(agent)
            var moved = f
            moved.app.speakURL = "http://localhost:9000/mcp"
            expect(moved.setup.repointServers().count == 1 && moved.setup.connection(of: agent) == .connected, "\(agent).repoint")
            expect(moved.setup.repointServers().isEmpty, "\(agent).repointIdempotent")
        }
    }
    inHome { f in
        try f.write("{}", ".claude.json")
        expect(f.setup.repointServers().isEmpty && f.text(".claude.json") == "{}", "repointAddsNoServer")
    }

    // At launch: an entry that works is never rewritten, whatever its form; one whose file is gone
    // is, in place. The bare unquoted path is what 2.1.1 and earlier stored.
    inHome { f in
        let link = f.home.deletingLastPathComponent().appendingPathComponent("OpenWhisperer.app")
        try fm.createSymbolicLink(at: link, withDestinationURL: f.bundle)
        let bare = link.appendingPathComponent("Contents/Resources/hooks/voice-context.sh").path
        let hooks = #"{"hooks":{"UserPromptSubmit":[{"hooks":[{"type":"command","command":"\#(bare)","timeout":30}]},{"hooks":[{"type":"command","command":"/bin/lint"}]}]}}"#
        try f.write(hooks, ".codex/hooks.json")
        try f.write("[mcp_servers.OpenWhisperer]\nurl = \"\(url)\"\n", ".codex/config.toml")
        expect(f.setup.connection(of: .codexCLI) == .connected, "codex.oldFormIsConnected", "\(f.setup.connection(of: .codexCLI))")
        expect(!f.setup.repairHook(of: .codexCLI) && f.text(".codex/hooks.json") == hooks, "codex.workingEntryNotRewritten")

        try fm.removeItem(at: link)
        var temporary = f
        temporary.app.placeProblem = "x"
        expect(!temporary.setup.repairHook(of: .codexCLI) && f.text(".codex/hooks.json") == hooks, "codex.notRepairedFromATemporaryCopy")
        expect(f.setup.repairHook(of: .codexCLI) && f.setup.connection(of: .codexCLI) == .connected, "codex.deadEntryRepaired")
        let groups = (f.json(".codex/hooks.json")?["hooks"] as? NSDictionary)?["UserPromptSubmit"] as? [NSDictionary]
        let last = (groups?.last?["hooks"] as? [NSDictionary])?.first?["command"] as? String
        expect(groups?.count == 2 && last == "/bin/lint", "codex.repairKeepsOrder", f.text(".codex/hooks.json") ?? "")
        expect(!f.setup.repairHook(of: .claudeCode) && !fm.fileExists(atPath: f.home.appendingPathComponent(".claude").path), "repairAddsNothing")
    }
    // The same for an entry the user wrapped in a command line of its own.
    inHome { f in
        let link = f.home.deletingLastPathComponent().appendingPathComponent("OpenWhisperer.app")
        try fm.createSymbolicLink(at: link, withDestinationURL: f.bundle)
        let script = link.appendingPathComponent("Contents/Resources/hooks/voice-context.sh").path
        let hooks = #"{"hooks":{"UserPromptSubmit":[{"hooks":[{"type":"command","command":"bash -c 'OW_TTS_STYLE=rich \#(script)'"}]}]}}"#
        for (agent, path) in [(AgentSetup.Agent.claudeCode, ".claude/settings.json"), (.codexCLI, ".codex/hooks.json")] {
            try f.write(hooks, path)
            expect(!f.setup.repairHook(of: agent) && f.text(path) == hooks, "\(agent).wrappedEntryNotRewritten", f.text(path) ?? "")
        }
        try fm.removeItem(at: link)
        expect(f.setup.repairHook(of: .codexCLI), "codex.deadWrappedEntryRepaired")
    }
    inHome { f in
        var refused = f
        refused.app.placeProblem = "Move the app first."
        for agent in AgentSetup.Agent.allCases {
            let result = refused.setup.connect(agent)
            expect(!result.success && result.message == "Move the app first." && f.snapshot().isEmpty, "\(agent).refusedFromATemporaryCopy")
        }
    }

    // Pi: an old copy shows as incomplete; a developer's link into a checkout is neither written
    // through nor followed when it is removed.
    inHome { f in
        try f.write("// older", ".pi/agent/extensions/openwhisperer.ts")
        expect(f.setup.connection(of: .pi) == .incomplete("the extension is from another version of the app"), "pi.olderCopy")
        let file = f.home.appendingPathComponent(".pi/agent/extensions/openwhisperer.ts")
        let checkout = f.home.appendingPathComponent("checkout.ts")
        try Data("// mine".utf8).write(to: checkout)
        try fm.removeItem(at: file)
        try fm.createSymbolicLink(at: file, withDestinationURL: checkout)
        expect(f.setup.connect(.pi).success && isSymlink(file) && f.text("checkout.ts") == "// mine", "pi.linkLeftAlone")
        expect(f.setup.disconnect(.pi).success && !isSymlink(file) && f.text("checkout.ts") == "// mine", "pi.disconnectRemovesOnlyTheLink")
    }

    // 1.x's Stop hook goes, a foreign one stays, and a file without ours is not rewritten.
    inHome { f in
        let foreign = #"{ "hooks" : {"Stop":[{"hooks":[{"type":"command","command":"/bin/ding"}]}]}}"#
        try f.write(foreign, ".claude/settings.json")
        f.setup.removeOldClaudeStopHook()
        expect(f.text(".claude/settings.json") == foreign, "stopHook.foreignFileNotRewritten")
        try f.write(#"{"hooks":{"Stop":[{"hooks":[{"type":"command","command":"/Applications/OpenWhisperer.app/Contents/Resources/hooks/tts-hook.sh"},{"type":"command","command":"/bin/ding"}]}]}}"#, ".claude/settings.json")
        f.setup.removeOldClaudeStopHook()
        expect(f.json(".claude/settings.json") == dictionary(foreign), "stopHook.onlyOursGoes", f.text(".claude/settings.json") ?? "")
    }

    // Diagnostics: one line that names what is wrong, with "~" for the home folder.
    inHome { f in
        func line() -> String { f.setup.diagnosticLine(of: .claudeCode) }
        expect(line() == "Not connected", "diagnostics.notConnected", line())
        _ = f.setup.connect(.claudeCode)
        expect(line() == "Connected; hook \(f.hook) exists; port matches", "diagnostics.connected", line())
        let gone = "Old/OpenWhisperer.app/Contents/Resources/hooks/voice-context.sh"
        try f.write(#"{"hooks":{"UserPromptSubmit":[{"hooks":[{"type":"command","command":"\#(f.home.path)/\#(gone)"}]}]}}"#, ".claude/settings.json")
        try f.write(#"{"mcpServers":{"OpenWhisperer":{"type":"http","url":"http://localhost:8000/mcp"}}}"#, ".claude.json")
        expect(line() == "Incomplete: the hook points to a file that is not there; hook ~/\(gone) is missing; port does not match",
               "diagnostics.broken", line())
    }
    return failures
}
