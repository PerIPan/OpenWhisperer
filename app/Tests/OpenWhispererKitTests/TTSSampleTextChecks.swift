import Foundation
import OpenWhispererKit

/// Guards the preview samples. A test can prove a sample exists, is in the right language's
/// table, and is not silently the English fallback — it cannot judge whether the Dutch one is
/// idiomatic. Translation quality is a review concern, not a test concern.
func ttsSampleTextFailures() -> [String] {
    var failures: [String] = []
    func check(_ label: String, _ ok: Bool) {
        if !ok { failures.append("TTSSampleText: \(label)") }
    }

    // Every voice the picker offers must preview in its own language.
    for voice in TTSVoiceRegistry.allVoices {
        let sample = TTSSampleText.sample(forVoiceID: voice.id)
        check("\(voice.id) has a non-empty sample", !sample.isEmpty)
        let language = TTSSampleText.language(forVoiceID: voice.id)
        // A German jane must not preview in English.
        if language != "en" {
            check("\(voice.id) (\(language)) does not fall back to English", sample != TTSSampleText.fallback)
        }
    }

    // Voice id -> language.
    // "heart" would otherwise read as the old first-character rule's h — the Hindi sample.
    check("Heart is English, not Hindi", TTSSampleText.language(forVoiceID: "pocket:heart") == "en")
    check("Vera is English", TTSSampleText.language(forVoiceID: "pocket:vera") == "en")
    check("German jane is German", TTSSampleText.language(forVoiceID: "pocket:de:jane") == "de")
    check("Dutch jane is Dutch", TTSSampleText.language(forVoiceID: "pocket:nl:jane") == "nl")
    // A stored Kokoro or Supertonic-3 id previews as the Pocket voice it maps to (3 Nov 2026).
    check("Kokoro ff_siwis previews as French jane", TTSSampleText.language(forVoiceID: "ff_siwis") == "fr")
    check("Kokoro jf_alpha previews as Heart, in English", TTSSampleText.language(forVoiceID: "jf_alpha") == "en")
    check("Supertonic Dutch previews as Dutch jane", TTSSampleText.language(forVoiceID: "supertonic:nl:M1") == "nl")
    check("Supertonic Greek previews as Heart, in English", TTSSampleText.language(forVoiceID: "supertonic:el:F1") == "en")

    // Distinct languages get distinct samples — catches a copy-paste in the table.
    let samples = PocketTTS.languages.map { code in
        TTSSampleText.sample(forVoiceID: PocketTTS.voice(named: "jane", language: code)?.id ?? "")
    }
    check("one distinct sample per language Pocket speaks", Set(samples).count == PocketTTS.languages.count)

    // Fallbacks: an unknown or malformed id must still preview rather than fail.
    check("unknown voice falls back", TTSSampleText.sample(forVoiceID: "qq_nobody") == TTSSampleText.fallback)
    check("empty id falls back", TTSSampleText.sample(forVoiceID: "") == TTSSampleText.fallback)

    return failures
}
