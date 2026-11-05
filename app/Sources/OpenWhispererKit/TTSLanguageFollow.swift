import Foundation

/// Which language a line is spoken in — and whether it is spoken at all.
///
/// **Silence (owner, 3 Nov 2026).** Pocket TTS is the only engine and speaks seven languages;
/// a language it has no model for gets **no voice** ("OW stays silent in them"). Any model handed
/// Polish, Czech or Russian reads it as garble, so `hasVoice` decides, for **every** voice
/// (English included), whether the line is spoken: not when an unconstrained detector is sure it
/// is another language, and not when it is written mostly in another script (all seven are Latin
/// script; short lines in Cyrillic or CJK get no confident guess at all).
///
/// **Following.** A six-language voice fuses a language into its id (`pocket:de:jane`), but the
/// text the model hands `speak` need not be in it — the user may have asked for English. So a
/// spoken line follows the *text* among Pocket's seven (`language`): when a detector constrained
/// to those seven is confident, its language wins over the voice's own. The speaker stays jane,
/// who speaks all seven. The English voices never follow (Heart, Eve, Vera, Alba and Michael speak
/// only English). The whole step, id to voice, is `TTSVoiceRouter.speaker(for:text:detect:pocketGuess:)`.
///
/// Before 3 Nov 2026 this followed Supertonic-3's 31 languages and never silenced a line.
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

    /// Below this a guess is not followed. Short or mixed text can score anywhere; a wrong switch
    /// (German jane suddenly reading German with the Dutch model) is worse than no switch.
    public static let minimumConfidence = 0.6

    /// Below this a guess outside Pocket's seven does not silence a line. Higher than following's
    /// bar because a false silence loses a line the listener could have understood. Measured with
    /// NLLanguageRecognizer, unconstrained, on this Mac (4 Nov 2026): 249 lines in Pocket's seven
    /// (119 English, typical spoken summaries) and 57 Latin-script lines in 30 other languages. At
    /// 0.6, one Pocket line was silenced (Dutch "Alle tests slagen nu." → Danish, 0.71); at 0.8
    /// none, while 47 of the 57 others still were (48 at 0.6). The ten left are under 12 letters
    /// or read as a Pocket language (Afrikaans as Dutch, Galician as Spanish or Portuguese).
    public static let silenceConfidence = 0.8

    /// Fewer letters than this and detectors are guessing ("Ja.", "OK.", "Nein!") — keep the
    /// voice's language, and don't silence on a guess. Letters, not characters: digits and
    /// punctuation carry no language.
    public static let minimumLetters = 12

    /// The language code (one of `PocketTTS.languages`) to speak `text` in, for a voice whose own
    /// language is `voiceLanguage`. `guess` should come from a detector constrained to Pocket's
    /// seven; a guess outside them keeps the voice's own (`hasVoice` silences those lines first).
    public static func language(forVoiceLanguage voiceLanguage: String, text: String, guess: Guess?) -> String {
        guard let guess, guess.confidence >= minimumConfidence, enoughLetters(text) else { return voiceLanguage }
        let code = code(of: guess)
        guard PocketTTS.languages.contains(code) else { return voiceLanguage }
        return code
    }

    /// Whether `text` is spoken at all. `detect` is a language detector with **no** constraints,
    /// asked about the whole line (and, at most once more, about part of it). Not spoken:
    ///
    /// - a line written mostly in a script none of Pocket's seven languages uses;
    /// - a line `detect` is sure (`silenceConfidence`, `minimumLetters`) is in a language Pocket has
    ///   no model for — unless, without its capitalized words, it is surely (`minimumConfidence`)
    ///   one of the seven: names don't decide the language. Measured (4 Nov 2026): one foreign name
    ///   or phrase swung 5 of 61 English lines written to trip it ("Søren's branch has the fix." →
    ///   Danish 0.93); asking again without capitalized words left 1 ("We say smørrebrød for the
    ///   open sandwich in the menu copy.") and cost none of the 74 lines in other languages.
    ///   0 of 119 typical English summaries and 0 of 130 lines in the six others were silenced.
    public static func hasVoice(text: String, detect: (String) -> Guess?) -> Bool {
        if writtenInOtherScript(text) { return false }
        guard enoughLetters(text), let guess = detect(text), guess.confidence >= silenceConfidence,
              !isPocketLanguage(code(of: guess)) else { return true }
        let rest = withoutCapitalizedWords(text)
        guard rest.unicodeScalars.contains(where: { CharacterSet.letters.contains($0) }),
              let second = detect(rest), second.confidence >= minimumConfidence else { return false }
        return PocketTTS.languages.contains(code(of: second))
    }

    /// `text` without the words whose first letter is a capital — names, mostly — joined by single
    /// spaces. Punctuation around a word goes with it ("(Åsa's)").
    public static func withoutCapitalizedWords(_ text: String) -> String {
        text.split(whereSeparator: { $0.isWhitespace }).filter { word in
            !(word.first(where: { $0.isLetter })?.isUppercase ?? false)
        }.joined(separator: " ")
    }

    /// One of Pocket's seven, or no language at all (`und` is the recognizer's "undetermined", an
    /// empty tag nothing): neither silences a line.
    static func isPocketLanguage(_ code: String) -> Bool {
        code.isEmpty || code == "und" || PocketTTS.languages.contains(code)
    }

    /// More of the text's letters are in another script than in Latin — Cyrillic, Greek, Arabic,
    /// Hebrew, Devanagari, Han, kana, Hangul, … None of Pocket's seven is written in one.
    /// Combining marks don't count either way (a decomposed "é" is a Latin letter and a mark).
    public static func writtenInOtherScript(_ text: String) -> Bool {
        var latin = 0, other = 0
        for scalar in text.unicodeScalars {
            switch scalar.properties.generalCategory {
            case .uppercaseLetter, .lowercaseLetter, .titlecaseLetter, .modifierLetter, .otherLetter:
                if isLatin(scalar) { latin += 1 } else { other += 1 }
            default:
                continue
            }
        }
        return other > latin
    }

    /// The bare lowercase code of a detector tag: `pt-BR` → `pt`, `zh-Hans` → `zh`.
    static func code(of guess: Guess) -> String {
        guess.language.split(whereSeparator: { $0 == "-" || $0 == "_" }).first.map { $0.lowercased() } ?? ""
    }

    static func enoughLetters(_ text: String) -> Bool {
        text.unicodeScalars.filter { CharacterSet.letters.contains($0) }.count >= minimumLetters
    }

    /// Latin script's letter blocks: ASCII, Latin-1, Extended-A/B, IPA, Extended Additional
    /// (Vietnamese), Extended-C/D/E, the ligatures and the fullwidth forms.
    static func isLatin(_ scalar: Unicode.Scalar) -> Bool {
        switch scalar.value {
        case 0x41...0x5A, 0x61...0x7A, 0xAA, 0xBA, 0xC0...0x24F, 0x250...0x2AF, 0x1D00...0x1DBF,
             0x1E00...0x1EFF, 0x2C60...0x2C7F, 0xA720...0xA7FF, 0xAB30...0xAB6F, 0xFB00...0xFB06,
             0xFF21...0xFF3A, 0xFF41...0xFF5A:
            return true
        default:
            return false
        }
    }
}
