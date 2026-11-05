import Foundation
import OpenWhispererKit

/// Guards the persona disclosure. Whether a persona is *well written* is a review concern;
/// what a test can prove is that the right voices get one, the wrong ones don't, and the
/// sentence shown to the user is actually about the voice they picked.
///
/// Parity with `resolve_flavor()` is asserted separately, in `HookTests` — only that runner
/// can read the bash side.
func voicePersonaFailures() -> [String] {
    var failures: [String] = []
    func check(_ label: String, _ ok: Bool) {
        if !ok { failures.append("VoicePersona: \(label)") }
    }

    // Every voice the picker offers is a Pocket voice (3 Nov 2026), and carries its speaker's
    // documented accent; one without a documented accent (Alba) carries none, exactly as the
    // hook gives her none. A voice whose tone changed with nothing said about it would be the
    // gap this exists to close.
    for voice in TTSVoiceRegistry.allVoices {
        guard let pocket = PocketTTS.voice(forID: voice.id) else {
            failures.append("VoicePersona: \(voice.id) is not a Pocket voice")
            continue
        }
        let expected = pocket.personaKey.flatMap { VoicePersona.byPrefix[$0] }
        check("\(voice.id) persona follows its speaker's accent", VoicePersona.forVoice(voice.id) == expected)
    }
    // `pocket:` must never fall through to the first-character map (p → Brazilian).
    check("pocket:heart is American, not Brazilian", VoicePersona.forVoice("pocket:heart")?.name == "American")
    check("pocket:vera is British", VoicePersona.forVoice("pocket:vera")?.name == "British")
    check("unknown pocket voice has no persona", VoicePersona.forVoice("pocket:nobody") == nil)

    // The six-language voices (jane in German, …) get the reply-language line *instead of* a
    // persona, as the Supertonic voices did: the hook's `pocket:*` arm gives them none.
    // Disclosing one would describe a nudge the model never receives.
    for voice in TTSVoiceRegistry.allVoices where TTSVoiceRouter.route(voice.id).language != nil {
        check("\(voice.id) has no persona", VoicePersona.forVoice(voice.id) == nil)
    }

    // An old Kokoro or Supertonic-3 id — only a per-project OW_TTS_VOICE can still hold one
    // since 3 Nov 2026 — gets the persona of the Pocket voice that now speaks it, as the hook's
    // pocket_voice() does (HookTests runs both over the same ids). Spot-checked so a regression
    // names the voice rather than a count.
    check("af_heart is Heart, American", VoicePersona.forVoice("af_heart")?.name == "American")
    check("bm_george is Michael, American, not British", VoicePersona.forVoice("bm_george")?.name == "American")
    check("jf_alpha is Heart, American, not Japanese", VoicePersona.forVoice("jf_alpha")?.name == "American")
    check("zm_yunxi is Michael, American, not Chinese", VoicePersona.forVoice("zm_yunxi")?.name == "American")
    check("ff_siwis is French jane: no persona", VoicePersona.forVoice("ff_siwis") == nil)
    check("supertonic:pl:F1 is Heart, American", VoicePersona.forVoice("supertonic:pl:F1")?.name == "American")

    // Accent and persona name are different strings for the English voices and must stay so:
    // the accent is a language ("American English"), the persona a nationality ("American").
    check("af_heart accent is the language name",
          VoicePersona.forVoice("af_heart")?.accent == "American English")

    // The hook trims whitespace off the stored voice before matching; a stray newline in
    // `tts_voice` must not silently drop the disclosure while the model still gets the persona.
    check("a trailing newline still resolves", VoicePersona.forVoice("af_heart\n")?.name == "American")

    // Unknown and empty inputs fall out rather than defaulting to a persona. (`qq_nobody` has
    // Kokoro's shape, so it maps to Heart; `american` is no voice at all — before 3 Nov 2026 its
    // first character made it American.)
    check("unknown id has none", VoicePersona.forVoice("american") == nil)
    check("empty id has none", VoicePersona.forVoice("") == nil)
    check("Dutch supertonic id is Dutch jane: none", VoicePersona.forVoice("supertonic:nl:F1") == nil)
    check("German jane has none", VoicePersona.forVoice("pocket:de:jane") == nil)

    // The disclosure sentence must name the persona and disclaim scope — those two clauses
    // are the whole point of showing it.
    if let line = VoicePersona.disclosure(for: "pocket:vera") {
        check("disclosure names the persona", line.contains("British"))
        check("disclosure carries the descriptor", line.contains("deadpan wit"))
        check("disclosure disclaims scope", line.contains("Tone only"))
    } else {
        failures.append("VoicePersona: pocket:vera produced no disclosure")
    }
    check("no disclosure without a persona", VoicePersona.disclosure(for: "pocket:nl:jane") == nil)

    // Article agreement. "a American" / "a Italian" is the whole reason `article` exists, and
    // it is the kind of wrong that undermines a sentence whose job is to sound considered.
    check("American takes 'an'",
          VoicePersona.disclosure(for: "af_heart")?.contains("an American persona") == true)
    check("Italian takes 'an'",
          VoicePersona.disclosure(voiceID: "pocket:vera", override: "italian")?.contains("an Italian persona") == true)
    check("British takes 'a'",
          VoicePersona.disclosure(for: "pocket:vera")?.contains("a British persona") == true)
    // Catches a new vowel-initial persona added without thinking about the article.
    for voice in TTSVoiceRegistry.allVoices {
        guard let line = VoicePersona.disclosure(for: voice.id) else { continue }
        let slip = [" a A", " a E", " a I", " a O", " a U"].contains { line.contains($0) }
        check("\(voice.id) has no 'a <vowel>' slip", !slip)
    }

    // The picker keys each English group's caption off that group's FIRST voice, so every
    // voice in the group must resolve to the same persona. If a group ever mixed accents
    // the header would quietly describe a persona most of its rows don't carry.
    for group in TTSVoiceRegistry.groups {
        // The six-language groups carry a language, not a persona.
        let english = group.voices.filter { TTSVoiceRouter.route($0.id).language == nil }
        guard let first = english.first else { continue }
        // A group of only accent-undocumented voices (Alba) has, rightly, no caption.
        if english.allSatisfy({ PocketTTS.voice(forID: $0.id).map { $0.personaKey == nil } ?? false }) { continue }
        guard let expected = VoicePersona.forVoice(first.id) else {
            failures.append("VoicePersona: group '\(group.name)' has no persona for \(first.id) — its picker header would be blank")
            continue
        }
        for voice in english.dropFirst() where VoicePersona.forVoice(voice.id) != expected {
            failures.append("VoicePersona: group '\(group.name)' mixes personas — \(first.id) is \(expected.name) but \(voice.id) is \(VoicePersona.forVoice(voice.id)?.name ?? "none")")
        }
    }

    // `summary` is the picker form: names the persona, carries the descriptor, and drops
    // the "Tone only" clause that `disclosure` ends on.
    if let s = VoicePersona.summary(for: "af_heart") {
        check("summary names the persona", s.contains("An American persona"))
        check("summary carries the descriptor", s.contains("Silicon Valley hype"))
        check("summary drops the Tone only clause", !s.contains("Tone only"))
    } else {
        failures.append("VoicePersona: af_heart produced no summary")
    }
    check("summary capitalises the article", VoicePersona.summary(for: "pocket:vera")?.hasPrefix("A British") == true)
    check("no summary without a persona", VoicePersona.summary(for: "pocket:nl:jane") == nil)

    // --- Override resolution -------------------------------------------------------

    // Automatic: absent, empty, and the explicit sentinel must all mean "follow the voice".
    check("nil override follows the voice",
          VoicePersona.resolve(voiceID: "af_heart", override: nil)?.id == "american")
    check("empty override follows the voice",
          VoicePersona.resolve(voiceID: "af_heart", override: "")?.id == "american")
    check("auto follows the voice",
          VoicePersona.resolve(voiceID: "af_heart", override: "auto")?.id == "american")

    // A valid override wins, including a cross-pairing the automatic path could never make.
    check("override wins over the voice",
          VoicePersona.resolve(voiceID: "pocket:heart", override: "japanese")?.id == "japanese")
    check("override reaches an override-only persona",
          VoicePersona.resolve(voiceID: "pocket:nl:jane", override: "dutch")?.id == "dutch")
    check("override is case-insensitive",
          VoicePersona.resolve(voiceID: "af_heart", override: "  BRITISH ")?.id == "british")

    // Unrecognized degrades to the voice rather than going silent — matching the hook, so a
    // typo or a pref from a newer build cannot strip the persona entirely.
    check("unknown override falls back to the voice",
          VoicePersona.resolve(voiceID: "af_heart", override: "nonsense")?.id == "american")
    check("unknown override on a personaless voice stays nil",
          VoicePersona.resolve(voiceID: "pocket:nl:jane", override: "nonsense") == nil)
    check("automatic on a six-language voice stays nil",
          VoicePersona.resolve(voiceID: "pocket:nl:jane", override: "auto") == nil)

    // Every persona is addressable by id; only the nine with a case-arm key by prefix (of
    // which a voice reaches two on its own since 3 Nov 2026: American and British).
    for persona in VoicePersona.all {
        check("\(persona.id) resolves by id", VoicePersona.forID(persona.id)?.id == persona.id)
    }
    check("nine personas are automatic", VoicePersona.automaticPersonas.count == 9)
    check("override-only personas have no prefix",
          VoicePersona.overrideOnlyPersonas.allSatisfy { $0.prefix == nil })
    check("automatic and override-only partition the set",
          VoicePersona.automaticPersonas.count + VoicePersona.overrideOnlyPersonas.count
              == VoicePersona.all.count)
    check("ids are unique", Set(VoicePersona.all.map(\.id)).count == VoicePersona.all.count)

    // The caption must say when the persona is *not* the voice's own, or it would describe
    // a character while implying the voice picked it.
    if let overridden = VoicePersona.disclosure(voiceID: "pocket:heart", override: "japanese") {
        check("overridden disclosure names the chosen persona", overridden.contains("Japanese"))
        check("overridden disclosure says it was chosen", overridden.contains("chosen over the voice"))
    } else {
        failures.append("VoicePersona: overridden disclosure was nil")
    }
    if let automatic = VoicePersona.disclosure(voiceID: "pocket:heart", override: "auto") {
        check("automatic disclosure does not claim an override",
              !automatic.contains("chosen over the voice"))
    } else {
        failures.append("VoicePersona: automatic disclosure was nil")
    }

    return failures
}
