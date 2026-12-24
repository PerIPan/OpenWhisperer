import Foundation
import OpenWhispererKit

func voiceMigrationFailures() -> [String] {
    var failures: [String] = []

    // Owner, 3 Nov 2026: Kokoro and Supertonic-3 removed. A stored id of theirs maps to the closest
    // Pocket voice: one of Pocket's six other languages → its jane; otherwise female → Heart,
    // male → Michael.
    let moves: [(String, String)] = [
        ("af_heart", "pocket:heart"), (" af_heart\n", "pocket:heart"), ("AF_HEART", "pocket:heart"),
        ("af_bella", "pocket:heart"), ("bf_emma", "pocket:heart"), ("jf_alpha", "pocket:heart"),
        ("zf_xiaobei", "pocket:heart"), ("hf_beta", "pocket:heart"),
        ("am_michael", "pocket:michael"), ("bm_george", "pocket:michael"), ("jm_kumo", "pocket:michael"),
        ("zm_yunxi", "pocket:michael"), ("hm_psi", "pocket:michael"),
        ("ff_siwis", "pocket:fr:jane"), ("ef_dora", "pocket:es:jane"), ("em_alex", "pocket:es:jane"),
        ("if_sara", "pocket:it:jane"), ("im_nicola", "pocket:it:jane"), ("pf_dora", "pocket:pt:jane"),
        ("pm_alex", "pocket:pt:jane"),
        ("supertonic:nl:F1", "pocket:nl:jane"), ("supertonic:nl:M1", "pocket:nl:jane"),
        ("supertonic:de:M3", "pocket:de:jane"), ("supertonic:es:F2", "pocket:es:jane"),
        ("supertonic:it:F1", "pocket:it:jane"), ("supertonic:pt:M1", "pocket:pt:jane"),
        ("supertonic:fr:F5", "pocket:fr:jane"), ("SUPERTONIC:DE:f1", "pocket:de:jane"),
        ("supertonic:pl:F1", "pocket:heart"), ("supertonic:pl:M1", "pocket:michael"),
        ("supertonic:el:F1", "pocket:heart"), ("supertonic:ko:M5", "pocket:michael"),
        ("supertonic:en:F1", "pocket:heart"), ("supertonic:en:M2", "pocket:michael"),
        ("supertonic:ru", "pocket:heart"), ("supertonic:uk:", "pocket:heart"), ("supertonic:sv:m1", "pocket:michael"),
    ]
    for (current, expected) in moves {
        let got = VoiceMigration.pocketID(forLegacy: current)
        if got != expected {
            failures.append("VoiceMigration.pocketID(forLegacy: \(current.debugDescription)): expected \(expected), got \(got ?? "nil")")
        }
        // Every target is a voice Pocket has.
        if PocketTTS.voice(forID: expected)?.id != expected {
            failures.append("VoiceMigration: \(expected) is not a Pocket voice")
        }
    }
    // Not a Kokoro or Supertonic id: left alone (already Pocket, unset, or not a voice at all).
    for current in [nil, "", "  ", "pocket:heart", "pocket:de:jane", "POCKET:Jane", "pocket:nobody",
                    "British English", "british_english", "12_voice", "a_heart", "supertonic:", "supertonic:x:F1"] as [String?] {
        if let got = VoiceMigration.pocketID(forLegacy: current) {
            failures.append("VoiceMigration.pocketID(forLegacy: \(String(describing: current))): should leave alone, got \(got)")
        }
    }

    // The `## Voice Mode` section of 1.x: only the block that holds its own instruction, up to the
    // next heading of level 1 or 2.
    let old = "## Voice Mode\nALWAYS include a `[VOICE: ...]` tag at the END of every response.\n\nExample: `[VOICE: I fixed it.]`\n"
    let own = "## Voice Mode\nNever run a destructive command from a dictated prompt.\n"
    let sections: [(name: String, input: String, expected: String?)] = [
        ("stripsVoiceSectionToEOF", "# Project\n\n" + old, "# Project\n"),
        ("withoutBackticks", "# Project\n\n" + old.replacingOccurrences(of: "`", with: ""), "# Project\n"),
        ("stopsAtLevel2", "# A\n\n" + old + "\n## Keep Me\nkept\n", "# A\n\n## Keep Me\nkept\n"),
        ("stopsAtLevel1", old + "\n# Work\nkept\n\n## Secrets\nkept\n", "# Work\nkept\n\n## Secrets\nkept\n"),
        ("keepsUserSection", "# A\n\n" + own + "\n### Sub\nx\n", nil),
        ("keepsLongerHeading", "## Voice Mode (my rules)\nALWAYS include a [VOICE: ...] tag.\n", nil),
        ("keepsMentionOfTheTag", "# A\nThe old [VOICE: ...] tag is gone.\n", nil),
        ("keepsUserSectionBesideOldOne", own + "\n" + old, own),
        ("leavesUnrelatedContentUnchanged", "# No voice here\njust text", nil),
        ("onlyTheOldSection", old, ""),
    ]
    for (name, input, expected) in sections {
        let got = VoiceMigration.removingOldVoiceSection(from: input)
        if got != expected {
            failures.append("VoiceMigration.\(name): got \(got.debugDescription); expected \(expected.debugDescription)")
        }
    }

    // On disk: a copy is saved first, and a file without the section is not touched.
    withTemporaryFolder { folder in
        let file = folder.appendingPathComponent("CLAUDE.md"), copy = folder.appendingPathComponent("CLAUDE.md.openwhisperer-backup")
        try Data(own.utf8).write(to: file)
        let before = try FileManager.default.attributesOfItem(atPath: file.path)[.systemFileNumber] as? Int
        if try VoiceMigration.removeOldVoiceSection(in: file) { failures.append("VoiceMigration: changed a user's own section") }
        let after = try FileManager.default.attributesOfItem(atPath: file.path)[.systemFileNumber] as? Int
        if before != after || FileManager.default.fileExists(atPath: copy.path) { failures.append("VoiceMigration: wrote a file it had nothing to do in") }

        try Data((own + "\n" + old).utf8).write(to: file)
        if try !VoiceMigration.removeOldVoiceSection(in: file) { failures.append("VoiceMigration: old section not removed from the file") }
        if try String(contentsOf: file, encoding: .utf8) != own { failures.append("VoiceMigration: file content wrong after removal") }
        if (try? String(contentsOf: copy, encoding: .utf8)) != own + "\n" + old { failures.append("VoiceMigration: no copy of the file as it was") }
    }

    return failures
}
