import Foundation

/// Per-band peak markers with a hold window then a constant-rate fall —
/// the classic analyzer "peak cap" physics. Pure state machine over
/// (bands, timestamp) so it stays CLT-testable; rendering owns the instance.
public struct PeakHold {
    private var peaks: [Float] = []
    private var heldAt: [Double] = []
    private let holdSeconds: Double
    private let fallPerSecond: Float

    /// By eye, in LED Bars and Graph: from the top to a tenth in 0.55 s. Through 2.2.1 a mark stood for 0.5 s
    /// and fell 1.5 a second, 1.1 s in all (the owner, 28 Dec 2026: "can we also get the lines down a bit
    /// faster? like they are slow"). It must stand longer than the quiet between two syllables, 0.1 to 0.2 s.
    public init(holdSeconds: Double = 0.25, fallPerSecond: Float = 3) {
        self.holdSeconds = holdSeconds
        self.fallPerSecond = fallPerSecond
    }

    /// Advance to `time` and fold in the live `bands`; returns current peak levels.
    public mutating func update(bands: [Float], at time: Double) -> [Float] {
        // All-zero input means "idle" (the taps publish zeros when nothing is
        // recording or playing): clear the caps immediately so the render
        // timeline can pause without freezing caps mid-air.
        if bands.allSatisfy({ $0 == 0 }) {
            peaks = bands
            heldAt = [Double](repeating: time, count: bands.count)
            return peaks
        }
        if peaks.count != bands.count {
            peaks = bands
            heldAt = [Double](repeating: time, count: bands.count)
            return peaks
        }
        for i in bands.indices {
            if bands[i] >= peaks[i] {
                peaks[i] = bands[i]
                heldAt[i] = time
            } else {
                let overdue = time - heldAt[i] - holdSeconds
                if overdue > 0 {
                    // Fall for the time elapsed past the hold window, then keep the
                    // fall continuous: advance heldAt so the next frame measures
                    // its overdue from now.
                    peaks[i] = max(bands[i], peaks[i] - fallPerSecond * Float(overdue))
                    heldAt[i] = time - holdSeconds
                }
            }
        }
        return peaks
    }
}
