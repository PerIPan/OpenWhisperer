import Foundation

/// One-shot migration helpers. Pure so they are unit-tested.
public enum VoiceMigration {
    /// The Pocket voice id a stored Kokoro or Supertonic-3 id maps to; nil for anything else (a
    /// Pocket id, an empty value, something that is no voice id at all).
    ///
    /// Owner, 3 Nov 2026: Kokoro and Supertonic-3 are removed from Open Whisperer (and Estia);
    /// Pocket TTS is the only engine. A stored setting naming one of their voices must keep loading,
    /// so it moves to the closest Pocket voice:
    ///
    /// - a voice in one of Pocket's six other languages goes to that language's voice, jane — a
    ///   Supertonic-3 id (`supertonic:de:M1` → `pocket:de:jane`, the owner's rule), and, by the same
    ///   reasoning, Kokoro's Spanish, French, Italian and Portuguese voices (`ff_siwis` →
    ///   `pocket:fr:jane`): the language is what the person chose them for;
    /// - every other voice by its sex: female → Heart (Kokoro's af_heart, cloned), male → Michael.
    ///   Kokoro ids carry it in their second letter (`af_`, `am_`), Supertonic ids in their style
    ///   (`F1`…`F5`, `M1`…`M5`); a missing style was F1 (female).
    ///
    /// The app writes the result back to `tts_voice` once (`ConfigManager.migrateVoiceToPocket`);
    /// a per-project `OW_TTS_VOICE` is mapped the same way each time it is read (`TTSVoiceRouter`).
    public static func pocketID(forLegacy id: String?) -> String? {
        guard let id = id.map(PocketTTS.normalizedID), !id.isEmpty else { return nil }

        if id.hasPrefix(supertonicPrefix) {
            let parts = id.dropFirst(supertonicPrefix.count)
                .split(separator: ":", omittingEmptySubsequences: false).map(String.init)
            let language = parts[0]
            guard language.count == 2, language.allSatisfy({ $0.isASCII && $0.isLetter }) else { return nil }
            if let voice = sixLanguageVoice(language) { return voice }
            let style = parts.count > 1 ? parts[1] : ""
            return style.hasPrefix("m") ? maleVoice : femaleVoice
        }

        guard isKokoroID(id) else { return nil }
        let chars = Array(id)
        if let language = kokoroLanguages[chars[0]], let voice = sixLanguageVoice(language) { return voice }
        return chars[1] == "m" ? maleVoice : femaleVoice
    }

    static let supertonicPrefix = "supertonic:"
    static var femaleVoice: String { PocketTTS.defaultVoiceID }
    static var maleVoice: String { PocketTTS.voice(named: "michael")!.id }

    /// Kokoro's language prefixes for the four of its languages Pocket also speaks.
    static let kokoroLanguages: [Character: String] = ["e": "es", "f": "fr", "i": "it", "p": "pt"]

    /// The voice of one of Pocket's six other languages, nil for English and for any language
    /// Pocket has no model for.
    static func sixLanguageVoice(_ language: String) -> String? {
        guard language != PocketTTS.english.language else { return nil }
        return PocketTTS.voice(named: PocketTTS.languageVoiceName, language: language)?.id
    }

    /// Kokoro's id shape, as the `speak` tool always validated it: two letters (language, then `f`
    /// or `m`), an underscore, then letters, digits or underscores (`af_heart`, `zm_yunxi`).
    static func isKokoroID(_ id: String) -> Bool {
        let chars = Array(id)
        guard chars.count > 3, chars[2] == "_",
              chars[0].isASCII, chars[0].isLetter, chars[1].isASCII, chars[1].isLetter else { return false }
        return chars.dropFirst(3).allSatisfy { ($0.isASCII && ($0.isLetter || $0.isNumber)) || $0 == "_" }
    }

    /// The content without the `## Voice Mode` section that versions before 1.5 had the user add
    /// for the `[VOICE: …]` tag, or `nil` when it isn't there. A section counts only when it holds
    /// that block's own instruction: a user may have written one with the same heading. It ends at
    /// the next heading of level 1 or 2.
    public static func removingOldVoiceSection(from content: String) -> String? {
        let lines = content.components(separatedBy: "\n")
        var kept: [String] = []
        var i = 0
        while i < lines.count {
            guard lines[i].trimmingCharacters(in: .whitespaces) == "## Voice Mode" else {
                kept.append(lines[i])
                i += 1
                continue
            }
            let end = lines[(i + 1)...].firstIndex { $0.hasPrefix("# ") || $0.hasPrefix("## ") } ?? lines.count
            let isOld = lines[i..<end].contains { $0.contains("ALWAYS include a ") && $0.contains("[VOICE:") }
            if !isOld { kept += lines[i..<end] }
            i = end
        }
        if kept.count == lines.count { return nil }
        while let last = kept.last, last.trimmingCharacters(in: .whitespaces).isEmpty { kept.removeLast() }
        return kept.isEmpty ? "" : kept.joined(separator: "\n") + "\n"
    }

    /// Remove that section from a file of the user's, after saving a copy beside it. A file
    /// without the section is not touched. True when it was removed.
    public static func removeOldVoiceSection(in file: URL) throws -> Bool {
        guard let data = try AgentConfigFile.read(file), let content = String(data: data, encoding: .utf8),
              let cleaned = removingOldVoiceSection(from: content) else { return false }
        let copy = file.appendingPathExtension("openwhisperer-backup")
        if !FileManager.default.fileExists(atPath: copy.path) {
            try data.write(to: copy, options: .withoutOverwriting)
        }
        try AgentConfigFile.write(Data(cleaned.utf8), to: file)
        return true
    }
}
