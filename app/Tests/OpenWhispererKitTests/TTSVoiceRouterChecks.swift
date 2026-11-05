import Foundation
import OpenWhispererKit

/// Owner, 3 Nov 2026: Pocket TTS is the only engine. Every id — a Pocket id, a stored Kokoro or
/// Supertonic-3 id, garbage — resolves to a Pocket voice; nothing routes anywhere else.
func ttsVoiceRouterFailures() -> [String] {
    var failures: [String] = []

    func expect(_ id: String, _ voice: String, _ language: String?, _ label: String) {
        let route = TTSVoiceRouter.route(id)
        if route.voice != voice || route.language != language {
            failures.append(
                "TTSVoiceRouter.route(\(id.debugDescription)) [\(label)]: expected "
                    + "(\(voice), \(language ?? "nil")), got (\(route.voice), \(route.language ?? "nil"))")
        }
    }

    // Pocket ids, English and the six languages.
    expect("pocket:heart", "heart", nil, "pocket heart")
    expect("POCKET:Jane", "jane", nil, "pocket case")
    expect("pocket:de:jane", "jane", "de", "german jane")
    expect(" pocket:FR:Jane \n", "jane", "fr", "french jane, case + whitespace")
    expect("pocket: de :jane", "jane", "de", "whitespace inside the id, as the hook and Pi strip it")
    expect("af_ heart", "heart", nil, "a kokoro id with whitespace inside")
    expect("pocket:en:jane", "jane", nil, "an explicit en is English")
    // Unset means the default: Heart (owner, 2026-10-29).
    expect("", "heart", nil, "empty id is the default")
    expect("   ", "heart", nil, "whitespace only is the default")
    // An id no Pocket voice answers to gets the default voice, never another engine.
    expect("pocket:nobody", "heart", nil, "unknown pocket voice")
    expect("pocket:", "heart", nil, "pocket prefix only")
    expect("pocket:pl:jane", "heart", nil, "no Polish model")
    expect("British English", "heart", nil, "garbage")

    // Stored Kokoro ids (owner, 3 Nov 2026): female → Heart, male → Michael; a voice in one of
    // Pocket's six other languages → that language's jane.
    for (id, voice, language) in [
        ("af_heart", "heart", nil), ("af_bella", "heart", nil), ("bf_emma", "heart", nil),
        ("am_adam", "michael", nil), ("bm_george", "michael", nil),
        ("ff_siwis", "jane", "fr"), ("ef_dora", "jane", "es"), ("em_alex", "jane", "es"),
        ("if_sara", "jane", "it"), ("im_nicola", "jane", "it"), ("pf_dora", "jane", "pt"), ("pm_santa", "jane", "pt"),
        ("jf_alpha", "heart", nil), ("jm_kumo", "michael", nil), ("zf_xiaobei", "heart", nil),
        ("zm_yunxi", "michael", nil), ("hf_alpha", "heart", nil), ("hm_omega", "michael", nil),
        ("af_heart\n", "heart", nil),
    ] as [(String, String, String?)] {
        expect(id, voice, language, "kokoro \(id)")
    }
    // Stored Supertonic-3 ids: the language's jane in Pocket's six, else by the style's sex.
    for (id, voice, language) in [
        ("supertonic:nl:F1", "jane", "nl"), ("supertonic:de:M1", "jane", "de"), ("SUPERTONIC:FR:m2", "jane", "fr"),
        ("supertonic:es:F3", "jane", "es"), ("supertonic:it:M5", "jane", "it"), ("supertonic:pt:F1", "jane", "pt"),
        ("supertonic:pl:F1", "heart", nil), ("supertonic:ru:M1", "michael", nil), ("supertonic:el:M3", "michael", nil),
        ("supertonic:en:M2", "michael", nil), ("supertonic:en:F1", "heart", nil),
        ("supertonic:ko", "heart", nil), ("supertonic:el:", "heart", nil), ("  supertonic:de:M1  \n", "jane", "de"),
    ] as [(String, String, String?)] {
        expect(id, voice, language, "supertonic \(id)")
    }

    if TTSVoiceRouter.defaultVoice != "pocket:heart" { failures.append("TTSVoiceRouter.defaultVoice: expected pocket:heart") }
    if TTSVoiceRouter.voice(for: "supertonic:de:M1").id != "pocket:de:jane" {
        failures.append("TTSVoiceRouter.voice(for:): supertonic:de:M1 should be German jane")
    }
    if TTSVoiceRouter.voice(for: "nonsense").id != TTSVoiceRouter.defaultVoice {
        failures.append("TTSVoiceRouter.voice(for:): an unknown id should be the default voice")
    }
    // Every voice Pocket has routes to itself.
    for voice in PocketTTS.allVoices where TTSVoiceRouter.voice(for: voice.id) != voice {
        failures.append("TTSVoiceRouter.voice(for: \(voice.id)) does not round-trip")
    }

    failures += ttsSpeakerFailures()
    return failures
}

/// `TTSVoiceRouter.speaker(for:text:detect:pocketGuess:)` — the whole step the app takes for one
/// line: the id's voice (an old id mapped), then silence for a language Pocket has no model for
/// (every voice, English included), then, for a six-language voice only, the language the text is
/// written in. Guesses are what NLLanguageRecognizer gave on this Mac (4 Nov 2026): `wide` with no
/// constraints (for the whole line), `seven` constrained to Pocket's languages.
private func ttsSpeakerFailures() -> [String] {
    var failures: [String] = []
    typealias Guess = TTSLanguageFollow.Guess

    func expect(_ id: String, _ text: String, wide: Guess?, seven: Guess?, _ want: String?, _ label: String) {
        let got = TTSVoiceRouter.speaker(for: id, text: text, detect: { $0 == text ? wide : nil }, pocketGuess: { seven })?.id
        if got != want {
            failures.append("TTSVoiceRouter.speaker [\(label)]: expected \(want ?? "not spoken"), got \(got ?? "not spoken")")
        }
    }
    let english = "I'll be there in ten minutes, don't worry about it."
    let german = "Ich bin in zehn Minuten da, mach dir keine Sorgen."
    let polish = "To jest wystarczająco długie zdanie po polsku."
    let czech = "Všechny testy prošly a nasazení se povedlo."
    let swedish = "Alla tester går igenom och driftsättningen lyckades."
    let russian = "Это достаточно длинное предложение по-русски."
    let japanese = "すべてのテストに合格しました。"

    // English voices speak English, and never follow: Heart reading German stays Heart.
    expect("pocket:heart", english, wide: .init(language: "en", confidence: 0.99), seven: nil, "pocket:heart", "heart, english")
    expect("pocket:heart", german, wide: .init(language: "de", confidence: 0.98), seven: .init(language: "de", confidence: 0.98),
           "pocket:heart", "heart, german: english voices never follow")
    // …but a language Pocket has no model for is silent for them too (it used to reach the
    // English model: a supertonic:pl voice migrated to Heart read Polish with it).
    expect("pocket:heart", polish, wide: .init(language: "pl", confidence: 1.0), seven: .init(language: "nl", confidence: 0.38),
           nil, "heart, polish")
    expect("pocket:michael", russian, wide: .init(language: "ru", confidence: 1.0), seven: nil, nil, "michael, russian")
    expect("pocket:heart", japanese, wide: .init(language: "ja", confidence: 1.0), seven: nil, nil, "heart, japanese")
    expect("supertonic:pl:F1", polish, wide: .init(language: "pl", confidence: 1.0), seven: nil, nil, "old polish voice, polish text")
    expect("supertonic:pl:F1", english, wide: .init(language: "en", confidence: 0.99), seven: nil, "pocket:heart",
           "old polish voice, english text: Heart")
    expect("supertonic:ru:M1", russian, wide: .init(language: "ru", confidence: 1.0), seven: nil, nil, "old russian voice, russian text")

    // Six-language voices follow the text among Pocket's seven…
    expect("pocket:de:jane", german, wide: .init(language: "de", confidence: 0.98), seven: .init(language: "de", confidence: 0.98),
           "pocket:de:jane", "german jane, german")
    expect("pocket:de:jane", english, wide: .init(language: "en", confidence: 0.95), seven: .init(language: "en", confidence: 0.95),
           "pocket:jane", "german jane, english: english jane")
    expect("supertonic:de:M1", english, wide: .init(language: "en", confidence: 0.95), seven: .init(language: "en", confidence: 0.95),
           "pocket:jane", "old german voice, english text")
    expect("ff_siwis", "Le déploiement a réussi et la page est en ligne.", wide: .init(language: "fr", confidence: 1.0),
           seven: .init(language: "fr", confidence: 1.0), "pocket:fr:jane", "old french kokoro voice, french")
    // …and stay when unsure.
    expect("pocket:de:jane", english, wide: nil, seven: .init(language: "en", confidence: 0.4), "pocket:de:jane", "unsure: own language")
    // …but never into a language Pocket lacks: the review's example, Dutch jane handed Czech text,
    // which the seven-language detector called Spanish at 0.97.
    expect("pocket:nl:jane", czech, wide: .init(language: "cs", confidence: 1.0), seven: .init(language: "es", confidence: 0.97),
           nil, "dutch jane, czech")
    expect("pocket:nl:jane", swedish, wide: .init(language: "sv", confidence: 1.0), seven: .init(language: "de", confidence: 0.92),
           nil, "dutch jane, swedish")
    expect("pocket:fr:jane", russian, wide: .init(language: "ru", confidence: 1.0), seven: nil, nil, "french jane, russian")
    expect("pocket:de:jane", "这是一个足够长的中文句子来测试。", wide: .init(language: "zh-Hans", confidence: 0.99), seven: nil,
           nil, "german jane, chinese")
    // The measured near miss: Dutch read as Danish at 0.71 stays spoken, in Dutch.
    expect("pocket:nl:jane", "Alle tests slagen nu.", wide: .init(language: "da", confidence: 0.71),
           seven: .init(language: "nl", confidence: 0.98), "pocket:nl:jane", "dutch read as danish")

    // The seven-language guess is only taken for a voice that follows the text.
    var asked = 0
    _ = TTSVoiceRouter.speaker(for: "pocket:heart", text: english, detect: { _ in .init(language: "en", confidence: 0.99) },
                               pocketGuess: { asked += 1; return nil })
    _ = TTSVoiceRouter.speaker(for: "pocket:de:jane", text: polish, detect: { _ in .init(language: "pl", confidence: 1.0) },
                               pocketGuess: { asked += 1; return nil })
    if asked != 0 { failures.append("TTSVoiceRouter.speaker: ran the seven-language guess for an English voice or a silent line") }

    return failures
}
