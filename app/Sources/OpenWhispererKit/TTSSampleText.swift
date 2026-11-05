import Foundation

/// One short spoken sample per language, for the Settings → Voice preview button.
///
/// The sample **must** be in the voice's own language: an English line read by German jane
/// would misrepresent the voice it is demonstrating.
///
/// Two clauses rather than one word: prosody — where a voice puts stress and how it handles a
/// sentence boundary — is most of what a preview is for, and a single word reveals none of it.
///
/// Since 3 Nov 2026 (owner: Pocket TTS is the only engine) only Pocket's seven languages have a
/// voice, so only they have a sample; the 24 Supertonic-3 and the Hindi, Japanese and Chinese
/// Kokoro samples went with those engines.
public enum TTSSampleText {
    /// Used for English and as the fallback for any language without an entry, so a voice
    /// added upstream still previews instead of failing silently.
    public static let fallback = "Hello, this is how I sound. I'll read your replies out loud."

    /// A wrong translation is audible, so treat corrections as bug fixes.
    ///
    /// **Every sample must be gender-neutral.** A language may one day ship a female and a male
    /// voice reading the same string, so a gendered first-person verb would be wrong half the
    /// time — and a preview is the one place that is maximally obvious.
    private static let samples: [String: String] = [
        "en": fallback,
        "fr": "Bonjour, voici à quoi ressemble ma voix. Je lirai tes réponses à voix haute.",
        "it": "Ciao, questa è la mia voce. Leggerò le tue risposte ad alta voce.",
        "es": "Hola, esta es mi voz. Leeré tus respuestas en voz alta.",
        "pt": "Olá, esta é a minha voz. Vou ler suas respostas em voz alta.",
        "de": "Hallo, so klinge ich. Ich lese deine Antworten laut vor.",
        "nl": "Hallo, zo klink ik. Ik lees je antwoorden hardop voor.",
    ]

    /// The ISO language a voice id speaks in: the Pocket voice it resolves to (`TTSVoiceRouter`), so
    /// a stored Kokoro or Supertonic-3 id previews as the voice it now maps to.
    public static func language(forVoiceID voiceID: String) -> String {
        TTSVoiceRouter.voice(for: voiceID).language
    }

    /// The sample to synthesize when previewing `voiceID`, always non-empty.
    public static func sample(forVoiceID voiceID: String) -> String {
        samples[language(forVoiceID: voiceID)] ?? fallback
    }
}
