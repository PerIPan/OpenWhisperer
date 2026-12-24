import Foundation

/// A file Pocket TTS needs, pinned by sha256: where it comes from and its name in Pocket's folder.
public struct PocketFile: Sendable, Equatable {
    /// Path under Pocket's folder (`models/pocket-tts/`), e.g. `voices/jane.safetensors`.
    public let name: String
    /// Where it is downloaded from — nil for a file that ships inside the app (Heart).
    public let url: URL?
    public let sha256: String
    public let bytes: Int

    public init(name: String, url: URL?, sha256: String, bytes: Int) {
        self.name = name
        self.url = url
        self.sha256 = sha256
        self.bytes = bytes
    }
}

/// One Pocket TTS model — one language: its weights, its tokenizer and the program's config for them.
public struct PocketModel: Sendable, Equatable {
    /// The release's name for the language (`english`, `spanish`, …). Its config is `<name>.yaml` in
    /// Pocket's folder; the six other languages keep their files in a folder of this name.
    public let name: String
    /// ISO 639-1 code (`en`, `es`, …), as voice ids, the hook's language map and the detector name it.
    public let language: String
    public let weights: PocketFile
    public let tokenizer: PocketFile
    /// The config the release program embeds for this model, with `{weights}` and `{tokenizer}` where
    /// its `hf://` addresses were: with those the program would reach the network at its start.
    let config: String

    public init(name: String, language: String, weights: PocketFile, tokenizer: PocketFile, config: String) {
        self.name = name
        self.language = language
        self.weights = weights
        self.tokenizer = tokenizer
        self.config = config
    }

    public var configName: String { "\(name).yaml" }

    /// The program's config for the checked weights and tokenizer. Paths in single quotes (YAML's
    /// plain scalars would end at " #"), a quote inside doubled.
    public func configText(weights: String, tokenizer: String) -> String {
        func quoted(_ path: String) -> String { "'" + path.replacingOccurrences(of: "'", with: "''") + "'" }
        return config
            .replacingOccurrences(of: "{weights}", with: quoted(weights))
            .replacingOccurrences(of: "{tokenizer}", with: quoted(tokenizer))
    }
}

/// One Pocket TTS voice: a precomputed voice state the program loads with `--voice`, on its model.
public struct PocketVoice: Sendable, Equatable {
    /// The name inside the id (`pocket:<name>`, `pocket:<language>:<name>`), lowercase.
    public let name: String
    public let displayName: String
    public let gender: String
    /// "US" / "UK", or "" where the speaker's accent is not documented (Alba).
    public let region: String
    /// The persona key the hook's `voice_persona_key()` gives this voice: `a` (American English)
    /// or `b` (British English), nil for none. **Mirrors the hook** — `HookTests` holds them equal.
    public let personaKey: Character?
    /// Loudness correction applied to the program's output, measured by Estia to sit at af_heart's
    /// level (Heart +1.0 dB; the stock voices are hotter and come down).
    public let gainDB: Double
    public let file: PocketFile
    /// Ships inside the app (Resources/pocket) — never downloaded.
    public let bundled: Bool
    /// The model the voice speaks on: English for the six English voices, a language's own for jane
    /// in the six others.
    public let model: PocketModel

    public init(name: String, displayName: String, gender: String, region: String, personaKey: Character?,
                gainDB: Double, file: PocketFile, bundled: Bool, model: PocketModel = PocketTTS.english) {
        self.name = name
        self.displayName = displayName
        self.gender = gender
        self.region = region
        self.personaKey = personaKey
        self.gainDB = gainDB
        self.file = file
        self.bundled = bundled
        self.model = model
    }

    public var language: String { model.language }

    /// Whether a line follows the language it is written in (`TTSLanguageFollow`): the six-language
    /// voices do — jane is jane in all seven, so the speaker stays — the English voices never do.
    public var followsText: Bool { language != PocketTTS.english.language }

    /// `pocket:<name>` for English (2.0.9's shape, unchanged), `pocket:<language>:<name>` for the six:
    /// the language rides inside the id, as it did in `supertonic:<language>:<style>`.
    public var id: String {
        followsText ? "\(PocketTTS.prefix)\(language):\(name)" : PocketTTS.prefix + name
    }
}

/// Pocket TTS (Kyutai Labs): the default English engine since 2.0.9, and the **only** engine since
/// the owner's decision of 3 Nov 2026 — Kokoro and Supertonic-3 were removed (Supertonic's upstream
/// was archived in Sept 2026, "Development and support have ended"), and **nothing replaces them**:
/// a line Pocket can't say (failed or late run, refused file, model not downloaded yet, resting
/// after failures) is not spoken by any other voice, and a language Pocket has no model for gets
/// no voice. It speaks English, and Spanish, Italian, Portuguese, Dutch, German and French in
/// jane's voice on each language's own model (`PocketLanguages.swift`, Estia's pins).
///
/// **What it is and how it runs — taken from Estia (local-assistant 0.9.8, `tools/voice/`), which
/// measured all of it; don't re-derive.** The pinned Rust program `pocket-tts` 3.3.0 (release
/// v4.0.1, MIT) is run **once per sentence**: text on stdin, a 24 kHz mono 16-bit WAV on stdout —
/// the format `AudioPlaybackEngine` already plays, so nothing is resampled. There is no resident
/// mode: the program's `serve` mode is a web server (CORS for kyutai.org, voices fetched from the
/// web), and the resident Python package measured slower on 4 of 5 lines. It runs on the **CPU**,
/// int8, under `sandbox-exec` (no network, no other program, no file written), so it never
/// queues behind WhisperKit on the Neural Engine.
///
/// Measured on an M3 MacBook Air, 16 GB, 2026-10-29 (Heart, warm page cache, process start and
/// model load included): a typical 80-character sentence (4.2 s of speech) in **360 ms on 1
/// thread, 305 ms on 2, 285 ms on 4**; Kokoro on the Neural Engine, warm and resident, 250–270 ms
/// for the same line. Two threads: near parity with Kokoro for the first sound, and the rest of a
/// reply is synthesized while the first sentence plays. Peak RSS 505 MB, transient per run.
///
/// **Heart** is Kokoro-82M's af_heart (hexgrad, Apache 2.0) cloned once onto Pocket TTS with
/// Kyutai's gated cloning model (`kyutai/pocket-tts` @ db04f0e6, CC BY 4.0) and written out by the
/// pinned program's `export-voice` — Estia's file, byte for byte. The **100M** model only: on the
/// 18M its questions lose their rise (−0.1 semitones against +3.2). The model files come from the
/// non-gated `kyutai/pocket-tts-without-voice-cloning`, which cannot clone a voice.
public enum PocketTTS {
    public static let prefix = "pocket:"
    public static let defaultVoiceName = "heart"
    public static var defaultVoiceID: String { prefix + defaultVoiceName }

    // MARK: - The program (bundled into the app by build-dmg.sh; HookTests holds the script's pins equal to these)

    public static let releaseURL = URL(string:
        "https://github.com/kyutai-labs/pocket-tts/releases/download/v4.0.1/pocket-tts-3.3.0-aarch64-apple-darwin.tar.gz")!
    public static let releaseTarballSHA256 = "ee9ca6c7c000ee72c5846e3a8ba01d08f56636d94a614d2259c3f12b8fd69afa"
    public static let programSHA256 = "447d95181e133b3fda268d248126041722cf1bdf767093f44f2a0d047ab192be"
    public static let licenseSHA256 = "23f18e03dc49df91622fe2a76176497404e46ced8a715d9d2b67a7446571cca3"

    // MARK: - The English model (downloaded on first run, each file at a pinned commit)

    static let hub = "https://huggingface.co/kyutai/pocket-tts-without-voice-cloning/resolve"
    static func hubURL(_ revision: String, _ path: String) -> URL { URL(string: "\(hub)/\(revision)/\(path)")! }
    static let modelRevision = "a7056f505a4a8ca72d8b5fb1440071d6f1a35739"

    /// The 100M English model. Its files keep 2.0.9's names at the top of Pocket's folder, so an
    /// installed model is never fetched again.
    public static let english = PocketModel(
        name: "english", language: "en",
        weights: PocketFile(
            name: "model.safetensors",
            url: hubURL(modelRevision, "languages/english/model.safetensors"),
            sha256: "4c56cbd171c63e8a26ea61f5d48b8a0cd8f3c51f4652c0ab9a19bfcced8c931d", bytes: 219_029_196),
        tokenizer: PocketFile(
            name: "tokenizer.json",
            url: hubURL("00eac05ed3d16bdc3f6b5d598874019c34a89214", "languages/english/tokenizer.json"),
            sha256: "f498428e1eafee50492f7be13dc9bfafcfc12e508cd0eb1b01c92ecd5d8c6687", bytes: 245_020),
        config: englishConfig)

    static func stockVoice(_ name: String, _ display: String, _ gender: String, _ region: String,
                           persona: Character?, gain: Double, revision: String = modelRevision,
                           sha256: String, bytes: Int) -> PocketVoice {
        PocketVoice(
            name: name, displayName: display, gender: gender, region: region, personaKey: persona, gainDB: gain,
            file: PocketFile(name: "voices/\(name).safetensors",
                             url: hubURL(revision, "languages/english/embeddings/\(name).safetensors"),
                             sha256: sha256, bytes: bytes),
            bundled: false)
    }

    /// Every voice, in picker order: Heart (ships with the app, the default), then the stock voices,
    /// downloaded the first time they are used (~6–7 MB each). Accents, for the personas: Jane is
    /// VCTK p339 (American, Pennsylvania), Eve p361 and Michael p360 (American, New Jersey), Vera
    /// p229 (English, Southern England); Alba MacKenna's accent is not documented, so she gets no
    /// persona — the same rule as any voice the hook can't place. Alba is listed as male: the
    /// owner's ear (Estia, 26 Oct: "alba & michael for males").
    public static let voices: [PocketVoice] = [
        PocketVoice(
            name: "heart", displayName: "Heart", gender: "Female", region: "US", personaKey: "a", gainDB: 1.0,
            file: PocketFile(name: "heart.safetensors", url: nil,
                             sha256: "60e5e6cbcac2f61554adcfc1ffd9830308802a3685db49489f5a14e8e65b5425",
                             bytes: 8_652_024),
            bundled: true),
        stockVoice("jane", "Jane", "Female", "US", persona: "a", gain: -4.0,
                   sha256: "f802b7b0ce91578dc5448e1cdf4827695e64a34cc6b2f95989dc335082522887", bytes: 7_325_496),
        stockVoice("eve", "Eve", "Female", "US", persona: "a", gain: -3.5,
                   revision: "a3055dcb533cf2ec90458008a01e7cef550bae2a",
                   sha256: "d31289743fdf306517925afb91e99c27b4d336c127013d2c4d1212791a41cf37", bytes: 6_145_848),
        stockVoice("vera", "Vera", "Female", "UK", persona: "b", gain: -5.5,
                   sha256: "fe136ebb9c88b65803e73ab8fc04fcc7faaa5aa790559bdab3d2382826eea44a", bytes: 6_686_520),
        stockVoice("alba", "Alba", "Male", "", persona: nil, gain: -7.0,
                   sha256: "5850f417028fb2bf6de31e5e395e56ee7a21ac0e52ef31aebd4a6a2847d72e9c", bytes: 6_244_152),
        stockVoice("michael", "Michael", "Male", "US", persona: "a", gain: -4.5,
                   sha256: "9f6538650ed3b664ab847d05244f51f04db22ce7ea00e2b285f51d91d6308ce0", bytes: 7_128_888),
    ]

    /// Every model, English first, then the six (`languageModels`).
    public static var models: [PocketModel] { [english] + languageModels }

    /// Every language Pocket speaks, by code: `en`, then the six. Nothing else has a voice.
    public static var languages: [String] { models.map(\.language) }

    /// Every voice: the six English ones, then jane in each of the six other languages.
    public static var allVoices: [PocketVoice] { voices + languageVoices }

    /// The model for a language code, nil for a language Pocket has no model for.
    public static func model(language: String) -> PocketModel? {
        models.first { $0.language == language.lowercased() }
    }

    /// The English voice of that name.
    public static func voice(named name: String) -> PocketVoice? {
        let key = name.lowercased()
        return voices.first { $0.name == key }
    }

    /// The voice of that name in a language (`en` included), nil when that language has no such voice.
    public static func voice(named name: String, language: String) -> PocketVoice? {
        let key = name.lowercased(), code = language.lowercased()
        return allVoices.first { $0.name == key && $0.language == code }
    }

    /// A voice id as every reader of one compares it: lowercase, with **all** whitespace removed,
    /// inside as well as around (`pocket: de:jane` is `pocket:de:jane`, `af_ heart` is `af_heart`).
    /// The hook (`tr -d '[:space:]'`) and the Pi extension (`/\s+/g`) normalize the same way, so an
    /// id names one voice in the app, the nudge and Pi alike (`HookTests`' `voiceIDParityFailures`).
    public static func normalizedID(_ id: String) -> String {
        String(id.unicodeScalars.filter { !CharacterSet.whitespacesAndNewlines.contains($0) }).lowercased()
    }

    /// The voice a `pocket:<name>` or `pocket:<language>:<name>` id names, nil for anything else (an
    /// unknown name or language included). An explicit `en` is English (`pocket:en:heart` is Heart).
    public static func voice(forID id: String) -> PocketVoice? {
        let trimmed = normalizedID(id)
        guard trimmed.hasPrefix(prefix) else { return nil }
        let parts = trimmed.dropFirst(prefix.count).split(separator: ":", omittingEmptySubsequences: false).map(String.init)
        switch parts.count {
        case 1: return voice(named: parts[0])
        case 2: return voice(named: parts[1], language: parts[0])
        default: return nil
        }
    }

    /// Whether `id` carries the Pocket prefix at all (known name or not).
    public static func isPocketID(_ id: String) -> Bool {
        normalizedID(id).hasPrefix(prefix)
    }

    // MARK: - One run

    /// CPU threads per run (`RAYON_NUM_THREADS`). Two: ~55 ms off the first sound against one,
    /// within ~20 ms of four (measured above); Estia uses one because Gemma owns that Mac's cores.
    public static let threads = 2

    /// The longest one run may take: a measured base and a few ms a character (Estia, 24–26 Oct: a
    /// 1,500-character text under 5 s; 10 ms a character survived a busy Mac where 5 ms did not).
    /// Past it the run is killed and the line is not spoken.
    public static func runSeconds(for text: String) -> TimeInterval { 2 + 0.01 * Double(text.count) }

    /// The most WAV bytes a run may write — two minutes of speech is 5.8 MB.
    public static let maxOutputBytes = 16 << 20

    public static let sandboxExec = "/usr/bin/sandbox-exec"

    /// Estia's profile, with the user's home in place of hers: no network, no other program, no
    /// file written, no signal to another process, no macOS service; the home is closed except
    /// Pocket's own folder, and the app bundle (program + Heart) is readable wherever it lives.
    /// SBPL takes the last matching rule, so the allows after the home deny reopen exactly those.
    public static let sandboxProfile = """
        (version 1)
        (allow default)
        (deny network*)
        (deny process-fork)
        (deny process-exec*)
        (allow process-exec (literal (param "PROGRAM_FILE")))
        (deny file-write*)
        (allow file-write* (literal "/dev/null"))
        (deny file-read* (subpath (param "HOME_DIR")))
        (allow file-read* (subpath (param "POCKET")))
        (allow file-read* (subpath (param "APP")))
        (deny signal)
        (allow signal (target self))
        (deny mach-lookup)
        """

    /// argv for one run: the sandbox wrapping the program, which reads its text from stdin and
    /// writes the WAV to stdout. Paths must already be resolved (`realpath`): the sandbox matches
    /// the real path, and `/var` → `/private/var` style links would otherwise slip past it.
    public static func arguments(program: String, config: String, voice: String,
                                 pocketFolder: String, app: String, home: String) -> [String] {
        sandboxed(program: program, pocketFolder: pocketFolder, app: app, home: home) + [
            "generate", "-q", "--quantize", "--config", config, "--voice", voice,
            "--text", "-", "--output-path", "-",
        ]
    }

    /// argv for the first start of a program file: it prints its version and ends. macOS checks a
    /// program the first time it runs, and a line's own limit has no room for that. Measured on
    /// 24 Dec 2026 on five fresh copies: 0.4 to 0.8 s for a first line, 0.2 to 0.4 s after this.
    public static func firstStartArguments(program: String, pocketFolder: String, app: String, home: String) -> [String] {
        sandboxed(program: program, pocketFolder: pocketFolder, app: app, home: home) + ["--version"]
    }
    /// The longest that start may take. Past it the program is stopped, and the voice is tried anyway.
    public static let firstStartSeconds: TimeInterval = 15

    private static func sandboxed(program: String, pocketFolder: String, app: String, home: String) -> [String] {
        [
            sandboxExec, "-p", sandboxProfile,
            "-D", "HOME_DIR=\(home)", "-D", "POCKET=\(pocketFolder)", "-D", "APP=\(app)",
            "-D", "PROGRAM_FILE=\(program)", program,
        ]
    }

    /// The run's whole environment — nothing of the app's own. `HF_HUB_OFFLINE` keeps the program
    /// from ever reaching for the network (the sandbox would refuse anyway).
    public static func environment(pocketFolder: String) -> [String: String] {
        ["PATH": "/usr/bin:/bin", "HOME": pocketFolder,
         "RAYON_NUM_THREADS": String(threads), "HF_HUB_OFFLINE": "1"]
    }

    /// The 100M English model's config, as Estia's (the program's own `english_2026-10.yaml`
    /// with the two paths left open).
    static let englishConfig = """
        # Default English model: identical weights to english_2026-10.yaml.

        weights_path: {weights}
        # Human evals preferred this model at 0.3 (equal WER/similarity/speech rate).
        default_temperature: 0.3


        # Replace characters that are absent from the training data.
        replace_characters:
          '’': "'"
          '‘': "'"

        flow_lm:
          insert_bos_before_voice: true
          dtype: float32
          flow:
            depth: 6
            dim: 512
          transformer:
            d_model: 1024
            hidden_scale: 4
            max_period: 10000
            num_heads: 16
            num_layers: 6
          lookup_table:
            dim: 1024
            n_bins: 4000
            tokenizer: tokenizers
            tokenizer_path: {tokenizer}

        mimi:
          dtype: float32
          sample_rate: 24000
          inner_dim: 32
          outer_dim: 512
          channels: 1
          frame_rate: 12.5
          seanet:
            dimension: 512
            channels: 1
            n_filters: 64
            n_residual_layers: 1
            ratios:
            - 6
            - 5
            - 4
            kernel_size: 7
            residual_kernel_size: 3
            last_kernel_size: 3
            dilation_base: 2
            pad_mode: constant
            compress: 2
          transformer:
            d_model: 512
            num_heads: 8
            num_layers: 2
            layer_scale: 0.01
            context: 250
            dim_feedforward: 2048
            input_dimension: 512
            output_dimensions:
            - 512
          quantizer:
            dimension: 32
            output_dimension: 512

        """
}

/// When to stop trying something for a while. For runs: three failures in a row rest Pocket —
/// 1, 5, then 30 minutes, every 30 after — so a broken install costs one slow line, not every
/// line (Estia's `SpeakingRetry`). For downloads (the model, a stock voice) one failure is enough
/// to wait, so a bad network can't start a fetch on every sentence. Any success clears it. While
/// resting, nothing is spoken (owner, 3 Nov 2026: no other voice stands in).
public struct PocketHealth: Sendable, Equatable {
    public static let runFailuresBeforeRest = 3
    public static let rests: [TimeInterval] = [60, 300, 1800]

    public let failuresBeforeRest: Int
    public private(set) var consecutiveFailures = 0
    public private(set) var restsTaken = 0
    public private(set) var restingUntil: Date?

    public init(failuresBeforeRest: Int = PocketHealth.runFailuresBeforeRest) {
        self.failuresBeforeRest = max(1, failuresBeforeRest)
    }

    public func isResting(at now: Date) -> Bool {
        guard let until = restingUntil else { return false }
        return now < until
    }

    public mutating func recordSuccess() {
        consecutiveFailures = 0
        restsTaken = 0
        restingUntil = nil
    }

    public mutating func recordFailure(at now: Date) {
        consecutiveFailures += 1
        guard consecutiveFailures >= failuresBeforeRest else { return }
        let rest = Self.rests[min(restsTaken, Self.rests.count - 1)]
        restsTaken += 1
        restingUntil = now.addingTimeInterval(rest)
        consecutiveFailures = 0
    }
}
