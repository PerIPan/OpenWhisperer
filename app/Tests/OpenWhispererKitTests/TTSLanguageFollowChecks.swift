import Foundation
import OpenWhispererKit

/// `TTSLanguageFollow` makes two decisions about a line, both pure (the detector itself,
/// NaturalLanguage, lives in the app target and feeds its top hypotheses in):
///
/// - `hasVoice`: whether the line is spoken at all. Owner, 3 Nov 2026: a language Pocket has no
///   model for gets **no voice** — not the voice's own model reading it. Decided on the detector's
///   *unconstrained* guess, for every voice, English included.
/// - `language`: for a six-language voice (jane in German, …), which of Pocket's seven languages a
///   spoken line is said in — decided on a guess constrained to those seven.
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

    // MARK: language — choosing among Pocket's seven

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
    // Detector tags carry regions and case; the bare lowercase code is what counts.
    expect("nl", "Eu vou estar lá em dez minutos, não se preocupe.", .init(language: "pt-BR", confidence: 0.9), "pt", "region subtag stripped")
    expect("nl", german, .init(language: "DE", confidence: 0.9), "de", "uppercase tag")
    // Letters, not characters, decide "too short": punctuation and digits don't count.
    expect("de", "12345 !!! ... ???", .init(language: "en", confidence: 0.9), "de", "digits and punctuation aren't letters")
    // Every one of Pocket's languages can be followed into.
    for code in PocketTTS.languages where code != "de" {
        expect("de", english, .init(language: code, confidence: 0.9), code, "follows into \(code)")
    }

    // MARK: hasVoice — silence for a language Pocket has no model for

    /// `guess` is the detector's answer for the whole line, `rest` for anything else it is asked
    /// (the line without its capitalized words).
    func spoken(_ text: String, _ guess: TTSLanguageFollow.Guess?, _ want: Bool, _ label: String,
                rest: TTSLanguageFollow.Guess? = nil) {
        let got = TTSLanguageFollow.hasVoice(text: text, detect: { $0 == text ? guess : rest })
        if got != want {
            failures.append("TTSLanguageFollow.hasVoice [\(label)]: expected \(want ? "spoken" : "silent"), got \(got ? "spoken" : "silent")")
        }
    }
    // Pocket's own languages are spoken.
    spoken(english, .init(language: "en", confidence: 0.99), true, "english")
    spoken(german, .init(language: "de", confidence: 0.98), true, "german")
    spoken("Le déploiement a réussi et la page est en ligne.", .init(language: "fr", confidence: 1.0), true, "french")
    spoken(english, nil, true, "no guess, latin script")
    // Detector results measured on this Mac (NLLanguageRecognizer, no constraints, 4 Nov 2026):
    // each confident guess outside Pocket's seven is silent.
    spoken("To jest wystarczająco długie zdanie po polsku.", .init(language: "pl", confidence: 1.0), false, "polish")
    spoken("Všechny testy prošly a nasazení se povedlo.", .init(language: "cs", confidence: 1.0), false, "czech")
    spoken("Alla tester går igenom och driftsättningen lyckades.", .init(language: "sv", confidence: 1.0), false, "swedish")
    spoken("Ska jeg slå sammen grenen nå?", .init(language: "nb", confidence: 0.94), false, "norwegian")
    spoken("Totes les proves passen i el desplegament ha anat bé.", .init(language: "ca", confidence: 1.0), false, "catalan")
    spoken("Tüm testler geçti ve dağıtım başarılı oldu.", .init(language: "tr", confidence: 1.0), false, "turkish")
    spoken("Tất cả các bài kiểm tra đều đạt và triển khai thành công.", .init(language: "vi", confidence: 1.0), false, "vietnamese")
    // Region and script subtags don't hide a language Pocket lacks.
    spoken("所有测试都通过了，部署成功。", .init(language: "zh-Hans", confidence: 1.0), false, "chinese, subtag")
    // Silence needs a surer guess than following does: a false silence loses a line the listener
    // could have understood. Measured: Dutch "Alle tests slagen nu." reads as Danish at 0.71 — at
    // 0.6 it would have been the one Pocket-language line of 249 silenced.
    spoken("Alle tests slagen nu.", .init(language: "da", confidence: 0.71), true, "dutch read as danish, below the silence bar")
    spoken("Alle tests består, og udrulningen lykkedes.", .init(language: "da", confidence: TTSLanguageFollow.silenceConfidence),
           false, "at the silence bar")
    // Too few letters to trust a guess: spoken (Latin script), as the follow rule.
    spoken("Dzięki, mam to.", .init(language: "pl", confidence: 1.0), true, "11 letters: too short to trust")
    // "und" is the recognizer's "undetermined", not a language.
    spoken(english, .init(language: "und", confidence: 1.0), true, "undetermined")
    // A line mostly in another script is none of Pocket's seven (all Latin script), at any length
    // and whatever the guess — short ones get no confident guess at all.
    spoken("Да.", .init(language: "bg", confidence: 0.91), false, "short cyrillic")
    spoken("Готово.", nil, false, "cyrillic, no guess")
    spoken("Это достаточно длинное предложение по-русски.", .init(language: "ru", confidence: 1.0), false, "russian")
    spoken("はい。", nil, false, "short japanese")
    spoken("すべてのテストに合格しました。", .init(language: "ja", confidence: 1.0), false, "japanese")
    spoken("好的。", .init(language: "zh-Hans", confidence: 0.57), false, "short chinese, low confidence")
    spoken("네.", nil, false, "short korean")
    spoken("Ναι.", .init(language: "el", confidence: 1.0), false, "short greek")
    spoken("نعم.", .init(language: "ar", confidence: 0.8), false, "short arabic")
    spoken("सभी परीक्षण पास हो गए और तैनाती सफल रही।", .init(language: "hi", confidence: 1.0), false, "hindi")
    // Even a wrong Pocket-language guess can't make another script spoken.
    spoken("Все тесты проходят.", .init(language: "en", confidence: 0.9), false, "cyrillic with a wrong guess")
    // A foreign word in a Latin-script line keeps the line.
    spoken("The Japanese word for yes is はい.", .init(language: "en", confidence: 0.9), true, "mostly latin, one foreign word")
    spoken("Le café est prêt, ça marche très bien.", nil, true, "accented latin")
    spoken("Le cafe\u{301} est pre\u{302}t, c\u{327}a marche tre\u{300}s bien.", nil, true, "decomposed accents are marks, not another script")
    // No letters at all: nothing to decide on, spoken.
    spoken("42.", nil, true, "digits only")

    // Names don't decide the language. One foreign name can carry the whole-line guess (measured:
    // "Søren's branch has the fix." → Danish 0.93; "Dobrý den is the Czech greeting on the landing
    // page." → Czech 0.98), so a line is still spoken when, without its capitalized words, it is
    // surely one of Pocket's seven ("branch has the fix." → English).
    spoken("Søren's branch has the fix.", .init(language: "da", confidence: 0.93), true, "a danish name in english",
           rest: .init(language: "en", confidence: 0.9))
    spoken("Dobrý den is the Czech greeting on the landing page.", .init(language: "cs", confidence: 0.98), true,
           "a czech phrase in english", rest: .init(language: "en", confidence: 0.96))
    // A line that is another language stays silent without its capitalized words too…
    spoken("To jest wystarczająco długie zdanie po polsku.", .init(language: "pl", confidence: 1.0), false,
           "polish, rest still polish", rest: .init(language: "pl", confidence: 1.0))
    // …a shaky rest doesn't rescue it…
    spoken("Ska jeg slå sammen grenen nå?", .init(language: "nb", confidence: 0.94), false, "norwegian, rest unsure",
           rest: .init(language: "en", confidence: 0.5))
    // …and nothing is left to ask when every word is capitalized.
    spoken("Przemysław Grzegorz Łódź Wrocław.", .init(language: "pl", confidence: 1.0), false, "names only",
           rest: .init(language: "en", confidence: 1.0))
    let words = TTSLanguageFollow.withoutCapitalizedWords("Søren's branch (Åsa's) has the fix, Ørsted said.")
    if words != "branch has the fix, said." {
        failures.append("TTSLanguageFollow.withoutCapitalizedWords: expected \"branch has the fix, said.\", got \(words.debugDescription)")
    }

    if !(TTSLanguageFollow.silenceConfidence > TTSLanguageFollow.minimumConfidence) {
        failures.append("TTSLanguageFollow.silenceConfidence must be above minimumConfidence: silencing is the costlier mistake")
    }

    return failures
}
