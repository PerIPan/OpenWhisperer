import OpenWhispererKit

/// Checks for `SpeechChunks` (where a long dictation is cut) and `Transcript` (what its pieces
/// add up to).
func speechChunksFailures() -> [String] {
    var failures: [String] = []
    func expect(_ condition: Bool, _ name: String, _ detail: @autoclosure () -> String) {
        if !condition { failures.append("SpeechChunks.\(name): \(detail())") }
    }
    let rate = 16_000

    // How long a piece may be.
    for (language, glossary, want) in [("en", false, 30.0), ("en", true, 15), ("el", false, 15), (nil, false, 15)]
        as [(String?, Bool, Double)] {
        let got = SpeechChunks.maxSeconds(language: language, hasGlossary: glossary)
        expect(got == want, "maxSeconds", "\(language ?? "auto"), glossary \(glossary): \(got), expected \(want)")
    }

    // Every sample lands in exactly one piece, and no piece is longer than allowed. 30.5 s is
    // the length whose last half second WhisperKit's own chunker drops.
    var audio = TestAudio()
    for seconds in [0.2, 14.9, 15, 15.1, 16, 29.8, 30.5, 45.4, 60.6, 601] {
        let samples = audio.noise(seconds, level: 0.01)
        for limit in [15.0, 30.0] {
            let ranges = SpeechChunks.ranges(of: samples, maxSeconds: limit)
            var next = 0
            for range in ranges {
                expect(range.lowerBound == next, "coverage", "\(seconds) s at \(limit): \(ranges)")
                expect(range.count <= Int(limit) * rate, "length", "\(seconds) s at \(limit): \(range)")
                next = range.upperBound
            }
            expect(next == samples.count, "coverage", "\(seconds) s at \(limit) ends at \(next) of \(samples.count)")
            if ranges.count > 1 {
                expect(ranges.last!.count >= 3 * rate, "tail", "\(seconds) s at \(limit): last \(ranges.last!)")
            }
        }
    }
    expect(SpeechChunks.ranges(of: [], maxSeconds: 15).isEmpty, "empty", "a piece out of nothing")

    // The cut falls in the pause, also when the pause is only quieter, not silent.
    for room: Float in [0, 0.005] {
        var speech = audio.noise(20, level: 0.05)
        speech.replaceSubrange((11 * rate)..<(11 * rate + rate / 2), with: audio.noise(0.5, level: room))
        let cut = SpeechChunks.ranges(of: speech, maxSeconds: 15)[0].upperBound
        expect((11 * rate...(11 * rate + rate / 2)).contains(cut), "pause", "cut at \(cut), pause at \(11 * rate)")
    }

    // The token limit: 224 with the prompt and its opening token.
    for (tokens, prompt, want) in [(224, 0, true), (223, 0, false), (150, 73, true), (149, 73, false), (5, 0, false)] {
        expect(SpeechChunks.reachedLimit(tokens: tokens, promptTokens: prompt) == want, "reachedLimit",
               "\(tokens) with a prompt of \(prompt)")
    }
    for seconds in [4.0, 7, 15, 30] {
        let samples = audio.noise(seconds, level: 0.01)
        let halves = SpeechChunks.halves(of: samples) ?? []
        expect(halves.count == 2 && halves[0].lowerBound == 0 && halves[0].upperBound == halves[1].lowerBound
                   && halves[1].upperBound == samples.count, "halves", "\(seconds) s: \(halves)")
    }
    expect(SpeechChunks.halves(of: audio.noise(2, level: 0.01)) == nil, "halves", "2 s was cut again")

    // Transcript: pieces that failed (nil).
    let sums: [([String?], String, Transcript.Missing)] = [
        ([], "", .nothing), ([""], "", .nothing), (["One."], "One.", .nothing),
        ([" One.", "", "Two. "], "One. Two.", .nothing),
        (["One.", nil], "One.", .end), (["One.", nil, nil], "One.", .end),
        (["One.", nil, "Three."], "One. Three.", .middle), ([nil, "Two."], "Two.", .middle),
        (["One.", nil, "Three.", nil], "One. Three.", .middle),
        ([nil], "", .middle), (["", nil], "", .middle),
        (["修复这个错误。", "然后运行测试。"], "修复这个错误。然后运行测试。", .nothing),
        (["ตรวจสอบ", "สุดท้าย"], "ตรวจสอบสุดท้าย", .nothing),
        (["打开设置。", "Then stop."], "打开设置。 Then stop.", .nothing),
        (["감사합니다.", "다음은"], "감사합니다. 다음은", .nothing),
    ]
    for (pieces, text, missing) in sums {
        let got = Transcript(pieces: pieces)
        if got != Transcript(text: text, missing: missing) {
            failures.append("Transcript(\(pieces)): \(got.text.debugDescription), \(got.missing); expected \(text.debugDescription), \(missing)")
        }
    }
    return failures
}
