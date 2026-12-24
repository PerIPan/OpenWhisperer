import Foundation

/// Cuts a long dictation into pieces the speech model can decode whole.
///
/// The model writes at most 224 tokens per window, glossary included, and stops there without
/// an error. Measured on 29.8 s of Greek: the last sentence was lost, and with a glossary the
/// last third. English needs about half as many tokens per second, so a full 30 s window fits.
/// Telugu and Kannada reach the limit in 14 s, hence `halves`.
///
/// WhisperKit's own chunker is not used: it drops a last remainder of up to a second, and a
/// piece that fails is only left out of the text.
public enum SpeechChunks {
    static let sampleRate = 16_000
    /// The model's own window.
    static let longest: Double = 30
    /// For every other language, auto-detect included, and whenever a glossary is sent along.
    static let dense: Double = 15
    /// A cut leaves at least this much for the last piece: a fragment is heard badly.
    static let shortestTail: Double = 3
    /// A pause is judged over this many 20 ms frames (0.3 s).
    static let pauseFrames = 15

    public static func maxSeconds(language: String?, hasGlossary: Bool) -> Double {
        language == "en" && !hasGlossary ? longest : dense
    }

    /// Sample ranges that cover `samples` without a gap or an overlap, none longer than
    /// `maxSeconds`, cut at the quietest 0.3 s in the second half of each piece.
    public static func ranges(of samples: [Float], maxSeconds: Double) -> [Range<Int>] {
        let limit = Int(maxSeconds * Double(sampleRate))
        guard samples.count > limit else { return samples.isEmpty ? [] : [0..<samples.count] }
        let levels = SpeechGate.frameLevels(samples)
        let tail = min(Int(shortestTail * Double(sampleRate)), limit / 4)
        var ranges: [Range<Int>] = []
        var start = 0
        while samples.count - start > limit {
            let cut = quietestPoint(levels, from: start + limit / 2,
                                    to: min(start + limit, samples.count - tail))
            ranges.append(start..<cut)
            start = cut
        }
        ranges.append(start..<samples.count)
        return ranges
    }

    /// The model's window, in tokens.
    public static let tokenLimit = 224

    /// Whether a window stopped at the limit instead of at the end of the speech.
    /// `tokens` counts its text with the four opening tokens and the closing one; a prompt adds
    /// itself and its own opening token.
    public static func reachedLimit(tokens: Int, promptTokens: Int) -> Bool {
        tokens + (promptTokens > 0 ? promptTokens + 1 : 0) >= tokenLimit
    }

    /// Two shorter pieces for one that reached the limit; nil when it is so short that the
    /// model was repeating itself, not writing down speech.
    public static func halves(of samples: [Float]) -> [Range<Int>]? {
        let seconds = Double(samples.count) / Double(sampleRate)
        return seconds < 4 ? nil : ranges(of: samples, maxSeconds: seconds * 2 / 3)
    }

    /// The middle of the quietest stretch between two samples; of equal ones, the last.
    private static func quietestPoint(_ levels: [Float], from low: Int, to high: Int) -> Int {
        let frame = SpeechGate.frame
        let first = low / frame + 1
        let last = high / frame - pauseFrames
        guard first <= last else { return high }
        var best = high
        var lowest = Float.infinity
        for start in first...last {
            let level = levels[start..<(start + pauseFrames)].reduce(0, +)
            if level <= lowest {
                lowest = level
                best = (start + pauseFrames / 2) * frame
            }
        }
        return best
    }
}
