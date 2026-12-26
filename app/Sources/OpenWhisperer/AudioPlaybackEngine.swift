import AVFoundation
import Foundation
import OpenWhispererKit

/// In-process gapless PCM player built on one `AVAudioEngine` + `AVAudioPlayerNode`. Sentences
/// are scheduled as they synthesize; queued buffers play back-to-back with no gap. macOS plays to
/// the default output device, so no `AVAudioSession` is needed.
///
/// Owned and serialized by `TTSPlaybackController` (an actor), so nothing here is called
/// concurrently. The `scheduleBuffer` completion handler runs on an AVAudioEngine thread and must
/// not call the engine or the player: `player.stop()` holds the engine's own lock while it waits
/// for that handler. It only reports the clip, and the controller answers with `ended`.
final class AudioPlaybackEngine {
    private let engine = AVAudioEngine()
    private let player = AVAudioPlayerNode()
    private let format: AVAudioFormat
    private var ledger = PlaybackLedger<AVAudioPCMBuffer>()
    /// `interrupt()` was called and `restart()` has not run yet: clips wait in the ledger.
    private(set) var isInterrupted = false
    private var configChangeObserver: NSObjectProtocol?

    /// Invoked when a clip is over, with its id: heard to its end, or thrown away.
    var onClipEnded: (@Sendable (Int) -> Void)?
    /// Invoked when the audio output changed (device switch, sample rate, sleep and wake) or can't
    /// be opened: the engine has stopped. The controller answers with `interrupt()`, then `restart()`.
    var onOutputChanged: (@Sendable () -> Void)?

    /// The rate this engine's graph is wired at. Everything scheduled must already be at this
    /// rate — `schedule` takes no per-item rate — so `TTSEngines` resamples against this same
    /// constant rather than a second literal that could drift out of step with it.
    static let defaultSampleRate: Double = 24_000

    init(sampleRate: Double = AudioPlaybackEngine.defaultSampleRate) {
        guard let fmt = AVAudioFormat(
            commonFormat: .pcmFormatFloat32, sampleRate: sampleRate, channels: 1, interleaved: false) else {
            fatalError("AudioPlaybackEngine: unsupported PCM format at \(sampleRate) Hz")
        }
        format = fmt
        engine.attach(player)
        engine.connect(player, to: engine.mainMixerNode, format: format)

        // Output-band tap for the overlay's "Speaking…" spectrum display. Installed once
        // here (not per-utterance) so it lives for the engine's whole lifetime. Runs on
        // an AVAudioEngine render thread; PlaybackLevelMeter.push hops to the main queue.
        // `SpectrumGate` skips it while no analyzer style is on screen.
        engine.mainMixerNode.installTap(onBus: 0, bufferSize: 2_048, format: nil) { buffer, _ in
            guard SpectrumGate.isEnabled else { return }
            PlaybackLevelMeter.shared.push(bands: Self.spectrumBands(buffer: buffer))
        }

        // The system posts this when the audio configuration changes (sleep/wake,
        // output-device switch, sample-rate change): the engine stops and any
        // scheduled buffers' completions are silently lost. Without this handler,
        // the ledger never empties, the drain never fires, and the controller
        // wedges every future utterance behind a lock that never clears (observed
        // 2026-07-17 after an overnight sleep). Report it so the controller recovers.
        configChangeObserver = NotificationCenter.default.addObserver(
            forName: .AVAudioEngineConfigurationChange, object: engine, queue: nil
        ) { [weak self] _ in
            self?.onOutputChanged?()
        }
    }

    deinit {
        if let configChangeObserver {
            NotificationCenter.default.removeObserver(configChangeObserver)
        }
    }

    /// The output changed, or the replies are paused: stop the graph and keep every clip not heard
    /// to its end.
    func interrupt() {
        isInterrupted = true
        ledger.interrupted()
        player.stop()
        engine.stop()
    }

    /// Start again and play what `interrupt()` kept, the clip that was cut from its start. Throws
    /// while a new device is not ready; the clips stay for the next try. `isRetry`: see
    /// `PlaybackLedger.replay`.
    func restart(isRetry: Bool) throws {
        try engine.start()
        isInterrupted = false
        for entry in ledger.replay(isRetry: isRetry) { hand(entry) }
    }

    /// Open the output device before there is something to play, so that it is awake for the
    /// first sound. A failure is reported by the `schedule` that follows.
    func wake() {
        if !isInterrupted, !engine.isRunning { try? engine.start() }
    }

    /// Reduce `buffer`'s channel-0 samples to `SpectrumBands.bandCount` normalized band
    /// energies. Mirrors `AudioRecorder.spectrumBands`'s shape.
    private static func spectrumBands(buffer: AVAudioPCMBuffer) -> [Float] {
        guard let channelData = buffer.floatChannelData else {
            return [Float](repeating: 0, count: SpectrumBands.bandCount)
        }
        let count = Int(buffer.frameLength)
        guard count > 0 else { return [Float](repeating: 0, count: SpectrumBands.bandCount) }
        let samples = Array(UnsafeBufferPointer(start: channelData[0], count: count))
        return SpectrumBands.bands(samples: samples, sampleRate: Float(buffer.format.sampleRate))
    }

    /// True when nothing is queued or playing.
    var isIdle: Bool { ledger.isEmpty }

    /// The output keeps changing and nothing gets played (`PlaybackLedger.isStuck`).
    var isStuck: Bool { ledger.isStuck }

    /// Length of everything scheduled and not heard to its end.
    var unplayedSeconds: TimeInterval {
        ledger.entries.reduce(0) { $0 + Double($1.clip.frameLength) } / format.sampleRate
    }

    /// Count a clip `onClipEnded` reported; true when it was the last one. A stopped engine
    /// reports clips it never played, before the output change is announced: those stay.
    func ended(_ id: Int) -> Bool {
        engine.isRunning && ledger.played(id)
    }

    /// Schedule one chunk of 24 kHz mono samples for gapless playback, applying `volume` gain.
    /// Starts the engine + node on the first chunk.
    func schedule(_ samples: [Float], volume: Float) {
        guard !samples.isEmpty,
              let buffer = Self.makeBuffer(samples, format: format, volume: volume) else { return }

        if !isInterrupted, !engine.isRunning {
            var started = false
            // Stopped with clips left: the output changed and the news is still on its way. Starting
            // it here would count the clips it threw away as heard.
            if ledger.isEmpty {
                do {
                    try engine.start()
                    started = true
                } catch {
                    NSLog("AudioPlaybackEngine: engine.start failed: \(error)")
                }
            }
            if !started {
                interrupt()
                onOutputChanged?()
            }
        }

        let entry = ledger.add(buffer)
        if !isInterrupted { hand(entry) }
    }

    private func hand(_ entry: PlaybackLedger<AVAudioPCMBuffer>.Entry) {
        player.scheduleBuffer(entry.clip, completionCallbackType: .dataPlayedBack) { [onClipEnded, id = entry.id] _ in
            onClipEnded?(id)
        }
        // `play()` raises an exception on a stopped engine: one the output stopped just now is
        // restarted by `restart()`.
        if !player.isPlaying, engine.isRunning { player.play() }
    }

    /// Stop playback immediately and discard everything queued (barge-in / supersede). The next
    /// `schedule` starts the engine again.
    func stop() {
        ledger.removeAll()
        isInterrupted = false
        player.stop()
        engine.stop()
    }

    /// Build a mono float buffer from `samples`, applying `volume` gain clamped to [-1, 1].
    static func makeBuffer(_ samples: [Float], format: AVAudioFormat, volume: Float) -> AVAudioPCMBuffer? {
        guard let buffer = AVAudioPCMBuffer(
            pcmFormat: format, frameCapacity: AVAudioFrameCount(samples.count)) else { return nil }
        buffer.frameLength = AVAudioFrameCount(samples.count)
        guard let channel = buffer.floatChannelData?[0] else { return nil }
        let gain = max(0, volume)
        for i in samples.indices {
            let v = samples[i] * gain
            channel[i] = v > 1 ? 1 : (v < -1 ? -1 : v)
        }
        return buffer
    }
}
