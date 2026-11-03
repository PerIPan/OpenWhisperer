import Foundation

public struct TTSVoice: Sendable, Codable, Equatable {
    public let id: String
    public let name: String
    public let language: String
    public let region: String
    public let gender: String
    public var cached: Bool?

    public init(id: String, name: String, language: String, region: String, gender: String, cached: Bool? = nil) {
        self.id = id
        self.name = name
        self.language = language
        self.region = region
        self.gender = gender
        self.cached = cached
    }
}

public struct TTSVoiceGroup: Sendable {
    public let name: String
    public let voices: [TTSVoice]
    
    public init(name: String, voices: [TTSVoice]) {
        self.name = name
        self.voices = voices
    }
}

/// The voices Settings → Voice and the `list_voices` tool offer: exactly Pocket TTS's.
///
/// Owner, 3 Nov 2026: Pocket TTS is the only engine. Kokoro's 54 voices and Supertonic-3's 24
/// languages are gone, and a language Pocket has no model for gets no voice — the 2026-08-01 note
/// "do not re-narrow this list" (all 24 Supertonic languages) is superseded by that decision.
public enum TTSVoiceRegistry {
    public static let groups: [TTSVoiceGroup] = [
        TTSVoiceGroup(name: "English (US)", voices: englishVoices(region: "US")),
        TTSVoiceGroup(name: "English (UK)", voices: englishVoices(region: "UK")),
        // Alba: Pocket's voice-acted speaker, accent not documented — her own group, so neither
        // English header (and its persona caption) claims her.
        TTSVoiceGroup(name: "English", voices: englishVoices(region: "")),
    ] + languageGroups

    /// The names the six languages are shown under. They **must** equal the names
    /// `resolve_language_line()` emits in `hooks/voice-shared.sh` — the Voice tab caption and the
    /// model's nudge would otherwise disagree. `HookTests` asserts it.
    static let languageNames: [String: String] = [
        "es": "Spanish", "it": "Italian", "pt": "Portuguese", "nl": "Dutch", "de": "German", "fr": "French",
    ]

    /// jane in each of Pocket's six other languages, one group each, alphabetical. The language
    /// rides inside the id (`pocket:de:jane`), which is why Settings needs no language control.
    static var languageGroups: [TTSVoiceGroup] {
        PocketTTS.languageVoices.compactMap { voice -> TTSVoiceGroup? in
            guard let name = languageNames[voice.language] else { return nil }
            return TTSVoiceGroup(name: name, voices: [
                TTSVoice(id: voice.id, name: voice.displayName, language: name, region: voice.region, gender: voice.gender),
            ])
        }.sorted { $0.name < $1.name }
    }

    /// Pocket TTS's English voices of one accent: Heart (af_heart cloned onto Pocket, the default,
    /// ships with the app) and the stock voices, each downloaded on first use. Grouped by accent —
    /// each group's header shows one persona, which every row in it must share
    /// (`VoicePersonaChecks`). Their routes carry no language, so the language-line parity check
    /// passes them by.
    static func englishVoices(region: String) -> [TTSVoice] {
        PocketTTS.voices.filter { $0.region == region }.map {
            TTSVoice(id: $0.id, name: $0.displayName, language: "English", region: $0.region, gender: $0.gender)
        }
    }

    public static var allVoices: [TTSVoice] {
        groups.flatMap { $0.voices }
    }

    /// Distinct spoken languages — fewer than `groups.count`, since English is split into three
    /// accent groups.
    ///
    /// Exists so user-facing copy can count the roster instead of restating it. The About
    /// panel's hardcoded "9 languages, plus Supertonic-3 for Dutch, German, Polish,
    /// Russian and Ukrainian" survived the 2026-08-01 widening unnoticed and was wrong in
    /// the shipped build.
    public static var languageCount: Int {
        Set(allVoices.map(\.language)).count
    }
}
