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

    return failures
}
