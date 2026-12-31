import SwiftUI
import OpenWhispererKit

/// Which coding agents can speak. All four are listed with their own status and
/// Connect button — you can run several agents, so a single-select picker misled.
struct AgentsTab: View {
    /// Connection state per platform, refreshed on appear and after each change.
    @State private var connections: [Platform: AgentConnection] = [:]
    /// Result of the most recent connect or disconnect, kept until the next one (failures must
    /// not vanish on a timer). `step` is what is left to do by hand.
    @State private var lastResult: (ok: Bool, message: String, step: String?)?
    /// Mirrors the stored voice so "Automatic" can name what it resolves to. Reloaded on
    /// appear, since the voice is changed on a different tab.
    @State private var selectedVoice = TTSVoiceRouter.defaultVoice
    @State private var selectedPersona = VoicePersona.automatic

    var body: some View {
        OWSections {
            OWCard {
                VStack(alignment: .leading, spacing: 10) {
                    OWCardHeader(title: "Coding agents", icon: OWSymbol.agents,
                                 help: "Connect an agent so its replies are spoken aloud. Connecting adds a hook and a speak tool to that agent's own settings, and Disconnect removes them. Only each agent's standard folder is used. An agent that runs with another settings folder, such as one set in CLAUDE_CONFIG_DIR or CODEX_HOME, gets no voice until the same lines are added there by hand: the question mark next to its name shows them.")

                    ForEach(Array(Platform.allCases.enumerated()), id: \.element) { index, platform in
                        if index > 0 { OWInternalDivider() }
                        agentRow(platform)
                    }
                }
            }

            // Persona sits with the agents, not with the voice: it is an instruction to the
            // model about the words it writes, and never reaches the synthesiser. Its own
            // card because it is not per-agent — the hooks never read `selected_platform`,
            // so one persona applies to every connected agent. Per-*project* variation is
            // the only axis there is, via OW_TTS_PERSONA.
            OWCard {
                VStack(alignment: .leading, spacing: 10) {
                    OWCardHeader(title: "Persona", icon: "theatermasks",
                                 help: "A light national character the model is told to adopt when it writes a spoken reply. Tone only: it never changes what gets done, and never changes how the voice sounds. Applies to every connected agent; override per project with OW_TTS_PERSONA.")

                    OWPickerRow(label: "Persona", labelWidth: 74) {
                        OWMenuPicker(selection: $selectedPersona,
                                     options: SettingsData.personaOptions(for: selectedVoice))
                            .frame(maxWidth: .infinity)
                    }
                    .onChange(of: selectedPersona) { _, newValue in
                        try? newValue.write(to: Paths.ttsPersona, atomically: true, encoding: .utf8)
                    }

                    if let line = VoicePersona.disclosure(voiceID: selectedVoice,
                                                          override: selectedPersona) {
                        Text(line)
                            .font(OWFont.caption())
                            .foregroundColor(OWColor.inkSoft)
                            .fixedSize(horizontal: false, vertical: true)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }

                    // The voice lives on another tab, so name the one Automatic is following
                    // — otherwise "Automatic (American)" is a claim with no visible source.
                    Text("Following \(SettingsData.voiceLabel(selectedVoice)), set in Settings → Voice.")
                        .font(OWFont.caption())
                        .foregroundColor(OWColor.inkFaint)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }

            if let result = lastResult {
                OWCard {
                    VStack(alignment: .leading, spacing: 6) {
                        // Disconnect answers in two lines or three: the mark stands on the first, as OWStatusLine's.
                        HStack(alignment: ThemeManager.drawsLines ? .firstTextBaseline : .center, spacing: 6) {
                            Image(systemName: result.ok ? "checkmark.circle.fill" : "exclamationmark.triangle.fill")
                                .font(.system(size: 10))
                                .foregroundColor(result.ok ? OWColor.live : OWColor.danger)
                                .owMark(spacing: 6)
                            Text(result.message)
                                .font(OWFont.body(11))
                                .foregroundColor(OWColor.ink)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        .owMarkedRow(spacing: 6)
                        // The post-connect step is a hard blocker, so it stays on screen
                        // instead of living in a tooltip.
                        if let step = result.step {
                            Text(step)
                                .font(OWFont.caption())
                                .foregroundColor(OWColor.inkSoft)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }
                }
            }

            IntegrationsCard()
        }
        .onAppear {
            refreshAll()
            loadPersona()
        }
    }

    private func agentRow(_ platform: Platform) -> some View {
        let connection = connections[platform] ?? .notConnected
        let isConnected = connection == .connected
        // On the flat page the mark stands on the name's line, and the buttons in the middle of the row.
        let lines = ThemeManager.drawsLines
        return HStack(alignment: lines ? .top : .center, spacing: 8) {
            Image(systemName: isConnected ? "checkmark.circle.fill" : "circle")
                .font(.system(size: 10))
                .foregroundColor(isConnected ? OWColor.live : OWColor.inkFaint)
                .frame(height: lines ? 17 : nil)
                .owMark(width: 14, spacing: 8)

            VStack(alignment: .leading, spacing: 1) {
                HStack(spacing: 4) {
                    Text(platform.label)
                        .font(OWFont.body(12))
                        .foregroundColor(OWColor.ink)
                    // Visible ⓘ: spells out exactly which files connecting touches.
                    OWInfoTip(text: connectHelp(for: platform))
                    // Setup instructions live next to the agent they describe, not beside the
                    // Connect button where a text link competed with the row's primary action.
                    Button { ConfigManager.showHookInstructions(for: platform) } label: {
                        Image(systemName: "questionmark.circle")
                            .font(.system(size: 11))
                            .foregroundColor(OWColor.inkFaint)
                    }
                    .buttonStyle(.plain)
                    .help("How it works")
                    .accessibilityLabel("How \(platform.label) works")
                }
                Text(connection.statusText)
                    .font(OWFont.caption())
                    .foregroundColor(isConnected ? OWColor.inkSoft : (connection == .notConnected ? OWColor.inkFaint : OWColor.warn))
                    .fixedSize(horizontal: false, vertical: true)
                if platform == .codexCLI, ConfigManager.codexHookRepaired {
                    Text("The hook pointed to a file that is gone, and now points to this app. Codex asks once more to approve it.")
                        .font(OWFont.caption())
                        .foregroundColor(OWColor.warn)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }

            Spacer(minLength: 6)

            Button(isConnected ? "Reconnect" : "Connect") { connect(platform) }
                .buttonStyle(OWRowButtonStyle(tinted: isConnected, urgent: !isConnected))
                .accessibilityLabel("\(isConnected ? "Reconnect" : "Connect") \(platform.label)")
                .frame(maxHeight: lines ? .infinity : nil)
            if connection.hasEntries {
                Button("Disconnect") { disconnect(platform) }
                    .buttonStyle(OWRowButtonStyle())
                    .accessibilityLabel("Disconnect \(platform.label)")
                    .frame(maxHeight: lines ? .infinity : nil)
            }
        }
        .fixedSize(horizontal: false, vertical: lines)
        .owMarkedRow(spacing: 8)
    }

    /// Re-read on every appear: the voice is chosen on another tab, and changing it can
    /// retire the override-only personas this picker offers beside a six-language voice.
    private func loadPersona() {
        if let saved = try? String(contentsOf: Paths.ttsVoice, encoding: .utf8) {
            let voice = saved.trimmingCharacters(in: .whitespacesAndNewlines)
            if SettingsData.allVoices.contains(where: { $0.id == voice }) { selectedVoice = voice }
        }
        var persona = VoicePersona.automatic
        if let saved = try? String(contentsOf: Paths.ttsPersona, encoding: .utf8) {
            let stored = saved.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
            if stored == VoicePersona.automatic || VoicePersona.forID(stored) != nil { persona = stored }
        }
        // A persona no longer offered for this voice falls back rather than sitting in the
        // picker with no matching row while the hook goes on applying it.
        if !SettingsData.personaOptions(for: selectedVoice).contains(where: { $0.id == persona }) {
            persona = VoicePersona.automatic
            try? persona.write(to: Paths.ttsPersona, atomically: true, encoding: .utf8)
        }
        selectedPersona = persona
    }

    private func connect(_ platform: Platform) {
        if OWClick.isRepeated() { return }   // a double click on Disconnect: Connect comes where it was
        let result = ConfigManager.applyHook(for: platform)
        lastResult = (result.success, result.message, result.success ? nextStep(for: platform) : nil)
        // Keep `selected_platform` pointing at the most recently connected agent —
        // it's what first-run instructions default to.
        if result.success { platform.save() }
        refreshAll()
    }

    private func disconnect(_ platform: Platform) {
        if OWClick.isRepeated() { return }   // a double click on Connect: Disconnect comes where it was
        let result = ConfigManager.disconnect(platform)
        lastResult = (result.success, "\(platform.label): \(result.message)", nil)
        refreshAll()
    }

    private func refreshAll() {
        connections = Dictionary(uniqueKeysWithValues: Platform.allCases.map { ($0, ConfigManager.connection(for: $0)) })
    }

    /// The manual step each agent needs after being connected.
    private func nextStep(for platform: Platform) -> String? {
        switch platform {
        case .claudeCode:
            return "Start a new Claude Code session to pick up the hook."
        case .codexCLI:
            return "Codex skips untrusted hooks. Approve the Open Whisperer hook once when Codex prompts you."
        case .pi:
            return "Run /reload in Pi to load the extension."
        case .antigravity:
            return "Start a new agy session to pick up the hook."
        }
    }

    private func connectHelp(for platform: Platform) -> String {
        switch platform {
        case .claudeCode:
            return "Adds a hook to ~/.claude/settings.json and the speak tool to ~/.claude.json. Everything else in those files is kept."
        case .codexCLI:
            return "Adds the speak tool to ~/.codex/config.toml and a hook to ~/.codex/hooks.json. Everything else in those files is kept."
        case .pi:
            return "Copies one file, openwhisperer.ts, into ~/.pi/agent/extensions/."
        case .antigravity:
            return "Adds the speak tool to ~/.gemini/config/mcp_config.json and a hook to ~/.gemini/config/hooks.json. Everything else in those files is kept."
        }
    }
}
