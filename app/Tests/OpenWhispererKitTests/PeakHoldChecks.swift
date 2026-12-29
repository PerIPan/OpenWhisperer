import Foundation
import OpenWhispererKit

/// Checks for `PeakHold` — per-band peak markers with hold + gravity fall
/// (LED bar caps, graph peak line).
func peakHoldFailures() -> [String] {
    var failures: [String] = []
    func expect(_ condition: Bool, _ name: String, _ detail: String) {
        if !condition { failures.append("PeakHold.\(name): \(detail)") }
    }

    var hold = PeakHold(holdSeconds: 0.5, fallPerSecond: 1.0)

    // Rising band sets the peak immediately.
    var peaks = hold.update(bands: [0.8, 0.2], at: 0)
    expect(peaks == [0.8, 0.2], "rise", "got \(peaks)")

    // Within the hold window the peak stays even though the band dropped.
    peaks = hold.update(bands: [0.1, 0.1], at: 0.3)
    expect(peaks[0] == 0.8, "holds", "got \(peaks[0])")

    // After the hold window the peak falls at fallPerSecond.
    peaks = hold.update(bands: [0.1, 0.1], at: 0.7)   // 0.2 s past hold → fell ~0.2
    expect(abs(peaks[0] - 0.6) < 0.011, "falls", "got \(peaks[0])")

    // The peak never falls below the live band.
    peaks = hold.update(bands: [0.55, 0.1], at: 0.8)
    expect(peaks[0] == 0.55, "floorsAtBand", "got \(peaks[0])")

    // A new maximum re-arms the hold. (Non-zero floor: exact all-zeros now
    // means "idle" and clears the caps — see quietResets below.)
    peaks = hold.update(bands: [0.9, 0.1], at: 1.0)
    expect(peaks[0] == 0.9, "rearm", "got \(peaks[0])")
    peaks = hold.update(bands: [0.01, 0.01], at: 1.4)
    expect(peaks[0] == 0.9, "rearmHolds", "got \(peaks[0])")

    // Band-count changes (style switch mid-flight) reset cleanly.
    peaks = hold.update(bands: [0.3], at: 2.0)
    expect(peaks == [0.3], "resize", "got \(peaks)")

    // All-zero input = idle: caps clear immediately so the render timeline
    // can pause without freezing caps mid-air.
    peaks = hold.update(bands: [0.9, 0.4], at: 3.0)
    peaks = hold.update(bands: [0, 0], at: 3.1)
    expect(peaks == [0, 0], "quietResets", "got \(peaks)")

    // MARK: How fast a mark goes down (LED Bars, and Graph's line)

    // From the end of a loud sound, as it is drawn: the bar jumps down with the next 100 ms of sound, its
    // mark stands for a moment and falls. Through 2.2.1, calculated: half 0.97 s, a tenth 1.23 s (the owner,
    // 28 Dec 2026: "can we also get the lines down a bit faster? like they are slow").
    let falling = markFalling(PeakHold())
    expect(falling.bar < 0.2, "bar", "the bar itself is down after \(falling.bar) s")
    expect(falling.half < 0.6 && falling.tenth < 0.72, "falls.fast", "half \(falling.half) s, a tenth \(falling.tenth) s")
    // It stands longer than the quiet between two syllables, 100 to 200 ms, or it would go up and down
    // with every one of them and mark nothing.
    var standing = PeakHold()
    _ = standing.update(bands: [0.9], at: 0)
    expect(standing.update(bands: [0.05], at: 0.2) == [0.9], "stands", "a mark must stand through 200 ms of quiet")

    return failures
}

/// Seconds from the end of a loud sound until its bar is down, and until the mark above it is at half
/// its height and at a tenth. The sound comes 100 ms at a time and is drawn 30 times a second, as in LED
/// Bars; averaged over the end's place in a buffer and a frame. The room is still heard: with nothing
/// at all in any band the marks go at once.
func markFalling(_ new: PeakHold) -> (bar: Double, half: Double, tenth: Double) {
    let frame = 1.0 / 30, bufferSeconds = 0.1, room: Float = 0.05
    var sums = (bar: 0.0, half: 0.0, tenth: 0.0), runs = 0.0
    for place in 0..<10 {
        for phase in 0..<10 {
            var hold = new
            let end = 2 + (Double(place) + 0.5) / 10 * bufferSeconds
            var tick = (Double(phase) + 0.5) / 10 * frame
            var found: (bar: Double?, half: Double?, tenth: Double?)
            while found.bar == nil || found.half == nil || found.tenth == nil, tick < 30 {
                // The buffer drawn now is the last one that is full; one that holds some of the sound is loud.
                let loud = (tick / bufferSeconds).rounded(.down) * bufferSeconds - bufferSeconds < end - 1e-9
                let mark = hold.update(bands: [loud ? 1 : room], at: tick)[0]
                if tick >= end {
                    if found.bar == nil, !loud { found.bar = tick - end }
                    if found.half == nil, mark <= 0.5 { found.half = tick - end }
                    if found.tenth == nil, mark <= 0.1 { found.tenth = tick - end }
                }
                tick += frame
            }
            sums.bar += found.bar ?? 30
            sums.half += found.half ?? 30
            sums.tenth += found.tenth ?? 30
            runs += 1
        }
    }
    return (sums.bar / runs, sums.half / runs, sums.tenth / runs)
}
