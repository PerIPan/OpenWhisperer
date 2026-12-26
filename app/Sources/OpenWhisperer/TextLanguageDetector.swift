import Foundation
import NaturalLanguage
import OpenWhispererKit

/// On-device language identification for the text `speak` hands Pocket TTS. Apple's
/// `NLLanguageRecognizer` — no model download, no network. The decisions (thresholds, codes,
/// silence, following) are `TTSLanguageFollow` / `TTSVoiceRouter.speaker` in Kit, where they are
/// tested; this only produces the two guesses they take.
enum TextLanguageDetector {
    /// The recognizer's top hypothesis with **no** language constraints, or nil when it has none.
    /// What decides whether a line is spoken at all (owner, 3 Nov 2026: a language Pocket has no
    /// model for gets no voice) — a recognizer limited to Pocket's seven would force a wrong
    /// guess instead (measured: Czech → Spanish at 0.97, Swedish → German at 0.92).
    static func guess(for text: String) -> TTSLanguageFollow.Guess? {
        top(text, constraints: [])
    }

    /// The top hypothesis among Pocket's seven languages only: fewer candidates, fewer confusions
    /// between close languages. Used only to choose among them, for a six-language voice.
    static func pocketGuess(for text: String) -> TTSLanguageFollow.Guess? {
        top(text, constraints: pocketLanguages)
    }

    /// Load Apple's language model now: the first detection of a process takes 38 ms, a later one
    /// 1 to 2 ms (measured, 24 Dec 2026), and one of either kind warms both.
    static func warmUp() {
        _ = guess(for: "Open Whisperer speaks this reply.")
    }

    private static let pocketLanguages: [NLLanguage] = PocketTTS.languages.map { NLLanguage(rawValue: $0) }

    private static func top(_ text: String, constraints: [NLLanguage]) -> TTSLanguageFollow.Guess? {
        let recognizer = NLLanguageRecognizer()
        if !constraints.isEmpty { recognizer.languageConstraints = constraints }
        recognizer.processString(text)
        guard let (language, confidence) = recognizer.languageHypotheses(withMaximum: 1).first else {
            return nil
        }
        return TTSLanguageFollow.Guess(language: language.rawValue, confidence: confidence)
    }
}
