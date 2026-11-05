import Foundation
import OpenWhispererKit

/// Owner, 3 Nov 2026: Pocket TTS is the only engine, so the picker lists exactly Pocket's voices —
/// six English, and jane in each of the six other languages. No Kokoro or Supertonic-3 id remains.
func ttsVoiceRegistryFailures() -> [String] {
    var failures: [String] = []
    let all = TTSVoiceRegistry.allVoices

    // Every row is a Pocket voice, spelled canonically, and every Pocket voice has a row.
    for voice in all where PocketTTS.voice(forID: voice.id)?.id != voice.id {
        failures.append("TTSVoiceRegistry: \(voice.id) is not a canonical Pocket voice id")
    }
    if Set(all.map(\.id)) != Set(PocketTTS.allVoices.map(\.id)) {
        failures.append("TTSVoiceRegistry: the rows are not exactly Pocket's voices")
    }
    if all.count != 12 {
        failures.append("TTSVoiceRegistry: expected 12 voices, got \(all.count)")
    }
    for voice in all where voice.id.lowercased().hasPrefix("supertonic:") || voice.id.dropFirst(2).hasPrefix("_") {
        failures.append("TTSVoiceRegistry: \(voice.id) is a removed engine's id")
    }

    // English: Heart, Jane, Eve, Michael (US), Vera (UK), Alba (accent undocumented).
    func ids(_ name: String) -> [String] { TTSVoiceRegistry.groups.first { $0.name == name }?.voices.map(\.id) ?? [] }
    if ids("English (US)") != ["pocket:heart", "pocket:jane", "pocket:eve", "pocket:michael"] {
        failures.append("TTSVoiceRegistry: English (US) is \(ids("English (US)"))")
    }
    if ids("English (UK)") != ["pocket:vera"] { failures.append("TTSVoiceRegistry: English (UK) is \(ids("English (UK)"))") }
    if ids("English") != ["pocket:alba"] { failures.append("TTSVoiceRegistry: English is \(ids("English"))") }

    // The six: one group each, named as the hook's language map names them, with jane alone in it.
    for (name, code) in [("Dutch", "nl"), ("French", "fr"), ("German", "de"), ("Italian", "it"),
                         ("Portuguese", "pt"), ("Spanish", "es")] {
        guard let group = TTSVoiceRegistry.groups.first(where: { $0.name == name }) else {
            failures.append("TTSVoiceRegistry: no \(name) group")
            continue
        }
        if group.voices.map(\.id) != ["pocket:\(code):jane"] {
            failures.append("TTSVoiceRegistry: \(name) should hold only pocket:\(code):jane, has \(group.voices.map(\.id))")
        }
        for voice in group.voices where voice.language != name || voice.gender != "Female" || voice.name != "Jane"
            || TTSVoiceRouter.route(voice.id).language != code {
            failures.append("TTSVoiceRegistry: \(voice.id) row is wrong (\(voice.name), \(voice.language), \(voice.gender))")
        }
    }
    // A language Pocket has no model for has no group.
    for name in ["Japanese", "Chinese", "Hindi", "Polish", "Greek", "Korean", "Portuguese (BR)"]
        where TTSVoiceRegistry.groups.contains(where: { $0.name == name }) {
        failures.append("TTSVoiceRegistry: \(name) has a group, but Pocket has no model for it")
    }

    let groupNames = TTSVoiceRegistry.groups.map(\.name)
    if Set(groupNames).count != groupNames.count {
        failures.append("TTSVoiceRegistry: duplicate group names present")
    }
    let allIDs = all.map(\.id)
    if Set(allIDs).count != allIDs.count {
        failures.append("TTSVoiceRegistry: duplicate voice ids present")
    }
    // English plus six. The About panel prints this, so a wrong count is user-visible copy.
    if TTSVoiceRegistry.languageCount != 7 {
        failures.append("TTSVoiceRegistry: expected 7 languages, got \(TTSVoiceRegistry.languageCount)")
    }
    if !all.contains(where: { $0.id == "pocket:heart" && $0.gender == "Female" && $0.region == "US" }) {
        failures.append("TTSVoiceRegistry.allVoices: missing pocket:heart or properties mismatched")
    }

    return failures
}
