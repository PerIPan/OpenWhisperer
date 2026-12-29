import Foundation
import OpenWhispererKit

/// Checks for the recording wave: one bar per 20 ms whatever the microphone's buffer size, a fast
/// rise and a softer fall, a buffer's bars shown one after the other, the taper, and what the owner
/// asked for: that the wave opens quickly (26 Dec 2026) and goes down faster (28 Dec 2026).
func waveLevelsFailures() -> [String] {
    var failures: [String] = []
    func expect(_ condition: Bool, _ name: String, _ detail: String = "") {
        if !condition { failures.append("Wave.\(name)\(detail.isEmpty ? "" : ": \(detail)")") }
    }
    func near(_ a: Float, _ b: Float) -> Bool { abs(a - b) < 1e-4 }
    func cut(_ samples: [Float], with cutter: inout WaveCutter) -> WaveBlocks {
        samples.withUnsafeBufferPointer { cutter.cut($0) }
    }
    func values(_ blocks: WaveBlocks) -> [Float] { (0..<blocks.count).map { blocks[$0] } }

    // MARK: Blocks

    // 100 ms at 48 kHz is five blocks of 960 frames, each with its own loudness.
    var cutter = WaveCutter(sampleRate: 48_000)
    let steps: [Float] = [0.1, 0.2, 0.3, 0.4, 0.5]
    let stepped = cut(steps.flatMap { [Float](repeating: $0, count: 960) }, with: &cutter)
    expect(stepped.count == 5 && zip(values(stepped), steps).allSatisfy(near), "cut.100ms", "got \(values(stepped))")

    // Hands-free judges silence by the whole buffer's RMS, as before there were blocks.
    let noisy = (0..<4_800).map { Float(sin(Double($0) * 0.37)) * Float($0 % 7) * 0.01 }
    let whole = (noisy.reduce(Float(0)) { $0 + $1 * $1 } / Float(noisy.count)).squareRoot()
    cutter = WaveCutter(sampleRate: 48_000)
    _ = cut([Float](repeating: 1, count: 500), with: &cutter)   // a rest that must not count
    let measured = cut(noisy, with: &cutter).rms
    expect(measured == whole, "cut.rms", "the whole buffer's RMS must stay bit for bit: \(measured), not \(whole)")
    expect(cut([], with: &cutter).rms == 0 && cut([], with: &cutter).count == 0, "cut.empty")

    // The bars a second do not depend on the buffer size, nor on the sample rate.
    for rate in [16_000.0, 24_000, 44_100, 48_000, 96_000] {
        for frames in [128, 512, 1_024, 4_096, 4_410, 4_800, 19_200] where Double(frames) / rate <= 0.4 {
            var cutter = WaveCutter(sampleRate: rate)
            var bars = 0, fed = 0
            while Double(fed) < rate * 4 {
                bars += cut([Float](repeating: 0.01, count: frames), with: &cutter).count
                fed += frames
            }
            let perSecond = Double(bars) / (Double(fed) / rate)
            expect(abs(perSecond - 50) < 0.6, "cut.rate",
                   "\(frames) frames at \(Int(rate)) Hz give \(perSecond) bars a second, not 50")
        }
    }

    // Longer than any buffer Apple's header names (400 ms): the newest blocks are kept.
    cutter = WaveCutter(sampleRate: 1_000)   // 20 frames a block
    let long = cut((0..<40).flatMap { [Float](repeating: Float($0), count: 20) }, with: &cutter)
    expect(long.count == WaveBlocks.capacity && near(long[0], Float(40 - WaveBlocks.capacity))
           && near(long[long.count - 1], 39), "cut.long", "got \(values(long))")
    expect(Double(WaveBlocks.capacity) * WaveLevels.blockSeconds > 0.42, "cut.capacity",
           "a buffer of 400 ms, and the rest of the one before, must fit")

    // MARK: Rise and fall

    func blocks(_ rms: [Float]) -> WaveBlocks {
        var cutter = WaveCutter(sampleRate: 50)   // one sample is one block
        return cut(rms, with: &cutter)
    }
    let loud: Float = 0.1   // far above where the level is full
    var levels = WaveLevels()
    levels.append(blocks([loud, loud]), at: 0)
    var shown = levels.shown(at: 10)
    expect(shown.count == WaveLevels.count, "levels.count")
    expect(near(shown[48], 0.7) && near(shown[49], 0.91), "levels.rise", "got \(shown.suffix(2))")
    levels.append(blocks([0, 0]), at: 10)
    shown = levels.shown(at: 20)
    expect(near(shown[48], 0.91 * 0.55) && near(shown[49], 0.91 * 0.55 * 0.55), "levels.fall", "got \(shown.suffix(2))")
    // The scale is the one of March 2026: full from an RMS of 0.0083.
    expect(near(WaveLevels.level(rms: 0.005), 0.6) && WaveLevels.level(rms: 0.02) == 1 && WaveLevels.level(rms: 0) == 0,
           "levels.scale")

    // MARK: A buffer's bars one after the other

    let ramp: [Float] = [0.001, 0.002, 0.003, 0.004, 0.005]
    levels = WaveLevels()
    levels.append(blocks(ramp), at: 100)
    let all = Array(levels.shown(at: 101).suffix(5))
    for (after, bars) in [(0.0, 1), (0.01, 1), (0.03, 2), (0.05, 3), (0.07, 4), (0.09, 5), (5, 5)] {
        let now = levels.shown(at: 100 + after)
        expect(now.count == WaveLevels.count && Array(now.suffix(bars)) == Array(all.prefix(bars)) && now[49 - bars] == 0,
               "levels.pace", "\(after) s after the buffer: \(now.suffix(6))")
    }
    expect(levels.shown(at: 99).last == all[0], "levels.pace.early", "a time before the buffer shows its first bar")
    // The next buffer comes early: what was held back is shown at once, nothing is lost.
    levels.append(blocks([0.005]), at: 100.03)
    expect(Array(levels.shown(at: 100.03).suffix(6).prefix(5)) == all, "levels.pace.next", "got \(levels.shown(at: 100.03).suffix(6))")
    // A buffer too short for a block changes nothing, the pace of the last one included.
    levels = WaveLevels()
    levels.append(blocks(ramp), at: 100)
    levels.append(WaveBlocks(), at: 100.01)
    expect(levels.shown(at: 100.03) == { var l = WaveLevels(); l.append(blocks(ramp), at: 100); return l.shown(at: 100.03) }(),
           "levels.pace.none")

    // MARK: While hands-free only listens

    // Drawn every 0.1 s, the row must move one bar a redraw and not five, whatever the buffers, and
    // a bar must keep its height once it is shown. The loudness never repeats, so a row moved by
    // any other number of bars does not match.
    for (rate, frames) in [(48_000.0, 4_800), (16_000, 1_600), (44_100, 4_410), (48_000, 9_600), (48_000, 19_200)] {
        for phase in [0.01, 0.05, 0.09] {
            var cutter = WaveCutter(sampleRate: rate)
            levels = WaveLevels()
            var delivered = 0, before: [Float]?, moves = Set<Int>()
            let bufferSeconds = Double(frames) / rate
            for read in 0..<80 {
                let now = 1 + phase + Double(read) * 0.1
                while Double(delivered + 1) * bufferSeconds <= now {
                    let samples = (delivered * frames..<(delivered + 1) * frames).map {
                        Float(0.004 + 0.003 * sin(Double($0) / rate * 1.7) + 0.001 * sin(Double($0) / rate * 23))
                    }
                    delivered += 1
                    levels.append(cut(samples, with: &cutter), at: Double(delivered) * bufferSeconds)
                }
                let row = levels.shown(at: now, listening: true)
                if let before {
                    moves.insert((0...10).first { row.dropLast($0).elementsEqual(before.dropFirst($0)) } ?? -1)
                }
                before = row
            }
            expect(moves == [1], "listening.pace",
                   "\(frames) frames at \(Int(rate)) Hz, read \(phase) s after a buffer: moved by \(moves.sorted()) bars a read (-1: a bar shown before changed), not by 1")
        }
    }
    // Its bars are the loudness of 100 ms, with the rise and fall of the others.
    levels = WaveLevels()
    levels.append(blocks([0.001, 0.002, 0.003, 0.004, 0.005, 0, 0, 0, 0]), at: 0)
    expect(near(levels.shown(at: 1, listening: true)[49], 0.7 * 120 * Float(0.000_011).squareRoot()), "listening.level",
           "got \(levels.shown(at: 1, listening: true).suffix(2))")
    levels.append(blocks([0]), at: 1)
    expect(near(levels.shown(at: 1, listening: true)[49], 0.55 * levels.shown(at: 1, listening: true)[48])
           && levels.shown(at: 1, listening: true)[48] > 0, "listening.rest", "blocks left at a buffer's end open the next bar")

    // The picture mode gives the levels as they are to be drawn.
    let picture = (0..<50).map { Float($0) / 50 }
    expect(WaveLevels(showing: picture).shown(at: 0) == picture, "levels.showing")
    expect(WaveLevels(showing: picture).shown(at: 0, listening: true) == picture, "levels.showing.listening")
    expect(WaveLevels(showing: [0.5]).shown(at: 0) == [Float](repeating: 0, count: 49) + [0.5], "levels.showing.short")
    expect(WaveLevels(showing: []).shown(at: 0) == [Float](repeating: 0, count: 50), "levels.showing.none")

    // MARK: Taper

    let n = 33   // the bars at the default width
    let newest = (0..<n).map { WaveTaper.newestLast.factor(at: $0, of: n) }
    let both = (0..<n).map { WaveTaper.symmetric.factor(at: $0, of: n) }
    expect(newest[n - 1] == 0.5 && newest[n - 2] == 0.75 && newest[n - 3] == 1, "taper.newest",
           "the newest bar starts at half and is full after two: got \(newest.suffix(3))")
    expect(newest.prefix(n / 2) == both.prefix(n / 2), "taper.oldest", "the old side is as it was")
    expect(both[0] == 0 && both[n - 1] == 0 && both == both.reversed().map { $0 }
           || zip(both, both.reversed()).allSatisfy { abs($0 - $1) < 1e-9 }, "taper.symmetric", "got \(both)")
    expect(both[n / 2] == 1, "taper.middle")
    for taper in [WaveTaper.newestLast, .symmetric] {
        expect(taper.factor(at: 0, of: 1).isFinite, "taper.one")
    }

    // MARK: How fast it opens

    // A sudden loud sound after silence, averaged over when it starts in a buffer and in a frame.
    // Through 2.2.0, calculated: 0.09 s and 0.17 s with small buffers, 0.85 s and 1.55 s with
    // buffers of 100 ms.
    for frames in [512, 4_800] {
        let opening = waveOpening(framesPerBuffer: frames, bars: n)
        expect(opening.half < 0.16 && opening.nearlyFull < 0.2 && opening.row < 0.7, "opens",
               "\(frames) frames: half \(opening.half), 90% \(opening.nearlyFull), three quarters of the row \(opening.row)")
    }

    // A wide overlay shows all 50 bars, and takes longer to fill.
    let wide = waveOpening(framesPerBuffer: 4_800, bars: WaveLevels.count)
    expect(wide.row < 0.95, "opens.wide", "50 bars, 4800 frames: three quarters of the row \(wide.row)")

    // MARK: How fast it goes down

    // In bars, from full to a tenth: 9 through 2.2.1, now 4. While something is recorded a bar is 20 ms
    // of sound, while hands-free only listens 100 ms.
    for (listens, seconds) in [(false, WaveLevels.blockSeconds), (true, WaveLevels.blockSeconds * Double(WaveLevels.listeningBlocks))] {
        levels = WaveLevels()
        let perBar = listens ? WaveLevels.listeningBlocks : 1
        for bar in 0..<30 { levels.append(blocks([Float](repeating: bar < 15 ? loud : 0, count: perBar)), at: Double(bar)) }
        let row = levels.shown(at: 100, listening: listens)
        let full = row.lastIndex { $0 > 0.99 } ?? -1
        let half = (row[(full + 1)...].firstIndex { $0 <= 0.5 } ?? 99) - full
        let tenth = (row[(full + 1)...].firstIndex { $0 <= 0.1 } ?? 99) - full
        expect(full >= 0 && half == 2 && tenth == 4, "falls.bars",
               "\(listens ? "listening" : "recording"): under half after \(half) bars (\(Double(half) * seconds) s), under a tenth after \(tenth) (\(Double(tenth) * seconds) s)")
    }
    // But not at once. One quiet block between two syllables leaves its bar at more than half, and it
    // goes up faster than down: that is what keeps the row from being cut into single bars.
    expect(WaveLevels.fall < 0.5 && WaveLevels.fall < WaveLevels.rise, "falls.soft", "\(WaveLevels.fall) of the way in one bar")

    // On the screen, from the end of a loud sound, averaged as above. Through 2.2.1, calculated, with
    // buffers of 100 ms: half 0.18 s, a tenth 0.30 s, no bar left above a tenth 0.82 s; while hands-free only
    // listens 0.4 s, 1.0 s and 3.6 s. The first 0.1 s is the buffer, and 0.66 s of the last number (3.3 s
    // listening) is the way along the row, which `blockSeconds` sets and the fall does not.
    for frames in [512, 4_800] {
        let closing = waveClosing(framesPerBuffer: frames, bars: n)
        expect(closing.half < 0.16 && closing.tenth < 0.2 && closing.row < 0.78, "closes",
               "\(frames) frames: half \(closing.half), a tenth \(closing.tenth), the row \(closing.row)")
    }
    let resting = waveClosing(framesPerBuffer: 4_800, bars: n, listening: true)
    expect(resting.half < 0.35 && resting.tenth < 0.55, "closes.listening",
           "half \(resting.half), a tenth \(resting.tenth), the row \(resting.row)")

    // Ctrl+C with Ctrl as the key starts and cancels a recording: it must not flash the overlay.
    expect(OverlayPresence.appearDelayForRecording == 0.2, "appearDelay", "the wait before a recording shows stays (plan of 2.2.1)")

    // MARK: The microphone's buffers, for the log

    var rate = BufferRate()
    var lines: [String] = []
    for i in 0..<100 {
        // The first ones reach the main thread together, once it is done opening the microphone.
        let now = i < 4 ? 50 : 50 + Double(i) * 0.1
        if let line = rate.line(frames: 4_800, sampleRate: 48_000, at: now) { lines.append(line) }
    }
    expect(lines == ["Microphone: 4800 frames per buffer at 48000 Hz, 10.0 buffers a second"], "bufferRate", "got \(lines)")
    return failures
}

/// Seconds from a sudden loud sound until the wave, `bars` wide and drawn every 0.05 s, has a bar
/// at half height, one at 90%, and three quarters of its bars at half height or more. Through the
/// code the app runs, averaged over the sound's place in a buffer and a frame.
func waveOpening(framesPerBuffer frames: Int, bars: Int, sampleRate: Double = 48_000)
    -> (half: Double, nearlyFull: Double, row: Double) {
    let frame = 0.05, bufferSeconds = Double(frames) / sampleRate
    let quarters = Int((Double(bars) * 0.75).rounded(.up))
    var sums = (half: 0.0, nearlyFull: 0.0, row: 0.0), runs = 0.0
    for place in 0..<10 {
        for phase in 0..<10 {
            var cutter = WaveCutter(sampleRate: sampleRate), levels = WaveLevels()
            let start = 4 + Int((Double(place) + 0.5) / 10 * Double(max(frames, 960)))   // the first loud frame
            let begins = Double(start) / sampleRate
            var buffer = 0, tick = (Double(phase) + 0.5) / 10 * frame
            var found: (half: Double?, nearlyFull: Double?, row: Double?)
            while found.half == nil || found.nearlyFull == nil || found.row == nil, tick < 30 {
                while Double(buffer + 1) * bufferSeconds <= tick {   // delivered once it is full
                    let samples = (buffer * frames..<(buffer + 1) * frames).map { $0 >= start ? Float(0.1) : 0 }
                    buffer += 1
                    levels.append(samples.withUnsafeBufferPointer { cutter.cut($0) }, at: Double(buffer) * bufferSeconds)
                }
                let heights = levels.shown(at: tick).suffix(bars).enumerated().map {
                    Double($1) * WaveTaper.newestLast.factor(at: $0, of: bars)
                }
                let tallest = heights.max() ?? 0
                if found.half == nil, tallest >= 0.5 { found.half = tick - begins }
                if found.nearlyFull == nil, tallest >= 0.9 { found.nearlyFull = tick - begins }
                if found.row == nil, heights.filter({ $0 >= 0.5 }).count >= quarters { found.row = tick - begins }
                tick += frame
            }
            sums.half += found.half ?? 30
            sums.nearlyFull += found.nearlyFull ?? 30
            sums.row += found.row ?? 30
            runs += 1
        }
    }
    return (sums.half / runs, sums.nearlyFull / runs, sums.row / runs)
}

/// Seconds from the end of a loud sound until the wave, `bars` wide, has its newest bar at half its
/// height, at a tenth, and no bar left above a tenth: the tall ones travel along the row until they
/// leave it, at `WaveLevels.blockSeconds` a bar. Drawn every 0.05 s, every 0.1 s while hands-free only
/// listens. Through the code the app runs, averaged over the end's place in a buffer and a frame.
func waveClosing(framesPerBuffer frames: Int, bars: Int, listening: Bool = false, sampleRate: Double = 48_000)
    -> (half: Double, tenth: Double, row: Double) {
    let frame = listening ? 0.1 : 0.05, bufferSeconds = Double(frames) / sampleRate
    let loud = Int(6 * sampleRate)   // the row is full of it
    var sums = (half: 0.0, tenth: 0.0, row: 0.0), runs = 0.0
    for place in 0..<10 {
        for phase in 0..<10 {
            var cutter = WaveCutter(sampleRate: sampleRate), levels = WaveLevels()
            let ends = loud / frames * frames + Int((Double(place) + 0.5) / 10 * Double(max(frames, 960)))
            let end = Double(ends) / sampleRate
            var buffer = 0, tick = (Double(phase) + 0.5) / 10 * frame
            var found: (half: Double?, tenth: Double?, row: Double?)
            while found.half == nil || found.tenth == nil || found.row == nil, tick < 30 {
                while Double(buffer + 1) * bufferSeconds <= tick {
                    let samples = (buffer * frames..<(buffer + 1) * frames).map { $0 < ends ? Float(0.1) : 0 }
                    buffer += 1
                    levels.append(samples.withUnsafeBufferPointer { cutter.cut($0) }, at: Double(buffer) * bufferSeconds)
                }
                if tick >= end {
                    let shown = levels.shown(at: tick, listening: listening).suffix(bars).map { Double($0) }
                    let heights = shown.enumerated().map { $1 * WaveTaper.newestLast.factor(at: $0, of: bars) }
                    if found.half == nil, shown[bars - 1] <= 0.5 { found.half = tick - end }
                    if found.tenth == nil, shown[bars - 1] <= 0.1 { found.tenth = tick - end }
                    if found.row == nil, !heights.contains(where: { $0 > 0.1 }) { found.row = tick - end }
                }
                tick += frame
            }
            sums.half += found.half ?? 30
            sums.tenth += found.tenth ?? 30
            sums.row += found.row ?? 30
            runs += 1
        }
    }
    return (sums.half / runs, sums.tenth / runs, sums.row / runs)
}
