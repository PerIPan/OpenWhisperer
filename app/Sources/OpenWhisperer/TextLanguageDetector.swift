import Foundation
import NaturalLanguage
import OpenWhispererKit

/// On-device language identification for the text `speak` hands a six-language voice (jane in
/// German, …), so the line can follow the language the model wrote rather than the one fused into
/// the voice id. Apple's `NLLanguageRecognizer` — no model download, no network. The decision
/// (thresholds, code normalization, "does Pocket speak it") is `TTSLanguageFollow` in Kit, where it
/// is tested.
enum TextLanguageDetector {
    /// Constrain the recognizer to Pocket's seven languages: fewer candidates means fewer confusions
    /// between close languages, and a language Pocket has no model for gets no voice anyway
    /// (owner, 3 Nov 2026). Before that date this was Supertonic-3's 31.
    private static let constraints: [NLLanguage] = PocketTTS.languages.map { NLLanguage(rawValue: $0) }

    /// The recognizer's top hypothesis for `text`, or nil when it has none.
    static func guess(for text: String) -> TTSLanguageFollow.Guess? {
        let recognizer = NLLanguageRecognizer()
        recognizer.languageConstraints = constraints
        recognizer.processString(text)
        guard let (language, confidence) = recognizer.languageHypotheses(withMaximum: 1).first else {
            return nil
        }
        return TTSLanguageFollow.Guess(language: language.rawValue, confidence: confidence)
    }
}
