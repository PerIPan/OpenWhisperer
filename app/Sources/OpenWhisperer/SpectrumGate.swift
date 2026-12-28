import Foundation
import OpenWhispererKit

/// Whether anything is currently displaying the analyzer bands.
///
/// Both audio taps — the mic input tap in `AudioRecorder` and the TTS output tap in
/// `AudioPlaybackEngine` — reduce every buffer to `SpectrumBands.bandCount` band energies
/// on a real-time render thread. Only three of the four overlay styles draw that result:
/// the default `.wave` style reads `AudioRecorder.wave` instead (see `OverlayStyle
/// .usesSpectrumBands`). So on default settings the filterbank was computed and thrown
/// away on every callback, and with the overlay hidden it was computed for nobody at all.
///
/// What that saved is small: ~0.5 ms for 2048 frames of playback and ~0.12 ms for 512 of the
/// microphone, while audio is rendered. Those are the sizes the two taps ask for, not what they get:
/// every tap measured since (26 Dec 2026, no device) delivered 100 ms at a time, so fewer and longer
/// buffers. The work grows with the frames, so a second of sound should cost much the same; that is
/// worked out, not measured. Measured on hardware on 2026-09-06 (2.0.4 against
/// 2.0.5): no drain at idle after a reply (0.08% against 0.03% of a core) and no measurable
/// saving while one played. An earlier text here said "about 1% of a core, forever" after the
/// first reply; that was wrong. With no player node playing, the engine does not pull and the
/// tap does not fire, and since 2.1.2 the engine is stopped 2 s after the last reply anyway.
/// The gate is kept because the work it removes is provably for nobody.
///
/// **`TranscriptionOverlay` is the sole writer.** The gate encodes "does anyone need bands?"
/// as "is the overlay on screen on a band-drawing style" (on screen, not merely switched on:
/// with "Show only while active" it is on and out of sight at rest), so deleting or replacing the overlay
/// silently disables every analyzer style with no compiler or test failure — relevant to
/// `docs/superpowers/plans/2026-07-13-notch-status-indicator.md`, which retires
/// `TranscriptionOverlay`. A *second* simultaneous consumer (a Settings live preview, a notch
/// indicator) must turn this into a demand count rather than add a second writer.
///
/// Deliberately unsynchronized, unlike `AudioRecorder`'s `_bufferingForSTT` /
/// `silenceDetectionEnabled`, which guard the same main-writes/RT-reads shape with
/// `bufferLock` per an earlier review (C-2 / C-3). The difference is intentional: this is a
/// single-writer `Bool` read exactly once per tap invocation, so it cannot tear and cannot be
/// hoisted across callbacks, and a stale read costs one analyzed-or-skipped frame — not worth
/// taking a lock on an audio thread for. `nonisolated(unsafe)` marks the departure explicitly
/// so it fails loudly rather than silently if this target ever moves to strict concurrency.
enum SpectrumGate {
    nonisolated(unsafe) private static var _isEnabled = false

    /// Read from audio render threads.
    static var isEnabled: Bool { _isEnabled }

    /// Recompute from the overlay's live state. Call whenever visibility or style changes.
    /// Main thread only — the overlay's `isVisible`/`analyzerStyle` are main-thread state.
    static func update(visible: Bool, style: OverlayStyle) {
        dispatchPrecondition(condition: .onQueue(.main))
        let enabled = visible && style.usesSpectrumBands
        guard enabled != _isEnabled else { return }
        _isEnabled = enabled
        // Going dark: drop the last frame so re-enabling can't flash stale bands. A tap
        // callback that passed the guard microseconds earlier can still land its push after
        // this, leaving one stale frame behind a closed gate — harmless, since nothing reads
        // playback bands while the gate is off and the next enable overwrites within a frame.
        if !enabled { PlaybackLevelMeter.shared.reset() }
    }
}
