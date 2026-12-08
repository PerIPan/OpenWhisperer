import Foundation

enum Paths {
    /// ~/Library/Application Support/OpenWhisperer
    static let appSupport: URL = {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? URL(fileURLWithPath: NSHomeDirectory()).appendingPathComponent("Library/Application Support")
        return base.appendingPathComponent("OpenWhisperer")
    }()

    /// App Resources directory (safe unwrap)
    private static let resources: URL = {
        Bundle.main.resourceURL ?? Bundle.main.bundleURL.appendingPathComponent("Contents/Resources")
    }()

    /// Bundled UserPromptSubmit hook (Claude Code + Codex voice-turn detection)
    static let voiceContextHook = resources.appendingPathComponent("hooks").appendingPathComponent("voice-context.sh")

    /// Bundled speak script
    static let speakScript = resources.appendingPathComponent("scripts").appendingPathComponent("speak.sh")

    /// Setup marker file
    static let setupComplete = appSupport.appendingPathComponent(".setup-complete")

    /// Log file (native TTS server)
    static let serverLog = appSupport.appendingPathComponent("server.log")
    static let setupLog = appSupport.appendingPathComponent("setup.log")

    // The collapsible-card expand prefs (setup_expanded / voice_settings_expanded /
    // server_expanded) died with the pop-over — the tabbed Settings window has no
    // collapsible cards. Removed 2026-07-20.

    /// Where the app downloads its models: Whisper (WhisperKit) and Pocket TTS. (The removed
    /// Kokoro and Supertonic-3 engines kept theirs in ~/.cache/fluidaudio/Models — see
    /// `ModelStorage.removedEngineLocations`.)
    static let modelsDir = appSupport.appendingPathComponent("models")
    /// WhisperKit's HuggingFace hub root. Kept under Application Support rather than
    /// the user's (often iCloud-synced) ~/Documents, mirroring the legacy
    /// ~/Documents/huggingface layout so a one-time move suffices.
    static let whisperHubBase = modelsDir.appendingPathComponent("huggingface")

    /// Auto-submit flag file (read in-process by the Swift app)
    static let autoSubmitFlag = appSupport.appendingPathComponent("auto_submit")

    /// Auto-focus app file (target app name, read in-process by the Swift app)
    static let autoFocusApp = appSupport.appendingPathComponent("auto_focus_app")

    /// Auto-focus "with return" flag — return to origin app after text insertion
    static let autoFocusReturn = appSupport.appendingPathComponent("auto_focus_return")

    /// STT language file (language hint for in-process WhisperKit STT;
    /// absent/"auto" = model auto-detect)
    static let sttLanguage = appSupport.appendingPathComponent("stt_language")

    /// "Translate to English" flag — presence means on, matching `autoSubmitFlag`.
    /// Whisper's translate task is X->English only, so there is no target to store.
    static let sttTranslate = appSupport.appendingPathComponent("stt_translate")

    /// "Mute Spoken Replies" (menubar) — presence means muted. Read by the `speak` tool and
    /// `/v1/audio/play` here, and by the hooks + Pi extension (which then skip the speak nudge).
    /// Written only by `DictationManager.setRepliesMuted(_:)`.
    static let ttsMuted = appSupport.appendingPathComponent("tts_muted")

    /// Pocket TTS's folder: the model (weights + tokenizer, ~219 MB, first run), the stock voices
    /// downloaded on first use, and the config the program reads. The program itself and Heart
    /// live in the app bundle. The sandbox each run is under can read this folder and nothing else
    /// of the home — see `PocketTTS.sandboxProfile`.
    static let pocketFolder = appSupport.appendingPathComponent("models/pocket-tts")

    /// The port the TTS/MCP server last bound (absent = 8000). Every agent config points at it;
    /// see `TTSPort`. Written only by `ServerManager.startAll()`, read by the Pi extension too.
    static let ttsPort = appSupport.appendingPathComponent("tts_port")

    /// Update check (Settings → General). Presence of `update_check_off` = the user turned it
    /// off; `update_check` memoises the last successful check (unix time, latest tag).
    static let updateCheckOff = appSupport.appendingPathComponent("update_check_off")
    static let updateCheckMemo = appSupport.appendingPathComponent("update_check")

    /// Optional STT glossary (comma/newline-separated terms; see VocabularyCorrector).
    static let sttVocabulary = appSupport.appendingPathComponent("stt_vocabulary")

    /// TTS voice file (the app speaks in it; voice-shared.sh and Pi read it for the nudge)
    static let ttsVoice = appSupport.appendingPathComponent("tts_voice")
    /// Selected appearance (see `OWTheme`); absent means the default cream.
    static let uiTheme = appSupport.appendingPathComponent("ui_theme")

    /// TTS spoken-summary style/length: terse | normal | rich | full. Read by
    /// voice-context.sh to shape the nudge; overridable per-project via OW_TTS_STYLE.
    static let ttsStyle = appSupport.appendingPathComponent("tts_style")

    /// Legacy name for `ttsStyle` (pre-rename). Migrated to `tts_style` on launch.
    static let legacyVoiceDetail = appSupport.appendingPathComponent("voice_detail")

    /// When replies are spoken: `voice` (default — only dictated turns) | `always` |
    /// `needed` (the model decides). Read by voice-shared.sh (all hooks) and Pi's extension;
    /// overridable per-project via OW_TTS_RESPONSE.
    static let ttsResponseMode = appSupport.appendingPathComponent("tts_response_mode")

    /// Voice-turn signal (hash + unix timestamp) written by the app on each
    /// dictation; read & claimed by the UserPromptSubmit hook (voice-context.sh).
    static let voiceTurn = appSupport.appendingPathComponent("voice_turn")


    /// Push-to-talk hotkey preference (ctrl, option, cmd, fn)
    static let pttHotkey = appSupport.appendingPathComponent("ptt_hotkey")

    /// Interaction mode preference (pressToTalk, holdToTalk, handsFree)
    static let interactionMode = appSupport.appendingPathComponent("interaction_mode")

    /// Silence threshold for hands-free mode (seconds, default 3)
    static let silenceThreshold = appSupport.appendingPathComponent("silence_threshold")

    /// Persona override (`auto` = follow the voice, else a `VoicePersona` id). Read by
    /// `resolve_flavor()` in voice-shared.sh; `OW_TTS_PERSONA` overrides it per project.
    static let ttsPersona = appSupport.appendingPathComponent("tts_persona")

    /// TTS volume file (read only by the app's own player; speak.sh uses TTS_VOLUME)
    static let ttsVolume = appSupport.appendingPathComponent("tts_volume")

    // `tts_speed` (the Speed slider) is no longer read: Pocket TTS, the only engine since
    // 3 Nov 2026, has no speed control. An existing file is left where it is (a few bytes).

    /// What `ConfigManager.migrateVoiceToPocket()` moved, for Diagnostics: "<old> → <new>".
    static let voiceMovedNote = appSupport.appendingPathComponent(".voice-moved-to-pocket")

    /// Legacy (pre menubar-history): the overlay resize grip's persisted line count.
    /// Kept only so `ConfigManager.removeLegacyOverlayLines()` can delete stale files.
    static let legacyOverlayLines = appSupport.appendingPathComponent("overlay_lines")

    /// Overlay visibility flag — present when the user hid the floating overlay
    /// (menu toggle off, or the overlay's X button). Absent = show on launch.
    static let overlayHidden = appSupport.appendingPathComponent("overlay_hidden")

    /// Overlay style: wave (default) | led_bars | graph | curtain (see OverlayStyle.parse).
    static let overlayStyle = appSupport.appendingPathComponent("overlay_style")

    /// Overlay window size ("WxH", e.g. "220x84"; see OverlaySize.parse).
    static let overlaySize = appSupport.appendingPathComponent("overlay_size")
    /// Wave-overlay transcript-line count (0…3), the 1.6.0 resize-grip pref.
    static let overlayLines = appSupport.appendingPathComponent("overlay_lines")

    /// Most recently connected agent (claudeCode, codexCLI, pi, antigravity)
    static let selectedPlatform = appSupport.appendingPathComponent("selected_platform")

    /// Claude Code settings
    static let claudeSettings: URL = {
        FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent(".claude").appendingPathComponent("settings.json")
    }()

    /// Claude Code user config (~/.claude.json) — holds user-scope MCP servers under `mcpServers`.
    static let claudeJSON: URL = {
        FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(".claude.json")
    }()

    /// Codex CLI config (~/.codex/config.toml) — holds the `speak` MCP server.
    static let codexConfig: URL = {
        FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent(".codex").appendingPathComponent("config.toml")
    }()

    /// Codex CLI hooks (~/.codex/hooks.json) — holds the UserPromptSubmit hook. Codex reads
    /// hooks from either file but warns when one layer carries both, and other tools already
    /// keep theirs here, so the hook lives here rather than inline in config.toml.
    static let codexHooks: URL = {
        FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent(".codex").appendingPathComponent("hooks.json")
    }()

    /// Pi coding agent — bundled extension source (Resources/pi/openwhisperer.ts).
    static let piExtensionSource = resources.appendingPathComponent("pi").appendingPathComponent("openwhisperer.ts")

    /// Pi coding agent — install destination (~/.pi/agent/extensions/openwhisperer.ts).
    static let piExtensionDest: URL = {
        FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent(".pi").appendingPathComponent("agent")
            .appendingPathComponent("extensions").appendingPathComponent("openwhisperer.ts")
    }()

    /// Bundled PreInvocation hook (Antigravity CLI voice-turn detection).
    static let agyPreInvocationHook = resources.appendingPathComponent("hooks").appendingPathComponent("agy-previnvocation.sh")

    /// Antigravity CLI global MCP config (~/.gemini/config/mcp_config.json) — holds the
    /// `speak` tool registration over its SSE (serverUrl) transport.
    static let agyMCPConfig: URL = {
        FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent(".gemini").appendingPathComponent("config").appendingPathComponent("mcp_config.json")
    }()

    /// Antigravity CLI global hooks config (~/.gemini/config/hooks.json) — holds the
    /// PreInvocation early-speak hook. Global, not per-workspace: confirmed live to fire for
    /// any workspace, matching how Claude/Codex/Pi are one-time, not per-project, installs.
    static let agyHooksConfig: URL = {
        FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent(".gemini").appendingPathComponent("config").appendingPathComponent("hooks.json")
    }()

    /// Ensure directories exist
    static func ensureDirectories() {
        // Owner-only perms — the support dir holds config + logs read by the local server (T2.5)
        try? FileManager.default.createDirectory(
            at: appSupport,
            withIntermediateDirectories: true,
            attributes: [.posixPermissions: 0o700]
        )
        // Tighten perms on a dir created by an older version (e.g. 0755 -> 0700)
        try? FileManager.default.setAttributes([.posixPermissions: 0o700], ofItemAtPath: appSupport.path)
    }
}
