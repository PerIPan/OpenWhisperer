import Foundation

/// Which of Pocket's languages a line in one of the six-language voices is spoken in.
///
/// A six-language voice fuses a language into its id (`pocket:de:jane`), but the text the model
/// hands `speak` need not be in that language — the user may have asked for English, or the
/// conversation may simply be in English. Reading English with the German model garbles it, so the
/// line follows the *text*: when an on-device language detector is confident, and Pocket has a
/// model for the detected language, that language wins over the voice's own. The speaker stays
/// jane, who speaks all seven, so the voice sounds the same either way. The English voices never
/// follow (Heart, Eve, Vera, Alba and Michael speak only English).
///
/// Before 3 Nov 2026 this followed Supertonic-3's 31 languages; Pocket TTS is the only engine since
/// (owner), so a language Pocket has no model for keeps the voice's own language — it gets no voice.
///
/// Pure and dependency-free so it unit-tests under Command Line Tools; the detector itself
/// (`NLLanguageRecognizer`) lives in the app target and feeds its top hypothesis in as a `Guess`.
public enum TTSLanguageFollow {
    /// A detector's best hypothesis for the language of some text.
    public struct Guess: Sendable, Equatable {
        /// The detector's tag, BCP-47-ish (`de`, `pt-BR`, `zh-Hans`). Case and region are
        /// normalized away here.
        public let language: String
        /// 0…1.
        public let confidence: Double

        public init(language: String, confidence: Double) {
            self.language = language
            self.confidence = confidence
        }
    }

    /// Below this the guess is ignored. Short or mixed text can score anywhere; a wrong switch
    /// (German jane suddenly reading German with the Dutch model) is worse than no switch.
    public static let minimumConfidence = 0.6

    /// Fewer letters than this and detectors are guessing ("Ja.", "OK.", "Nein!") — keep the
    /// voice's language. Letters, not characters: digits and punctuation carry no language.
    public static let minimumLetters = 12

    /// The language code (one of `PocketTTS.languages`) to speak `text` in.
    public static func language(forVoiceLanguage voiceLanguage: String, text: String, guess: Guess?) -> String {
        guard let guess, guess.confidence >= minimumConfidence else { return voiceLanguage }
        guard text.unicodeScalars.filter({ CharacterSet.letters.contains($0) }).count >= minimumLetters else {
            return voiceLanguage
        }
        let code = guess.language
            .split(whereSeparator: { $0 == "-" || $0 == "_" })
            .first.map { $0.lowercased() } ?? ""
        guard PocketTTS.languages.contains(code) else { return voiceLanguage }
        return code
    }
}
