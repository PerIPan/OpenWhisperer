import Foundation
import AppKit
import os
import OpenWhispererKit

/// Orchestrates in-process TTS playback: splits text into sentences, synthesizes each via
/// `TTSEngines` (Pocket TTS), and schedules them onto a gapless `AudioPlaybackEngine` so the first
/// sentence plays while later ones synthesize. A sentence Pocket can't say is skipped, not
/// stood in for (owner, 3 Nov 2026), and the sentences after it still play. Owns the `tts_playing.lock` file and publishes the same
/// "Speaking…" state in-process via `TTSPlaybackState` (overlay waveform + hands-free
/// mic-muting subscribe to it). Barge-in cancels pending synthesis — freeing
/// the ANE for STT — and stops audio instantly; `stop(id:)` does that for one text only, and
/// `pause()` stops only the sound, until it is known whether the user dictates.
actor TTSPlaybackController {
    private let tts: TTSEngines
    private let engine = AudioPlaybackEngine()
    private var playTask: Task<Void, Never>?

    /// The texts to speak, the one being spoken included.
    private var queue = ReplyQueue() {
        didSet {
            let now = queue
            mirror.withLock { $0 = now }
            // Who speaks, for the overlay. Here and nowhere else: every change of the text whose turn
            // it is passes this, so no name is left beside another text, or after its own.
            TTSPlaybackState.shared.setCallerName(now.current?.callerName)
            StateSignal.post()
        }
    }
    /// `queue` for the HTTP server, which must not wait for this actor: it can be busy opening the
    /// audio output. Written only by `queue`'s `didSet`, so the two cannot drift apart.
    private nonisolated let mirror = OSAllocatedUnfairLock(initialState: ReplyQueue())
    /// A text sounds, is being synthesized or waits (`GET /v1/state`).
    nonisolated var isSpeaking: Bool { !mirror.withLock { $0.isIdle } }
    /// A text more would not be spoken (`ReplyQueue.fullMessage`).
    nonisolated var isFull: Bool { mirror.withLock { $0.isFull } }

    private var drainWatchdog: Task<Void, Never>?

    /// Slack added to the scheduled audio's own duration before the drain watchdog gives up.
    /// Generous on purpose: firing early would cut off a reply, and the failure it catches
    /// is permanent, so being late costs nothing.
    private static let drainGrace: TimeInterval = 10

    /// Stops the engine once nothing has played for `idleDelay`: while it runs, macOS keeps the
    /// output device open and the Mac does not go to sleep on its own.
    private var idleStop: Task<Void, Never>?
    private static let idleDelay: TimeInterval = 2

    /// Goes on with the reply after the audio output changed or a pause. The device may not be
    /// ready at once (Bluetooth), so it is tried for 5 s.
    private var restart: Task<Void, Never>?
    private static let restartDelay: TimeInterval = 0.25
    private static let restartTries = 20

    /// Bumped on barge-in to invalidate the entire queue and any active playback.
    private var generation = 0
    /// Bumped on starting any item to identify the currently active item's task/callbacks.
    private var activeItemGen = 0
    private var synthDone = false

    init(tts: TTSEngines) {
        self.tts = tts
    }

    /// Longest single utterance accepted. The 1 MB request cap already lets one call queue
    /// hours of speech; spoken summaries are a paragraph at most.
    private static let maxTextLength = 8_000

    /// Speak `text` after the texts already waiting. Returns the id `stop(id:)` takes, or nil when
    /// the queue is full and it will not be spoken. `callerName`: who speaks (`SpeechRequest`), shown
    /// while this text is read, never read out.
    @discardableResult
    func play(text: String, voice: String, callerName: String? = nil) -> String? {
        let clipped = text.count > Self.maxTextLength
            ? String(text.prefix(Self.maxTextLength)) : text
        guard let id = queue.add(text: clipped, voice: voice, callerName: callerName) else { return nil }
        if queue.current == nil {
            startNext()
        }
        return id
    }

    /// Barge in and speak `text` — one actor hop, so it cannot interleave with another caller.
    ///
    /// `await bargeIn()` followed by `await play()` is two separate entries: a second preview
    /// can land its `bargeIn()` between the first's two calls, which re-stamps the first item
    /// with the *bumped* generation so it passes the staleness guard and plays anyway, and the
    /// second then queues behind it. Both previews play in sequence instead of the second
    /// replacing the first. Callers that mean "replace whatever is playing" must use this.
    func replaceNow(text: String, voice: String) async {
        await tts.retryFile(voice: voice)
        bargeIn()
        play(text: text, voice: voice)
    }

    private func startNext() {
        guard let item = queue.next() else {
            removeLock()
            stopEngineWhenIdle()
            return
        }
        startItem(item)
    }

    private func startItem(_ item: ReplyQueue.Item) {
        activeItemGen += 1
        let itemGen = activeItemGen
        // Barge-in empties the queue, so what comes out of it always belongs to this generation.
        let parentGen = generation

        synthDone = false

        let sentences = SentenceSplitter.split(item.text)
        guard !sentences.isEmpty else {
            itemFinished(itemGen: itemGen, parentGen: parentGen)
            return
        }
        let volume = Self.readVolume()

        engine.onClipEnded = { [weak self] id in
            Task { await self?.clipEnded(id) }
        }
        engine.onOutputChanged = { [weak self] in
            Task { await self?.outputChanged() }
        }
        idleStop?.cancel()

        playTask = Task {
            var scheduledFrames = 0
            // Hold off playing if the user is currently speaking/recording, or may be about to.
            while await self.mustWait() {
                if Task.isCancelled || parentGen != self.generation || itemGen != self.activeItemGen { return }
                try? await Task.sleep(nanoseconds: 100_000_000) // 100ms
            }

            if Task.isCancelled || parentGen != self.generation || itemGen != self.activeItemGen { return }
            self.writeLock()
            // Runs while the first sentence is synthesized, so the device is open before its
            // first sound and nothing waits for it.
            Task { if itemGen == self.activeItemGen, self.queue.current != nil { self.engine.wake() } }

            var skipped = 0
            for (index, sentence) in sentences.enumerated() {
                if Task.isCancelled || parentGen != self.generation || itemGen != self.activeItemGen { break }
                do {
                    var samples = try await self.tts.synthesizeSamples(sentence, voice: item.voice).samples
                    if Task.isCancelled || parentGen != self.generation || itemGen != self.activeItemGen { break }
                    // "Speaking" ends with the last sound, not with the quiet after it.
                    if index == sentences.count - 1 { samples = PocketWAV.endingWithSound(samples) }
                    scheduledFrames += samples.count
                    self.engine.schedule(samples, volume: volume)
                } catch is CancellationError {
                    break
                } catch {
                    // Not spoken, by any voice (owner, 3 Nov 2026); the next sentence still tries.
                    // A model that isn't ready or is resting fails each sentence at once, so a
                    // reply it can't say costs no time. PocketSpeaker logged why.
                    skipped += 1
                }
            }
            if skipped > 0 { NSLog("TTSPlaybackController: \(skipped) of \(sentences.count) sentence(s) not spoken") }
            self.synthFinished(itemGen: itemGen, parentGen: parentGen,
                               scheduledFrames: scheduledFrames)
        }
    }

    /// Stop playback and cancel pending synthesis immediately (barge-in / supersede).
    func bargeIn() {
        generation += 1
        queue.removeAll()
        playTask?.cancel()
        playTask = nil
        stopEngine()
        removeLock()
    }

    // MARK: - The trigger key (Hold-to-Talk)

    /// The trigger key went down. The sound stops at once, but nothing is dropped, and synthesis
    /// goes on: the press may be a shortcut (Ctrl+C with Ctrl as the key). `goOn()` or
    /// `bargeInFromPause()` must follow, whatever happens in between.
    func pause() {
        queue.pause()
        if queue.current != nil { interruptEngine() }
    }

    /// The press was a shortcut: the reply goes on from the start of the sentence that was cut, as
    /// after an output change, and the texts behind it still wait.
    func goOn() {
        queue.goOn()
        endInterruption()
    }

    /// The press was a dictation: barge in, as of the moment the key went down. A text that came
    /// since is spoken once the recording has ended.
    func bargeInFromPause() {
        guard queue.dropPaused() else { return endInterruption() }
        generation += 1
        playTask?.cancel()
        playTask = nil
        stopEngine()
        removeLock()
        startNext()
    }

    /// Play on, if the engine is still interrupted: the paused text can be over by now, or stopped
    /// by its id. An engine left interrupted would keep every later clip waiting.
    private func endInterruption() {
        guard engine.isInterrupted else { return }
        guard queue.current != nil else { return engine.stop() }
        restartEngine(isRetry: false)
    }

    /// Stop one text, whether it sounds, is being synthesized or waits; the others are still
    /// spoken. False when it is over or was never here.
    ///
    /// Never through `bargeIn()`: a new `generation` throws the whole queue away. A new
    /// `activeItemGen` is enough for what this text's synthesis and timers still report to count
    /// for nothing, and the stopped engine has forgotten its clips.
    func stop(id: String) -> Bool {
        guard let place = queue.remove(id: id) else { return false }
        guard place == .current else { return true }
        activeItemGen += 1
        playTask?.cancel()
        playTask = nil
        stopEngine()
        startNext()
        return true
    }

    /// Stop the engine and everything waiting on it.
    private func stopEngine() {
        drainWatchdog?.cancel()
        drainWatchdog = nil
        restart?.cancel()
        restart = nil
        engine.stop()
    }

    private func stopEngineWhenIdle() {
        idleStop?.cancel()
        idleStop = Task {
            try? await Task.sleep(nanoseconds: UInt64(Self.idleDelay * 1_000_000_000))
            guard !Task.isCancelled, queue.current == nil, engine.isIdle else { return }
            restart?.cancel()
            engine.stop()
        }
    }

    // MARK: - Completion coordination

    private func itemFinished(itemGen: Int, parentGen: Int) {
        guard parentGen == generation && itemGen == activeItemGen else { return }
        drainWatchdog?.cancel()
        drainWatchdog = nil
        startNext()
  }

    /// A clip is over. The last one ends the item, but only if synthesis is also done — otherwise
    /// more sentences are still on the way and will re-fill the queue. Clip ids are never reused,
    /// so a late report about an earlier item counts for nothing.
    private func clipEnded(_ id: Int) {
        guard engine.ended(id), synthDone else { return }
        itemFinished(itemGen: activeItemGen, parentGen: generation)
    }

    /// The synthesis loop ended. Finish now if the queue is already empty; otherwise the final
    /// drain callback will.
    private func synthFinished(itemGen: Int, parentGen: Int, scheduledFrames: Int) {
        guard parentGen == generation && itemGen == activeItemGen else { return }
        synthDone = true
        if engine.isIdle {
            itemFinished(itemGen: itemGen, parentGen: parentGen)
            return
        }
        // Everything is scheduled; normally the drain callback finishes the item. But that
        // callback only arrives if the output device actually renders — with an aggregate /
        // multi-output device whose member is disconnected, `engine.start()` succeeds and
        // nothing plays, so `pending` never returns to zero. Without this watchdog the lock
        // is never released and the overlay's 33 fps "Speaking…" animation runs for the life
        // of the process (~12% of a core, observed 2026-09-06).
        let expected = Double(scheduledFrames) / AudioPlaybackEngine.defaultSampleRate
        startDrainWatchdog(itemGen: itemGen, parentGen: parentGen, after: expected + Self.drainGrace)
    }

    private func startDrainWatchdog(itemGen: Int, parentGen: Int, after seconds: TimeInterval) {
        drainWatchdog?.cancel()
        drainWatchdog = Task { [weak self] in
            try? await Task.sleep(nanoseconds: UInt64(max(1, seconds) * 1_000_000_000))
            guard !Task.isCancelled else { return }
            await self?.drainTimedOut(itemGen: itemGen, parentGen: parentGen)
        }
    }

    /// The scheduled audio outlived its own duration plus slack without draining. Treat it
    /// like a playback failure: stop the graph (which empties its ledger, so the next utterance
    /// isn't queued behind clips that will never end) and release the UI.
    private func drainTimedOut(itemGen: Int, parentGen: Int) {
        guard parentGen == generation, itemGen == activeItemGen, !engine.isIdle else { return }
        NSLog("TTSPlaybackController: playback never drained — output device may not be rendering")
        giveUp()
    }

    /// There is no output to play on: drop this reply and the ones waiting, stop any further
    /// synthesis, and take "Speaking…" off the screen.
    private func giveUp() {
        NSLog("TTSPlaybackController: no audio output; \(queue.waiting.count + 1) reply(ies) dropped")
        playTask?.cancel()
        queue.removeAll()
        stopEngine()
        removeLock()
    }

    // MARK: - Output changes

    /// The audio output changed (headphones on or off, another device, wake from sleep) or could
    /// not be opened, and the engine stopped. The replies stay: once the output is ready, this one
    /// goes on from the start of the sentence that was cut. One change can arrive as several
    /// notifications, and each starts the wait again.
    private func outputChanged() {
        guard queue.current != nil else { return engine.stop() }
        interruptEngine()
        // The trigger key is down, and opening the microphone can change the output (AirPods).
        // What the press was decides whether the reply goes on.
        guard !queue.isPaused else { return }
        guard !engine.isStuck else { return giveUp() }
        NSLog("TTSPlaybackController: the audio output changed or is not ready; the reply goes on when it is")
        restartEngine(isRetry: true)
    }

    /// Stop the sound and keep the clips for `restartEngine`.
    private func interruptEngine() {
        engine.interrupt()
        drainWatchdog?.cancel()
        drainWatchdog = nil
        restart?.cancel()
        restart = nil
    }

    /// Start the interrupted engine again. `isRetry`: the output went away and gets a moment
    /// first, and the try counts (`PlaybackLedger.isStuck`). After a pause it is tried at once.
    private func restartEngine(isRetry: Bool) {
        restart?.cancel()
        restart = Task {
            for attempt in 0..<Self.restartTries {
                if isRetry || attempt > 0 {
                    try? await Task.sleep(nanoseconds: UInt64(Self.restartDelay * 1_000_000_000))
                }
                guard !Task.isCancelled else { return }
                do {
                    try engine.restart(isRetry: isRetry)
                } catch {
                    continue
                }
                if synthDone, !engine.isIdle {
                    startDrainWatchdog(itemGen: activeItemGen, parentGen: generation,
                                       after: engine.unplayedSeconds + Self.drainGrace)
                }
                return
            }
            giveUp()
        }
    }

    // MARK: - Lock file + volume

    private var lockURL: URL { Paths.appSupport.appendingPathComponent("tts_playing.lock") }
    // The lock file stays — it is part of the documented Application Support bus — but the
    // app no longer polls it back off disk to learn its own state; `TTSPlaybackState` is the
    // in-process signal the overlay and DictationManager subscribe to.
    private func writeLock() {
        try? Data().write(to: lockURL)
        TTSPlaybackState.shared.set(true)
    }
    private func removeLock() {
        try? FileManager.default.removeItem(at: lockURL)
        TTSPlaybackState.shared.set(false)
        // Playback has fully stopped (queue drained, barge-in, or playback error) —
        // clear the wave instead of leaving it frozen on the last levels.
        PlaybackLevelMeter.shared.reset()
    }

    private static func readVolume() -> Float {
        TTSVolume.parse(try? String(contentsOf: Paths.ttsVolume, encoding: .utf8))
    }

    /// A text whose turn has come waits while the trigger key is down and may be starting a
    /// recording, and while one runs.
    private func mustWait() async -> Bool {
        if queue.isPaused { return true }
        return await isUserRecording()
    }

    private func isUserRecording() async -> Bool {
        await MainActor.run {
            guard let delegate = AppDelegate.shared else { return false }
            return delegate.dictationManager.recorder.state == .recording
        }
    }
}
