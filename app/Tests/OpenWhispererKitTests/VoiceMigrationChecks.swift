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

    func expect(_ input: String, _ expected: String, _ name: String) {
        let r = VoiceMigration.stripVoiceBlock(from: input)
        if r != expected {
            failures.append("VoiceMigration.\(name): got \(r.debugDescription); expected \(expected.debugDescription)")
        }
    }

    expect("# Project\n\n## Voice Mode\nALWAYS include a [VOICE: ...] tag.\n\nExample: x",
           "# Project",
           "stripsVoiceSectionToEOF")
    expect("# A\n\n## Voice Mode\nblah\n\n## Keep Me\nkept",
           "# A\n\n## Keep Me\nkept",
           "stopsAtNextHeading")
    expect("# No voice here\njust text",
           "# No voice here\njust text",
           "leavesUnrelatedContentUnchanged")

    return failures
}
