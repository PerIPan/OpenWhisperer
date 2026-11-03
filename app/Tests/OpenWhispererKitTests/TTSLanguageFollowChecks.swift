import Foundation
import OpenWhispererKit

/// `TTSLanguageFollow` decides which of Pocket's languages a line in one of the six-language voices
/// (jane in German, French, …) is spoken in: the language the text is written in when a detector is
/// confident and Pocket has a model for it, else the voice's own. The detector itself
/// (NaturalLanguage) lives in the app target; this is the pure decision.
func ttsLanguageFollowFailures() -> [String] {
    var failures: [String] = []

    func expect(_ voice: String, _ text: String, _ guess: TTSLanguageFollow.Guess?, _ want: String, _ label: String) {
        let got = TTSLanguageFollow.language(forVoiceLanguage: voice, text: text, guess: guess)
        if got != want {
            failures.append("TTSLanguageFollow [\(label)]: expected \(want), got \(got)")
        }
    }
    let english = "I'll be there in ten minutes, don't worry about it."
    let german = "Ich bin in zehn Minuten da, mach dir keine Sorgen."

    // A German voice handed English text would read it with the German model; a confident English
    // guess takes the sentence to English jane instead.
    expect("de", english, .init(language: "en", confidence: 0.95), "en", "german voice, english text")
    // The voice's own language stays the voice's own language.
    expect("de", german, .init(language: "de", confidence: 0.98), "de", "german voice, german text")
    // No guess at all → the voice's language, never a crash or an empty code.
    expect("de", english, nil, "de", "no guess")
    // A shaky guess is not worth switching on.
    expect("de", english, .init(language: "en", confidence: 0.4), "de", "low confidence")
    // Short text ("Ja.", "OK.") is where detectors are least reliable — keep the voice's language.
    expect("de", "Ja.", .init(language: "en", confidence: 0.9), "de", "too short to trust")
    // A detected language Pocket has no model for keeps the voice's language (owner, 3 Nov 2026:
    // those languages get no voice of their own).
    expect("de", "这是一个足够长的中文句子来测试。", .init(language: "zh-Hans", confidence: 0.99), "de", "chinese: no model")
    expect("nl", "To jest wystarczająco długie zdanie po polsku.", .init(language: "pl", confidence: 0.95), "nl", "polish: no model")
    expect("fr", "Это достаточно длинное предложение по-русски.", .init(language: "ru", confidence: 0.95), "fr", "russian: no model")
    // Detector tags carry regions and case; the bare lowercase code is what counts.
    expect("nl", "Eu vou estar lá em dez minutos, não se preocupe.", .init(language: "pt-BR", confidence: 0.9), "pt", "region subtag stripped")
    expect("nl", german, .init(language: "DE", confidence: 0.9), "de", "uppercase tag")
    // Letters, not characters, decide "too short": punctuation and digits don't count.
    expect("de", "12345 !!! ... ???", .init(language: "en", confidence: 0.9), "de", "digits and punctuation aren't letters")
    // Every one of Pocket's languages can be followed into.
    for code in PocketTTS.languages where code != "de" {
        expect("de", english, .init(language: code, confidence: 0.9), code, "follows into \(code)")
    }

    return failures
}
