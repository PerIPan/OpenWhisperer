import Foundation

/// How long a transcription may run before the watchdog gives up on it.
///
/// **The budget grows with the audio.** It used to be a flat 35 s. Decode time scales with clip
/// length, so a long enough dictation always lost: measured 2026-09-29, the translating
/// checkpoint decodes at ~0.3x realtime on an M-series Mac (2.0–2.3 s for a 7.7 s clip). The
/// watchdog cancels the task and the audio is already drained (`exportPCMFloat()` empties the
/// recorder), so a timeout loses everything the user said. One second of budget per second of
/// audio leaves well over 2x headroom on both checkpoints.
///
/// **It starts once the model is loaded.** Loading had a budget of its own (180 s) inside the
/// same watchdog, and a first download takes longer than that: the dictation was thrown away.
public enum TranscriptionBudget {
    /// The fixed part.
    public static let base: TimeInterval = 35
    /// Recorder output rate: 16 kHz mono.
    public static let sampleRate: Double = 16_000
    /// After a longer wait for the model nobody is watching any more: the text is still typed,
    /// but Return is not pressed.
    public static let longWait: TimeInterval = 180

    public static func seconds(sampleCount: Int) -> TimeInterval {
        base + Double(max(0, sampleCount)) / sampleRate
    }
}

/// The longest a recording may run, in any mode, before it is stopped and transcribed.
///
/// A forgotten press-to-talk (or a release no layer ever saw) would otherwise record without end.
/// So would hands-free, which ends a recording after a silence: the silence is judged by the
/// room's noise when hands-free was switched on, and in a room that has become louder it never
/// comes. Ten minutes is far beyond any dictation; hitting it stops and transcribes into the
/// history, but **types nothing** — nobody is watching, the captured target app may have changed,
/// and Auto-Submit or hands-free would press Enter after ten minutes of room audio.
public enum RecordingCap {
    public static let seconds: TimeInterval = 600
}
