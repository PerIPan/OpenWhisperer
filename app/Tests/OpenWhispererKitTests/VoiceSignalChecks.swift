import Foundation
import OpenWhispererKit

/// Checks for `VoiceTurns`: each dictation waits on its own, and nothing waits for ever.
func voiceTurnsFailures() -> [String] {
    var failures: [String] = []
    func expect(_ cond: Bool, _ name: String) { if !cond { failures.append("VoiceTurns.\(name)") } }
    withTemporaryFolder { folder in
        let turns = VoiceTurns(folder: folder.appendingPathComponent("voice_turns"))
        let now = Date(timeIntervalSince1970: 1_700_000_000)
        func names() -> Set<String> { Set((try? FileManager.default.contentsOfDirectory(atPath: turns.folder.path)) ?? []) }

        let first = try turns.record(" fix the login bug\n", now: now)
        let second = try turns.record("and add a test", now: now.addingTimeInterval(20))
        expect(first == VoiceSignal.canonicalHash("fix the login bug") && names() == [first, second], "secondDictationKeepsTheFirst")
        expect(fileMode(turns.folder) == 0o700, "folderIsPrivate")
        let body = try String(contentsOf: turns.folder.appendingPathComponent(first), encoding: .utf8)
        expect(body == VoiceSignal.signalContents(hash: first, timestamp: 1_700_000_000), "fileBody")

        expect(turns.isWaiting(anyOf: [first], within: 90, now: now.addingTimeInterval(90)), "waitingWhileFresh")
        expect(!turns.isWaiting(anyOf: [first], within: 90, now: now.addingTimeInterval(91)), "notWaitingWhenOld")
        expect(!turns.isWaiting(anyOf: [], within: 90, now: now), "notWaitingForOthers")
        // The speaker in the menu bar. The modes are those of the hook's reply_is_spoken().
        for mode in [nil, "", "voice", "always", "text"] {
            expect(VoiceTurns.replyCanBeSpoken(serverRuns: true, responseMode: mode), "canBeSpoken(\(mode ?? "nil"))")
            expect(!VoiceTurns.replyCanBeSpoken(serverRuns: false, responseMode: mode), "notSpokenWithoutTheServer(\(mode ?? "nil"))")
        }
        expect(!VoiceTurns.replyCanBeSpoken(serverRuns: true, responseMode: "needed\n"), "notPromisedWhenTheModelDecides")

        turns.remove("and add a test")
        expect(names() == [first], "removeForgetsOnlyThatOne")
        turns.sweep(now: now.addingTimeInterval(900))
        expect(names() == [first], "sweepKeepsWhatCanStillBeClaimed")
        try Data("x".utf8).write(to: turns.folder.appendingPathComponent("stray"))
        turns.sweep(now: now.addingTimeInterval(901))
        expect(names().isEmpty, "sweepRemovesTheRest")
        try turns.record("later", now: now.addingTimeInterval(3600))
        turns.sweep(now: now)
        expect(names().isEmpty, "sweepRemovesAFutureTime")
    }
    return failures
}

/// Checks for `VoiceSignal`. Parity-critical: these hashes MUST equal what
/// `shasum -a 256` produces for the same trimmed bytes (see the former tests/test_voice_context.py).
func voiceSignalFailures() -> [String] {
    var failures: [String] = []

    func expectHash(_ input: String, _ expected: String, _ name: String) {
        let r = VoiceSignal.canonicalHash(input)
        if r != expected {
            failures.append("VoiceSignal.\(name): canonicalHash(\(input.debugDescription)) -> \(r); expected \(expected)")
        }
    }

    // Known SHA-256 vectors (verify: `printf '%s' 'hello' | shasum -a 256`).
    expectHash("hello", "2cf24dba5fb0a30e26e83b2ac5b9e29e1b161e5c1fa7425e73043362938b9824", "knownVectorHello")
    // Surrounding whitespace/newlines must not change the hash.
    expectHash("  hello\n", "2cf24dba5fb0a30e26e83b2ac5b9e29e1b161e5c1fa7425e73043362938b9824", "trimsWhitespace")
    // Empty after trim → SHA-256 of "".
    expectHash("   \n  ", "e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855", "emptyAfterTrim")

    // signalContents formatting.
    let body = VoiceSignal.signalContents(hash: "abc", timestamp: 1700000000)
    if body != "abc\n1700000000\n" {
        failures.append("VoiceSignal.signalContents: got \(body.debugDescription); expected \"abc\\n1700000000\\n\"")
    }

    return failures
}
