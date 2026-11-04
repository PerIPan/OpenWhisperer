import Foundation

/// A voice id resolved to the Pocket voice that speaks it.
public struct TTSVoiceRoute: Sendable, Equatable {
    /// The Pocket voice's name (`heart`, `jane`).
    public let voice: String
    /// The ISO code of a voice in one of Pocket's six other languages (`de`); nil for the English
    /// voices, which never get a reply-language line.
    public let language: String?

    public init(voice: String, language: String? = nil) {
        self.voice = voice
        self.language = language
    }
}

/// Resolves a `tts_voice` string to the Pocket voice that speaks it. Pure and dependency-free so
/// it unit-tests under Command Line Tools.
///
/// **Owner, 3 Nov 2026: Pocket TTS is the only engine.** Kokoro and Supertonic-3 were removed and
/// nothing replaces them, so every id resolves to a Pocket voice: a Pocket id as it is, a stored
/// Kokoro or Supertonic-3 id (a per-project `OW_TTS_VOICE` may still name one) to the closest
/// Pocket voice (`VoiceMigration.pocketID(forLegacy:)`), anything else — empty, unknown — to the
/// default voice. Before that date an unknown id went to Kokoro's af_heart "rather than silence";
/// that rule is gone with Kokoro.
public enum TTSVoiceRouter {
    /// What an unset `tts_voice` means: Heart on Pocket TTS (owner, 2026-10-29). The one place
    /// the default is written in Swift — the hook's `resolve_speak_args` must say the same, and
    /// `HookTests` holds them equal.
    public static let defaultVoice = PocketTTS.defaultVoiceID

    /// The Pocket voice `voiceID` is spoken in. Never fails: an id no voice answers to is the default.
    public static func voice(for voiceID: String) -> PocketVoice {
        if let voice = PocketTTS.voice(forID: voiceID) { return voice }
        if let mapped = VoiceMigration.pocketID(forLegacy: voiceID), let voice = PocketTTS.voice(forID: mapped) {
            return voice
        }
        return PocketTTS.voice(forID: defaultVoice)!
    }

    /// The Pocket voice that says `text` for `voiceID`, or nil when the line is **not spoken**. The
    /// whole step the app takes for every line, in order:
    ///
    /// 1. the id's voice (`voice(for:)`: a stored Kokoro or Supertonic-3 id mapped);
    /// 2. silence for a language Pocket has no model for (`TTSLanguageFollow.hasVoice`), for every
    ///    voice, English included — `detect` is a detector with no language constraints (owner,
    ///    3 Nov 2026: those languages get no voice);
    /// 3. for a six-language voice only, jane in the language the text is written in among Pocket's
    ///    seven (`TTSLanguageFollow.language`) — `pocketGuess`, a detector constrained to them, is
    ///    asked only here. The English voices never follow: Heart reading German stays Heart.
    public static func speaker(for voiceID: String, text: String,
                               detect: (String) -> TTSLanguageFollow.Guess?,
                               pocketGuess: () -> TTSLanguageFollow.Guess?) -> PocketVoice? {
        let voice = voice(for: voiceID)
        guard TTSLanguageFollow.hasVoice(text: text, detect: detect) else { return nil }
        guard voice.followsText else { return voice }
        let language = TTSLanguageFollow.language(forVoiceLanguage: voice.language, text: text, guess: pocketGuess())
        return PocketTTS.voice(named: voice.name, language: language) ?? voice
    }

    /// The voice's name and, for the six-language voices, its language.
    public static func route(_ voiceID: String) -> TTSVoiceRoute {
        let voice = voice(for: voiceID)
        return TTSVoiceRoute(voice: voice.name, language: voice.followsText ? voice.language : nil)
    }
}
