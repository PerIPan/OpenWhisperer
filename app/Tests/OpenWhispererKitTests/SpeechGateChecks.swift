import Foundation
import OpenWhispererKit

/// Repeatable noise and voice-like sound at 16 kHz, for the checks below.
struct TestAudio {
    private var state: UInt64 = 7

    private mutating func random() -> Float {
        state = state &* 6_364_136_223_846_793_005 &+ 1_442_695_040_888_963_407
        return Float(state >> 40) / Float(1 << 24) * 2 - 1
    }

    mutating func noise(_ seconds: Double, level: Float) -> [Float] {
        (0..<Int(seconds * 16_000)).map { _ in random() * level * 1.732 }
    }

    /// Low, uneven noise: a fan, traffic, wind.
    mutating func rumble(_ seconds: Double, level: Float) -> [Float] {
        var last: Float = 0
        return noise(seconds, level: level).map { x in
            last = 0.995 * last + x * 0.1
            return last
        }
    }

    /// A word: a 140 Hz voice with overtones that swells and fades.
    static func word(_ seconds: Double, level: Float) -> [Float] {
        let count = Int(seconds * 16_000)
        return (0..<count).map { i in
            let t = Float(i) / 16_000
            let tone = (1...12).reduce(Float(0)) { $0 + sin(2 * .pi * 140 * Float($1) * t) / Float($1) }
            return tone * level * 1.6 * sin(.pi * Float(i) / Float(count))
        }
    }

    static func add(_ sound: [Float], to base: [Float], at seconds: Double) -> [Float] {
        var out = base
        for (i, x) in sound.enumerated() where i + Int(seconds * 16_000) < out.count {
            out[i + Int(seconds * 16_000)] += x
        }
        return out
    }
}

/// Checks for `SpeechGate`: silence and room noise are refused, a quiet voice never is.
/// The thresholds were set on real (synthesized) speech and noise run through the speech
/// model; these are stand-ins that build in no time.
func speechGateFailures() -> [String] {
    var failures: [String] = []
    var audio = TestAudio()
    func expect(_ samples: [Float], speech: Bool, _ name: String) {
        if SpeechGate.hasSpeech(samples) != speech {
            failures.append("SpeechGate.\(name): hasSpeech = \(!speech); \(SpeechGate.levels(of: samples))")
        }
    }

    expect([], speech: false, "empty")
    expect([0.5, -0.5], speech: false, "lessThanAFrame")
    for seconds in [0.3, 0.6, 3, 30] {
        expect([Float](repeating: 0, count: Int(seconds * 16_000)), speech: false, "digitalSilence \(seconds) s")
        for level: Float in [0.00003, 0.0003, 0.003, 0.03] {
            expect(audio.noise(seconds, level: level), speech: false, "noise \(level), \(seconds) s")
            expect(audio.rumble(seconds, level: level), speech: false, "rumble \(level), \(seconds) s")
        }
    }
    // A loud 50 Hz rumble that drifts, and a constant offset, are not a voice.
    let rumble = (0..<48_000).map { i -> Float in
        let t = Float(i) / 16_000
        return 0.05 + 0.002 * sin(2 * .pi * 12 * t) + 0.01 * sin(2 * .pi * 50 * t)
    }
    expect(zip(rumble, audio.noise(3, level: 0.003)).map(+), speech: false, "rumbleAndOffset")
    // A key click: 10 ms, thirty times louder than the room.
    let click = audio.noise(0.01, level: 0.1)
    expect(TestAudio.add(click, to: audio.noise(1, level: 0.003), at: 0.5), speech: false, "click")
    let typing = [0.4, 0.7, 1.3, 1.6, 2.2].reduce(audio.noise(3, level: 0.003)) { TestAudio.add(click, to: $0, at: $1) }
    expect(typing, speech: false, "fiveClicks")

    // A microphone that has just been opened can deliver zeros first. They are not the room.
    for (zeros, seconds) in [(0.1, 0.5), (0.2, 1), (0.3, 2), (0.45, 0.5)] {
        let silence = [Float](repeating: 0, count: Int(zeros * 16_000))
        for level: Float in [0.00003, 0.0003, 0.001, 0.003, 0.03] {
            expect(silence + audio.noise(seconds - zeros, level: level), speech: false,
                   "noise \(level) after \(zeros) s of zeros, \(seconds) s in all")
            // The microphone's constant offset arrives with the first real sample.
            expect(silence + audio.noise(seconds - zeros, level: level).map { $0 + 0.02 }, speech: false,
                   "noise \(level) with an offset after \(zeros) s of zeros, \(seconds) s in all")
        }
        for level: Float in [0.0005, 0.001, 0.01, 0.1] {
            expect(silence + TestAudio.word(0.25, level: level), speech: true, "word \(level) right after \(zeros) s of zeros")
            let room = audio.noise(1, level: level * 0.5)
            expect(silence + TestAudio.add(TestAudio.word(0.25, level: level), to: room, at: 0.4), speech: true,
                   "word \(level) in a room after \(zeros) s of zeros")
        }
    }

    // A voice, down to a whisper into a badly set microphone, held in a room or cut tight.
    for level: Float in [0.0005, 0.001, 0.01, 0.1] {
        expect(TestAudio.word(0.25, level: level), speech: true, "word \(level), tight")
        for room: Float in [0.1, 0.3, 0.5, 1] {
            let noise = audio.noise(2, level: level * room)
            expect(TestAudio.add(TestAudio.word(0.25, level: level), to: noise, at: 1), speech: true,
                   "word \(level), in a room \(room) times as loud")
        }
    }
    // One short word in a long silent recording.
    expect(TestAudio.add(TestAudio.word(0.2, level: 0.01), to: audio.noise(60, level: 0.002), at: 40),
           speech: true, "oneWordInAMinute")
    return failures
}
