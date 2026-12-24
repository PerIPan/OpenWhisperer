import Foundation

/// The coding agents' own files the app writes to.
public struct AgentFiles {
    public let home: URL
    public init(home: URL) { self.home = home }

    private func file(_ path: String) -> URL { home.appendingPathComponent(path) }

    public var claudeSettings: URL { file(".claude/settings.json") }
    /// Claude Code's user config, which holds the user-scope MCP servers.
    public var claudeJSON: URL { file(".claude.json") }
    public var codexConfig: URL { file(".codex/config.toml") }
    public var codexHooks: URL { file(".codex/hooks.json") }
    public var piExtension: URL { file(".pi/agent/extensions/openwhisperer.ts") }
    public var agyMCPConfig: URL { file(".gemini/config/mcp_config.json") }
    public var agyHooks: URL { file(".gemini/config/hooks.json") }

    /// The path as the user knows it: `~/.claude.json`.
    public func shown(_ url: URL) -> String { Self.shown(url.path, home: home.path) }

    public static func shown(_ path: String, home: String) -> String {
        path.hasPrefix(home + "/") ? "~" + path.dropFirst(home.count) : path
    }
}

/// Connecting an agent, disconnecting it, and telling whether it is connected. Every edit is
/// scoped to our own entries, both files of an agent are read and understood before either is
/// written, and a file that can't be read or parsed is never written over.
public struct AgentSetup {
    public enum Agent: String, CaseIterable {
        case claudeCode, codexCLI, pi, antigravity
    }

    /// What the app brings: its bundled files, and the address of its `speak` server.
    public struct App {
        public var promptHook: String
        public var agyHook: String
        public var piExtension: URL
        public var speakURL: String
        /// Why this copy of the app can't be registered (`HookCommand.placeProblem`), if it can't.
        public var placeProblem: String?

        public init(promptHook: String, agyHook: String, piExtension: URL, speakURL: String, placeProblem: String?) {
            self.promptHook = promptHook
            self.agyHook = agyHook
            self.piExtension = piExtension
            self.speakURL = speakURL
            self.placeProblem = placeProblem
        }
    }

    public typealias Outcome = (success: Bool, message: String)

    public let files: AgentFiles
    public let app: App

    public init(files: AgentFiles, app: App) {
        self.files = files
        self.app = app
    }

    private struct Refusal: Error { let message: String }

    private static let promptEvent = "UserPromptSubmit"
    private static let agyEvent = "PreInvocation"
    private static let claudeServer = "OpenWhisperer"
    private static let agyServer = "openwhisperer"

    // MARK: - Connect

    /// Register the hook and the `speak` tool. Idempotent. Rewrites our own entries only, where
    /// they stand.
    public func connect(_ agent: Agent) -> Outcome {
        outcome {
            if let problem = app.placeProblem { throw Refusal(message: problem) }
            switch agent {
            case .claudeCode:
                let settings = try readJSON(files.claudeSettings)
                // The Stop hook of 1.x: the `speak` tool replaced it.
                let withHook = try placingPromptHook(in: removingHook(from: settings, event: "Stop", of: files.claudeSettings),
                                                     of: files.claudeSettings, command: HookCommand.guarded(app.promptHook))
                let account = try readJSON(files.claudeJSON)
                let withServer = try settingServer(Self.claudeServer, ["type": "http", "url": app.speakURL], urlKey: "url",
                                                   in: account, of: files.claudeJSON)
                let hookChanged = try writeJSON(withHook, over: settings, to: files.claudeSettings)
                // Claude Code keeps the user's account in this file.
                let serverChanged = try writeJSON(withServer, over: account, to: files.claudeJSON, newFileMode: 0o600)
                return hookChanged || serverChanged ? "Connected: the hook and the speak tool are in place." : "Already connected."
            case .codexCLI:
                let toml = try readText(files.codexConfig)
                let hooks = try readJSON(files.codexHooks)
                guard let withServer = CodexConfigTOML.settingOwnMCPServerURL(
                    app.speakURL, in: CodexConfigTOML.strippingOwnHooks(from: toml)) else {
                    throw Refusal(message: "\(files.shown(files.codexConfig)) lists its servers in a form Open Whisperer does not edit. Add the OpenWhisperer server there by hand with url = \"\(app.speakURL)\", then connect again.")
                }
                let withHook = try placingPromptHook(in: hooks, of: files.codexHooks,
                                                     command: HookCommand.guarded(app.promptHook), timeout: 30)
                // hooks.json first: a failure in between then leaves the old inline hook working.
                let hookChanged = try writeJSON(withHook, over: hooks, to: files.codexHooks)
                try write(withServer, to: files.codexConfig)
                return hookChanged || withServer != toml
                    ? "Connected: the hook and the speak tool are in place." : "Already connected."
            case .pi:
                return try connectPi()
            case .antigravity:
                let hooks = try readJSON(files.agyHooks)
                let config = try readJSON(files.agyMCPConfig)
                let withServer = try settingServer(Self.agyServer, ["serverUrl": app.speakURL], urlKey: "serverUrl",
                                                   in: config, of: files.agyMCPConfig)
                let withHook = placingAgyHook(in: hooks)
                let serverChanged = try writeJSON(withServer, over: config, to: files.agyMCPConfig)
                let hookChanged = try writeJSON(withHook, over: hooks, to: files.agyHooks)
                return hookChanged || serverChanged ? "Connected: the hook and the speak tool are in place." : "Already connected."
            }
        }
    }

    private func connectPi() throws -> String {
        guard let bundled = try? Data(contentsOf: app.piExtension) else {
            throw Refusal(message: "This copy of Open Whisperer is incomplete: its Pi extension is missing. Install the app again, then connect.")
        }
        if isLink(files.piExtension) {
            // A developer pointing Pi at a checkout: writing through the link would change the checkout.
            if FileManager.default.fileExists(atPath: files.piExtension.path) {
                return "Already connected through a link, which was left as it is."
            }
            try? FileManager.default.removeItem(at: files.piExtension)
        }
        try write(bundled, to: files.piExtension)
        return "Connected: the extension is in place."
    }

    // MARK: - Disconnect

    /// Remove our entries, and only those. The message names what was removed.
    public func disconnect(_ agent: Agent) -> Outcome {
        outcome {
            var removed: [String] = []
            switch agent {
            case .claudeCode:
                let settings = try readJSON(files.claudeSettings)
                let withoutHook = try removingHook(from: removingHook(from: settings, event: "Stop", of: files.claudeSettings),
                                                   event: Self.promptEvent, of: files.claudeSettings)
                let account = try readJSON(files.claudeJSON)
                let withoutServer = removingServer(Self.claudeServer, from: account)
                if try writeJSON(withoutHook, over: settings, to: files.claudeSettings) { removed.append(hookIn(files.claudeSettings)) }
                if try writeJSON(withoutServer, over: account, to: files.claudeJSON) { removed.append(toolIn(files.claudeJSON)) }
            case .codexCLI:
                let toml = try readText(files.codexConfig)
                let hooks = try readJSON(files.codexHooks)
                let withoutInlineHook = CodexConfigTOML.strippingOwnHooks(from: toml)
                guard let withoutServer = CodexConfigTOML.removingOwnMCPServer(from: withoutInlineHook) else {
                    throw Refusal(message: "\(files.shown(files.codexConfig)) holds the OpenWhisperer server in a form Open Whisperer does not edit. Remove it there by hand, then disconnect again.")
                }
                let withoutHook = try removingHook(from: hooks, event: Self.promptEvent, of: files.codexHooks)
                if try writeJSON(withoutHook, over: hooks, to: files.codexHooks) { removed.append(hookIn(files.codexHooks)) }
                if withoutServer != toml {
                    try write(withoutServer, to: files.codexConfig)
                    if withoutInlineHook != toml { removed.append(hookIn(files.codexConfig)) }
                    if withoutServer != withoutInlineHook { removed.append(toolIn(files.codexConfig)) }
                }
            case .pi:
                // On a link this removes the link and never the file it leads to.
                if isLink(files.piExtension) || FileManager.default.fileExists(atPath: files.piExtension.path) {
                    do {
                        try FileManager.default.removeItem(at: files.piExtension)
                    } catch {
                        throw Refusal(message: "\(files.shown(files.piExtension)) can't be removed: \(error.localizedDescription)")
                    }
                    removed.append("the extension \(files.shown(files.piExtension))")
                }
            case .antigravity:
                let hooks = try readJSON(files.agyHooks)
                let config = try readJSON(files.agyMCPConfig)
                if try writeJSON(removingAgyHook(from: hooks), over: hooks, to: files.agyHooks) { removed.append(hookIn(files.agyHooks)) }
                if try writeJSON(removingServer(Self.agyServer, from: config), over: config, to: files.agyMCPConfig) {
                    removed.append(toolIn(files.agyMCPConfig))
                }
            }
            return removed.isEmpty ? "Nothing of Open Whisperer was found, so nothing was changed."
                : "Disconnected. Removed \(removed.joined(separator: " and "))."
        }
    }

    private func hookIn(_ file: URL) -> String { "the hook from \(files.shown(file))" }
    private func toolIn(_ file: URL) -> String { "the speak tool from \(files.shown(file))" }

    // MARK: - State

    public func connection(of agent: Agent) -> AgentConnection {
        do {
            switch agent {
            case .claudeCode:
                return .from(hook: hookHalf(HooksJSON.ownCommand(in: try readJSON(files.claudeSettings), event: Self.promptEvent),
                                            script: app.promptHook),
                             speakTool: serverHalf(Self.claudeServer, urlKey: "url", in: try readJSON(files.claudeJSON)))
            case .codexCLI:
                let toml = try readText(files.codexConfig)
                var hook = hookHalf(HooksJSON.ownCommand(in: try readJSON(files.codexHooks), event: Self.promptEvent),
                                    script: app.promptHook)
                if CodexConfigTOML.hasOwnInlineHook(toml) { hook = .broken("the hook is still in config.toml") }
                return .from(hook: hook, speakTool: codexServerHalf(toml))
            case .pi:
                guard FileManager.default.fileExists(atPath: files.piExtension.path) else {
                    return isLink(files.piExtension) ? .incomplete("the extension's link leads nowhere") : .notConnected
                }
                if isLink(files.piExtension) { return .connected }
                return PiExtensionCopy.isStale(installed: try? Data(contentsOf: files.piExtension),
                                               bundled: try? Data(contentsOf: app.piExtension))
                    ? .incomplete("the extension is from another version of the app") : .connected
            case .antigravity:
                return .from(hook: hookHalf(HooksJSON.ownCommand(in: agyAsGroups(try readJSON(files.agyHooks)), event: Self.agyEvent),
                                            script: app.agyHook),
                             speakTool: serverHalf(Self.agyServer, urlKey: "serverUrl", in: try readJSON(files.agyMCPConfig)))
            }
        } catch {
            return .unreadable((error as? Refusal)?.message ?? error.localizedDescription)
        }
    }

    /// The script our hook entry runs, for Diagnostics: its path as the user knows it, and whether
    /// it is there.
    public func hookScript(of agent: Agent) -> (path: String, exists: Bool)? {
        let command: String?
        switch agent {
        case .claudeCode: command = (try? readJSON(files.claudeSettings)).flatMap { HooksJSON.ownCommand(in: $0, event: Self.promptEvent) }
        case .codexCLI: command = (try? readJSON(files.codexHooks)).flatMap { HooksJSON.ownCommand(in: $0, event: Self.promptEvent) }
        case .antigravity: command = (try? readJSON(files.agyHooks)).flatMap { HooksJSON.ownCommand(in: agyAsGroups($0), event: Self.agyEvent) }
        case .pi: return nil
        }
        guard let command, let script = HookCommand.script(in: command, home: files.home.path) else { return nil }
        return (AgentFiles.shown(script, home: files.home.path), FileManager.default.isExecutableFile(atPath: script))
    }

    /// Whether the agent's speak tool points to this app's address; `nil` when it has none.
    public func speakToolMatches(of agent: Agent) -> Bool? {
        let half: AgentConnection.Half?
        switch agent {
        case .claudeCode: half = (try? readJSON(files.claudeJSON)).map { serverHalf(Self.claudeServer, urlKey: "url", in: $0) }
        case .codexCLI: half = (try? readText(files.codexConfig)).map(codexServerHalf)
        case .antigravity: half = (try? readJSON(files.agyMCPConfig)).map { serverHalf(Self.agyServer, urlKey: "serverUrl", in: $0) }
        case .pi: half = nil
        }
        guard let half, half != .absent else { return nil }
        return half == .current
    }

    /// One line for Diagnostics: no file contents, and no home folder beyond "~".
    public func diagnosticLine(of agent: Agent) -> String {
        var parts = [connection(of: agent).statusText]
        if let hook = hookScript(of: agent) { parts.append("hook \(hook.path) \(hook.exists ? "exists" : "is missing")") }
        if let matches = speakToolMatches(of: agent) { parts.append("port \(matches ? "matches" : "does not match")") }
        return parts.joined(separator: "; ")
    }

    private func hookHalf(_ command: String?, script ours: String) -> AgentConnection.Half {
        guard let command else { return .absent }
        guard let script = HookCommand.script(in: command, home: files.home.path) else { return .current }
        guard FileManager.default.isExecutableFile(atPath: script) else {
            return .broken("the hook points to a file that is not there")
        }
        let same = URL(fileURLWithPath: script).resolvingSymlinksInPath() == URL(fileURLWithPath: ours).resolvingSymlinksInPath()
        return same ? .current : .broken("the hook belongs to another copy of the app")
    }

    private func serverHalf(_ name: String, urlKey: String, in root: [String: Any]) -> AgentConnection.Half {
        guard let entry = (root["mcpServers"] as? [String: Any])?[name] else { return .absent }
        return speaksToUs((entry as? [String: Any])?[urlKey] as? String) ? .current : Self.wrongAddress
    }

    private func codexServerHalf(_ toml: String) -> AgentConnection.Half {
        switch CodexConfigTOML.speakServer(in: toml) {
        case .absent: return .absent
        case .table(let url): return speaksToUs(url) ? .current : Self.wrongAddress
        case .otherForm(let lines):
            guard lines.contains(Self.claudeServer) else { return .absent }
            return lines.contains(app.speakURL) ? .current : Self.wrongAddress
        }
    }

    private static let wrongAddress = AgentConnection.Half.broken("the speak tool has another address")

    private func speaksToUs(_ url: String?) -> Bool {
        url?.replacingOccurrences(of: "//127.0.0.1:", with: "//localhost:") == app.speakURL
    }

    // MARK: - At launch

    /// Rewrite our hook entry when the file it points to is gone (the app was moved or renamed).
    /// An entry that works is left alone, whatever its form: Codex asks for approval again when
    /// the command changes. True when the entry was rewritten.
    public func repairHook(of agent: Agent) -> Bool {
        guard app.placeProblem == nil, agent != .pi, let script = hookScript(of: agent), !script.exists else { return false }
        return (try? { () -> Bool in
            switch agent {
            case .claudeCode:
                let root = try readJSON(files.claudeSettings)
                return try writeJSON(placingPromptHook(in: root, of: files.claudeSettings, command: HookCommand.guarded(app.promptHook)),
                                     over: root, to: files.claudeSettings)
            case .codexCLI:
                let root = try readJSON(files.codexHooks)
                return try writeJSON(placingPromptHook(in: root, of: files.codexHooks, command: HookCommand.guarded(app.promptHook), timeout: 30),
                                     over: root, to: files.codexHooks)
            case .antigravity:
                let root = try readJSON(files.agyHooks)
                return try writeJSON(placingAgyHook(in: root), over: root, to: files.agyHooks)
            case .pi:
                return false
            }
        }()) ?? false
    }

    /// Remove the Stop hook of 1.x, whose script no longer ships.
    public func removeOldClaudeStopHook() {
        guard let settings = try? readJSON(files.claudeSettings),
              let cleaned = try? removingHook(from: settings, event: "Stop", of: files.claudeSettings) else { return }
        _ = try? writeJSON(cleaned, over: settings, to: files.claudeSettings)
    }

    /// Whether the Codex hook still sits in config.toml, where versions before 2.0 wrote it.
    public var codexHookIsInline: Bool {
        (try? readText(files.codexConfig)).map(CodexConfigTOML.hasOwnInlineHook) ?? false
    }

    /// Point every agent that already has our `speak` server at its new address, after the port
    /// changed. An agent without the server is left alone: the user may have removed it. Pi reads
    /// the port itself. Returns one line per file for the log.
    public func repointServers() -> [String] {
        var log: [String] = []
        func attempt(_ file: URL, _ change: () throws -> Bool) {
            do {
                if try change() { log.append("\(files.shown(file)) now points to \(app.speakURL)") }
            } catch {
                log.append("\(files.shown(file)) left alone: \((error as? Refusal)?.message ?? error.localizedDescription)")
            }
        }
        for (file, name, key) in [(files.claudeJSON, Self.claudeServer, "url"), (files.agyMCPConfig, Self.agyServer, "serverUrl")] {
            attempt(file) {
                let root = try readJSON(file)
                guard (root["mcpServers"] as? [String: Any])?[name] is [String: Any] else { return false }
                return try writeJSON(settingServer(name, [key: app.speakURL], urlKey: key, in: root, of: file), over: root, to: file)
            }
        }
        attempt(files.codexConfig) {
            let toml = try readText(files.codexConfig)
            guard case .table = CodexConfigTOML.speakServer(in: toml),
                  let updated = CodexConfigTOML.settingOwnMCPServerURL(app.speakURL, in: toml), updated != toml else { return false }
            try write(updated, to: files.codexConfig)
            return true
        }
        return log
    }

    // MARK: - Edits

    private func placingPromptHook(in root: [String: Any], of file: URL, command: String, timeout: Int? = nil) throws -> [String: Any] {
        try checkShape(root, event: Self.promptEvent, of: file)
        var hook: [String: Any] = ["type": "command", "command": command]
        if let timeout { hook["timeout"] = timeout }
        return HooksJSON.upsertingOwnHook(in: root, event: Self.promptEvent, hook: hook)
    }

    private func removingHook(from root: [String: Any], event: String, of file: URL) throws -> [String: Any] {
        try checkShape(root, event: event, of: file)
        return HooksJSON.containsOwnHook(root, event: event) ? HooksJSON.removingOwnHooks(from: root, event: event) : root
    }

    private func checkShape(_ root: [String: Any], event: String, of file: URL) throws {
        guard HooksJSON.canEdit(root, event: event) else {
            throw Refusal(message: "The hooks in \(files.shown(file)) are not in the form this agent uses. Fix the file, then try again.")
        }
    }

    /// Antigravity keeps hooks under a name per tool, without groups: seen as the shape
    /// `HooksJSON` edits.
    private func agyAsGroups(_ root: [String: Any]) -> [String: Any] {
        let entries = (root[Self.agyServer] as? [String: Any])?[Self.agyEvent] as? [[String: Any]] ?? []
        return ["hooks": [Self.agyEvent: [["hooks": entries]]]]
    }

    private func settingAgyEntries(from grouped: [String: Any], in root: [String: Any]) -> [String: Any] {
        let groups = (grouped["hooks"] as? [String: Any])?[Self.agyEvent] as? [[String: Any]] ?? []
        let entries = groups.flatMap { $0["hooks"] as? [[String: Any]] ?? [] }
        var own = root[Self.agyServer] as? [String: Any] ?? [:]
        own[Self.agyEvent] = entries.isEmpty ? nil : entries
        var root = root
        root[Self.agyServer] = own.isEmpty ? nil : own
        return root
    }

    private func placingAgyHook(in root: [String: Any]) -> [String: Any] {
        let hook: [String: Any] = ["type": "command", "command": HookCommand.guardedAnsweringJSON(app.agyHook), "timeout": 10]
        return settingAgyEntries(from: HooksJSON.upsertingOwnHook(in: agyAsGroups(root), event: Self.agyEvent, hook: hook), in: root)
    }

    private func removingAgyHook(from root: [String: Any]) -> [String: Any] {
        settingAgyEntries(from: HooksJSON.removingOwnHooks(from: agyAsGroups(root), event: Self.agyEvent), in: root)
    }

    private func settingServer(_ name: String, _ entry: [String: Any], urlKey: String,
                               in root: [String: Any], of file: URL) throws -> [String: Any] {
        guard root["mcpServers"] == nil || root["mcpServers"] is [String: Any] else {
            throw Refusal(message: "\"mcpServers\" in \(files.shown(file)) is not a list of servers. Fix the file, then try again.")
        }
        var servers = root["mcpServers"] as? [String: Any] ?? [:]
        // Keys the user added to our entry stay, unless it was for a program instead of an address.
        let old = servers[name] as? [String: Any] ?? [:]
        servers[name] = old[urlKey] == nil ? entry : old.merging(entry) { _, new in new }
        var root = root
        root["mcpServers"] = servers
        return root
    }

    private func removingServer(_ name: String, from root: [String: Any]) -> [String: Any] {
        guard var servers = root["mcpServers"] as? [String: Any] else { return root }
        servers[name] = nil
        var root = root
        root["mcpServers"] = servers
        return root
    }

    // MARK: - Files

    private func outcome(_ work: () throws -> String) -> Outcome {
        do {
            return (true, try work())
        } catch {
            return (false, (error as? Refusal)?.message ?? error.localizedDescription)
        }
    }

    private func isLink(_ url: URL) -> Bool {
        (try? FileManager.default.destinationOfSymbolicLink(atPath: url.path)) != nil
    }

    private func readData(_ file: URL) throws -> Data? {
        do {
            return try AgentConfigFile.read(file)
        } catch {
            throw Refusal(message: "\(files.shown(file)) can't be read. Check its permissions, then try again.")
        }
    }

    private func readText(_ file: URL) throws -> String {
        guard let data = try readData(file) else { return "" }
        guard let text = String(data: data, encoding: .utf8) else {
            throw Refusal(message: "\(files.shown(file)) is not plain text (UTF-8). Fix the file, then try again.")
        }
        return text
    }

    private func readJSON(_ file: URL) throws -> [String: Any] {
        guard let root = HooksJSON.existingObject(try readData(file)) else {
            throw Refusal(message: "\(files.shown(file)) isn't valid JSON. Fix it, then try again.")
        }
        return root
    }

    private func write(_ text: String, to file: URL) throws {
        try write(Data(text.utf8), to: file)
    }

    private func write(_ data: Data, to file: URL, newFileMode: mode_t = 0o644) throws {
        do {
            try AgentConfigFile.write(data, to: file, newFileMode: newFileMode)
        } catch AgentConfigFile.Problem.notWritable(let why) {
            throw Refusal(message: "\(files.shown(file)) can't be written: \(why).")
        } catch {
            throw Refusal(message: "\(files.shown(file)) can't be read. Check its permissions, then try again.")
        }
    }

    /// Write `new` unless it says the same as `old`: an unchanged file keeps its own layout.
    private func writeJSON(_ new: [String: Any], over old: [String: Any], to file: URL, newFileMode: mode_t = 0o644) throws -> Bool {
        if NSDictionary(dictionary: new).isEqual(to: old) { return false }
        guard let text = HooksJSON.render(new) else {
            throw Refusal(message: "\(files.shown(file)) holds something that can't be written back.")
        }
        try write(Data(text.utf8), to: file, newFileMode: newFileMode)
        return true
    }
}
