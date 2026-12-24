import Foundation

/// Whether a recording holds anything worth transcribing.
///
/// Whisper turns silence and room noise into text ("you", "Thank you.", "Vielen Dank."), which
/// was then typed and, with Auto-Submit or Hands-Free, sent. A voice rises and falls, a room
/// does not, so the test is relative: the clip is refused only when almost none of it rises
/// above its own quietest parts. In doubt it answers yes, because a refused sentence is worse
/// than an invented word.
public enum SpeechGate {
    public struct Levels: Equatable, Sendable {
        /// Level of the clip's quietest tenth, from its first sound on: the room.
        public let floor: Float
        /// Its loudest level.
        public let peak: Float
        /// Seconds that stand out from the room.
        public let voicedSeconds: Double
    }

    /// Recorder output: 16 kHz mono.
    static let sampleRate = 16_000
    /// 20 ms.
    static let frame = 320
    /// A level is the median of five frames, so a key click or the app's own start sound
    /// (two frames) never counts.
    static let steadyFrames = 5
    /// How far above the room counts as voice. Steady noise (white, pink, brown, a hum) stays
    /// under 1.33; speech half as loud as the room it is spoken in reaches 1.4.
    static let voicedRatio: Float = 1.35
    /// Below this the "room" is digital silence, and dither would look like a voice next to it.
    static let quietestRoom: Float = 0.0001
    /// The smallest step of the recorder's 16-bit samples. A microphone that has just been
    /// opened can deliver zeros first: they are not the room, and next to them the room itself
    /// would count as voice.
    static let noSound: Float = 1 / 32_768
    /// Three levels. The shortest word measured ("ja", 0.26 s in all, cut tight) has six.
    static let shortestVoice = 0.06

    public static func hasSpeech(_ samples: [Float]) -> Bool {
        levels(of: samples).voicedSeconds >= shortestVoice
    }

    public static func levels(of samples: [Float]) -> Levels {
        let frames = Array(frameLevels(samples).drop { $0 < noSound })
        guard frames.count >= steadyFrames else { return Levels(floor: 0, peak: 0, voicedSeconds: 0) }
        let steady = (0...(frames.count - steadyFrames)).map {
            frames[$0..<($0 + steadyFrames)].sorted()[steadyFrames / 2]
        }
        let sorted = steady.sorted()
        let floor = sorted[sorted.count / 10]
        let threshold = max(floor, quietestRoom) * voicedRatio
        let voiced = steady.lazy.filter { $0 > threshold }.count
        return Levels(floor: floor, peak: sorted[sorted.count - 1],
                      voicedSeconds: Double(voiced * frame) / Double(sampleRate))
    }

    /// Level (RMS) of each whole 20 ms frame, in the band where a voice stands out: 300 to
    /// 3,000 Hz, each side cut twice. Rumble and hiss vary by themselves and would hide it.
    static func frameLevels(_ samples: [Float]) -> [Float] {
        var levels: [Float] = []
        levels.reserveCapacity(samples.count / frame)
        let high: Float = 1 / (1 + 2 * .pi * 300 / Float(sampleRate))
        let low: Float = 1 - exp(-2 * .pi * 3_000 / Float(sampleRate))
        var lastIn = samples.first ?? 0, lastHigh: Float = 0
        var high1: Float = 0, high2: Float = 0, low1: Float = 0, low2: Float = 0
        var sum: Float = 0, filled = 0
        for x in samples {
            high1 = high * (high1 + x - lastIn)
            lastIn = x
            high2 = high * (high2 + high1 - lastHigh)
            lastHigh = high1
            low1 += low * (high2 - low1)
            low2 += low * (low1 - low2)
            sum += low2 * low2
            filled += 1
            if filled == frame {
                levels.append((sum / Float(frame)).squareRoot())
                sum = 0
                filled = 0
            }
        }
        return levels
    }
}
