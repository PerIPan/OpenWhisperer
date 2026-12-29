import AVFoundation
import AppKit
import CoreAudio
import Combine
import os.log
import OpenWhispererKit

private let audioLog = OSLog(subsystem: "com.openwhisperer.app", category: "audio")

/// Records microphone audio, keeps the levels the overlay's wave draws,
/// and exports 16 kHz mono Float32 PCM for in-process WhisperKit transcription.
class AudioRecorder: ObservableObject {
    enum State {
        case idle, recording, uploading
        /// Hands-free: listening for keyword, mic open but not buffering for STT
        case listening
    }

    // @Published must only be mutated from main thread
    @Published var state: State = .idle
    /// What the overlay's wave draws. Main thread only, and not @Published on purpose: the wave
    /// reads it on a clock of its own (`OverlayWave`), and a publish for every microphone buffer
    /// redrew it on top of that.
    var wave = WaveLevels()
    /// The microphone is open. The wave's clock runs only then.
    @Published private(set) var isOpen = false
    /// Normalized (0…1) per-band energy of the latest input buffer's channel-0 samples,
    /// for the overlay's segmented spectrum display — see `SpectrumBands`.
    @Published private(set) var spectrumBands: [Float] = []
    @Published var micPermission = AVCaptureDevice.authorizationStatus(for: .audio) == .authorized {
        didSet { if micPermission, engineError == MicrophoneInput.notAllowed { engineError = nil } }
    }
    /// Why the microphone could not be opened, so the UI can surface it (T2.3). Nil once it opens.
    @Published var engineError: String?
    /// True when audio level is below silence threshold (hands-free mode)
    @Published var isSilent: Bool = true

    /// Called when silence exceeds the configured threshold (hands-free mode).
    /// Fired on the main thread.
    var onSilenceTimeout: (() -> Void)?

    /// Called with raw audio buffers for keyword detection (any thread).
    var onRawAudioBuffer: ((AVAudioPCMBuffer) -> Void)?

    enum InputChange {
        /// Another microphone was opened, or the same one again. The recording goes on.
        case replaced
        /// The microphone is gone and none could be opened. A recording stays `.recording`, with
        /// what it holds, for the owner to finish; `.listening` becomes `.idle`.
        case lost
        /// The input changed while none was open: there may be a microphone now.
        case available
    }
    /// Called on the main thread.
    var onInputChange: ((InputChange) -> Void)?

    /// Ambient noise floor (calibrated on hands-free activation)
    private(set) var ambientNoiseFloor: Float = 0.01
    /// Speech threshold multiplier over ambient noise floor
    var speechThresholdMultiplier: Float = 4.0
    /// Silence duration threshold in seconds (configurable, default 3)
    var silenceThresholdSeconds: TimeInterval = 3.0
    /// Whether silence detection is active (hands-free mode).
    /// Read from audio tap thread, written from main — use lock for thread safety (C-3).
    private var _silenceDetectionEnabled = false
    var silenceDetectionEnabled: Bool {
        get { bufferLock.lock(); defer { bufferLock.unlock() }; return _silenceDetectionEnabled }
        set { bufferLock.lock(); _silenceDetectionEnabled = newValue; bufferLock.unlock() }
    }

    @Published private(set) var silenceStart: Date?
    private var silenceFired = false
    /// Whether we are currently buffering PCM for STT (false in listening stage).
    /// Read from audio tap thread, written from main — use lock for thread safety (C-2).
    private var _bufferingForSTT = false
    private var bufferingForSTT: Bool {
        get { bufferLock.lock(); defer { bufferLock.unlock() }; return _bufferingForSTT }
        set { bufferLock.lock(); _bufferingForSTT = newValue; bufferLock.unlock() }
    }

    private var engine: AVAudioEngine? {
        didSet { if isOpen != (engine != nil) { isOpen = engine != nil } }
    }
    private var engineObserver: NSObjectProtocol?
    /// The input `engine` was opened on.
    private var openInput: (device: AudioDeviceID, format: AVAudioFormat)?
    private var recovery = MicrophoneRecovery()
    /// The next try to open the microphone again after the input changed.
    private var recoveryTry: DispatchWorkItem?
    private var pcmBuffers: [AVAudioPCMBuffer] = []
    private let bufferLock = NSLock()
    /// Protected by bufferLock — accessed from audio tap thread and main thread.
    private var converter: AVAudioConverter?
    private let targetSampleRate: Double = 16000
    /// The open microphone's buffers, for one line in the log.
    private var bufferRate = BufferRate()
    // swiftlint:disable:next force_unwrapping — PCM Int16 16kHz mono is always supported
    private let targetFormat: AVAudioFormat = {
        guard let fmt = AVAudioFormat(commonFormat: .pcmFormatInt16,
                                       sampleRate: 16000,
                                       channels: 1,
                                       interleaved: true) else {
            fatalError("AVAudioFormat failed for PCM Int16 16kHz mono: unsupported platform")
        }
        return fmt
    }()

    /// False for a recorder that is only looked at and never opens the microphone: the overlay's
    /// placeholder, and the one behind the pictures of `--render-windows`.
    private let checksPermission: Bool

    init(skipPermissionCheck: Bool = false) {
        checksPermission = !skipPermissionCheck
        if checksPermission {
            checkPermission()
            watchInput()
        }
    }

    // MARK: - Permissions

    func checkPermission() {
        guard checksPermission else { return }
        guard AVCaptureDevice.authorizationStatus(for: .audio) == .notDetermined else {
            DispatchQueue.main.async { self.refreshPermission() }
            return
        }
        AVCaptureDevice.requestAccess(for: .audio) { [weak self] granted in
            DispatchQueue.main.async { self?.micPermission = granted }
        }
    }

    /// Read the permission again. Never asks for it.
    func refreshPermission() {
        let granted = AVCaptureDevice.authorizationStatus(for: .audio) == .authorized
        if granted != micPermission { micPermission = granted }
    }

    func openMicSettings() {
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Microphone") {
            NSWorkspace.shared.open(url)
        }
    }

    // MARK: - Listening (hands-free keyword stage, mic open but no STT buffering)

    /// Start the audio engine for keyword detection only (no PCM buffering). False when the
    /// microphone is not open.
    func startListening() -> Bool {
        dispatchPrecondition(condition: .onQueue(.main))
        guard state == .idle || state == .listening else { return false }
        bufferingForSTT = false
        guard openMicrophone() else { return false }
        state = .listening
        return true
    }

    /// Transition from listening to active STT recording (start buffering PCM). False when the
    /// microphone is not open.
    func startBuffering() -> Bool {
        dispatchPrecondition(condition: .onQueue(.main))
        guard state == .listening || state == .idle, openMicrophone() else { return false }
        bufferingForSTT = true
        silenceFired = false
        silenceStart = nil
        bufferLock.lock()
        pcmBuffers = []
        bufferLock.unlock()
        state = .recording
        return true
    }

    /// Flush current PCM buffers as normalized Float32 (16 kHz mono) and continue
    /// recording (hands-free). In-process equivalent of `flushAndContinue()` for the
    /// native STT path — feeds the model directly without a WAV round-trip.
    func flushAndContinueFloat() -> [Float]? {
        dispatchPrecondition(condition: .onQueue(.main))
        bufferLock.lock()
        let snapshot = pcmBuffers
        pcmBuffers = []
        bufferLock.unlock()
        bufferingForSTT = false
        silenceFired = false
        silenceStart = nil
        // The recording's bars go with it, as in the other modes, where the microphone closes. Left, they
        // went along the row for up to a second more, and again in the listening row's slower bars.
        wave = WaveLevels()
        state = .uploading
        return Self.mergeToFloat(from: snapshot)
    }

    /// Return to listening state after transcription completes (hands-free). Opens the
    /// microphone when it is closed; false when that fails.
    func resumeListening() -> Bool {
        dispatchPrecondition(condition: .onQueue(.main))
        bufferingForSTT = false
        silenceFired = false
        silenceStart = nil
        guard openMicrophone() else { return false }
        state = .listening
        return true
    }

    // MARK: - Ambient Noise Calibration

    /// Calibrate ambient noise floor by sampling RMS for a short duration.
    /// Includes a warmup delay so the engine's audio tap has time to deliver real samples (Mi-7).
    func calibrateAmbient(warmup: TimeInterval = 0.3, duration: TimeInterval = 0.5, completion: @escaping () -> Void) {
        dispatchPrecondition(condition: .onQueue(.main))

        // Wait for engine warmup before sampling (Mi-7: first samples may be 0.0)
        DispatchQueue.main.asyncAfter(deadline: .now() + warmup) { [weak self] in
            guard let self else { return }
            var samples: [Float] = []
            let startTime = Date()

            let timer = Timer.scheduledTimer(withTimeInterval: 0.05, repeats: true) { [weak self] t in
                guard let self else { t.invalidate(); return }
                samples.append(self.safeRawRMS)
                if Date().timeIntervalSince(startTime) >= duration {
                    t.invalidate()
                    // Filter out zero samples from engine startup
                    let nonZero = samples.filter { $0 > 0 }
                    let avg = nonZero.isEmpty ? Float(0.01) : nonZero.reduce(0, +) / Float(nonZero.count)
                    self.ambientNoiseFloor = max(avg, 0.005)
                    // Ambient calibration logged via os_log in DictationManager
                    completion()
                }
            }
            RunLoop.main.add(timer, forMode: .common)
        }
    }

    // MARK: - Recording (must be called from main thread)

    /// False when the microphone is not open.
    func startRecording() -> Bool {
        dispatchPrecondition(condition: .onQueue(.main))
        guard state == .idle else { return false }
        bufferLock.lock()
        pcmBuffers = []
        bufferLock.unlock()
        bufferingForSTT = true
        guard openMicrophone() else { return false }
        state = .recording
        return true
    }

    /// Opens the microphone unless it is open or about to be opened again (`recoveryTry`). On
    /// failure `engineError` says why, and the recorder is idle.
    private func openMicrophone() -> Bool {
        // The user may have allowed it a moment ago, in System Settings, and be back in a terminal.
        // Through 2.2.1 the recording was refused, without a word, until a window of the app came to
        // the front. Reading costs about 2 ms, much less than opening the microphone.
        if engine == nil { refreshPermission() }
        guard micPermission else { return notOpened(MicrophoneInput.notAllowed) }
        guard engine == nil, recoveryTry == nil else { return true }
        if let problem = openEngine() { return notOpened(problem) }
        if engineError != nil { engineError = nil }  // clear any stale failure from a previous attempt (review)
        return true
    }

    private func notOpened(_ problem: String) -> Bool {
        cleanup()
        engineError = problem
        return false
    }

    /// Opens an engine with a tap on the current input. Returns what is wrong, or nil. Leaves
    /// what was recorded alone.
    private func openEngine() -> String? {
        let engine = AVAudioEngine()
        let inputNode = engine.inputNode

        // installTap raises an Objective-C exception, which Swift cannot catch, when there is no
        // input or when the tap's sample rate is not the input's.
        let input = inputNode.inputFormat(forBus: 0)
        guard MicrophoneInput.isConnected(channels: input.channelCount, sampleRate: input.sampleRate) else {
            os_log(.default, log: audioLog, "No input device")
            return MicrophoneInput.notConnected
        }
        let output = inputNode.outputFormat(forBus: 0)
        let hwFormat = output.sampleRate == input.sampleRate ? output
            : AVAudioFormat(standardFormatWithSampleRate: input.sampleRate, channels: input.channelCount) ?? input

        guard let conv = AVAudioConverter(from: hwFormat, to: targetFormat) else {
            os_log(.error, log: audioLog, "AVAudioConverter init failed (hwFormat=%{public}@)", "\(hwFormat)")
            return "Could not configure microphone input: unsupported audio format"
        }
        // The first channel, which `measure` reads too. By itself the converter takes none of an input with
        // three or more (an audio interface, an aggregate device), and gives zeros without an error.
        conv.channelMap = [0]
        self.engine = engine
        openInput = (Self.defaultInputDevice(), input)
        bufferRate = BufferRate()
        bufferLock.lock()
        converter = conv
        bufferLock.unlock()

        let sampleRate = hwFormat.sampleRate
        var cutter = WaveCutter(sampleRate: sampleRate)   // this tap's own, on its thread only
        let bufferSize: AVAudioFrameCount = 512
        inputNode.installTap(onBus: 0, bufferSize: bufferSize, format: hwFormat) { [weak self] buffer, _ in
            guard let self else { return }

            // Feed raw audio to keyword detector (any thread safe)
            self.onRawAudioBuffer?(buffer)

            let blocks = self.measure(buffer, with: &cutter)
            let frames = Int(buffer.frameLength)
            // Skipped unless something is actually displaying the bands — the default
            // `.wave` overlay style reads `wave`, not these. See `SpectrumGate`.
            let bands = SpectrumGate.isEnabled ? self.spectrumBands(buffer: buffer) : nil
            DispatchQueue.main.async {
                // Drop stale publishes: a tap callback can enqueue this block just
                // before stopRecording() (also on main) removes the tap and clears
                // the published state — landing after the clear and freezing a
                // leftover spectrum frame on the overlay. stopRecording nils the
                // engine before clearing, so a nil engine marks this block stale.
                guard self.engine != nil else { return }
                let now = ProcessInfo.processInfo.systemUptime
                self.wave.append(blocks, at: now)
                if let line = self.bufferRate.line(frames: frames, sampleRate: sampleRate, at: now) {
                    DebugLog.log(line)
                }
                if let bands { self.spectrumBands = bands }

                // Silence detection for hands-free mode
                if self.silenceDetectionEnabled {
                    self.updateSilenceState()
                }
            }

            // Only buffer PCM when actively recording for STT
            guard self.bufferingForSTT else { return }
            if let converted = self.convert(buffer: buffer, with: conv) {
                self.bufferLock.lock()
                self.pcmBuffers.append(converted)
                self.bufferLock.unlock()
            }
        }

        // The engine must not be released inside this handler (AVAudioEngine.h), hence the hop.
        engineObserver = NotificationCenter.default.addObserver(
            forName: .AVAudioEngineConfigurationChange, object: engine, queue: nil
        ) { [weak self, weak engine] _ in
            DispatchQueue.main.async {
                guard let self, let engine, engine === self.engine else { return }
                self.engineChanged(engine)
            }
        }

        do {
            try engine.start()
            return nil
        } catch {
            os_log(.error, log: audioLog, "AVAudioEngine start failed: %{public}@", error.localizedDescription)
            closeEngine()
            return "Microphone failed to start. Check the input device and the Microphone permission."
        }
    }

    /// Closes the microphone. Leaves `state` and what was recorded alone.
    private func closeEngine() {
        if let engineObserver { NotificationCenter.default.removeObserver(engineObserver) }
        engineObserver = nil
        engine?.inputNode.removeTap(onBus: 0)
        engine?.stop()
        engine = nil
        openInput = nil
        bufferLock.lock()
        converter = nil
        rawRMS = 0
        bufferLock.unlock()
        // Clear the analyzer frame too: a leftover non-zero frame keeps the spectrum canvas
        // *unpaused* — its TimelineView only pauses on all-zero bands — redrawing a frozen bar
        // at 30 fps until the next dictation.
        wave = WaveLevels()
        spectrumBands = []
    }

    // MARK: - Input Changes

    private static let defaultInputAddress = AudioObjectPropertyAddress(
        mSelector: kAudioHardwarePropertyDefaultInputDevice,
        mScope: kAudioObjectPropertyScopeGlobal, mElement: kAudioObjectPropertyElementMain)

    /// `kAudioObjectUnknown` when no microphone is connected.
    private static func defaultInputDevice() -> AudioDeviceID {
        var address = defaultInputAddress
        var device = AudioDeviceID(kAudioObjectUnknown)
        var size = UInt32(MemoryLayout<AudioDeviceID>.size)
        AudioObjectGetPropertyData(AudioObjectID(kAudioObjectSystemObject), &address, 0, nil, &size, &device)
        return device
    }

    /// Watch for what an engine does not report: another default input, and waking up.
    private func watchInput() {
        var address = Self.defaultInputAddress
        let status = AudioObjectAddPropertyListenerBlock(
            AudioObjectID(kAudioObjectSystemObject), &address, .main) { [weak self] _, _ in
            guard let self else { return }
            if let openInput = self.openInput, openInput.device == Self.defaultInputDevice() { return }
            self.inputChanged()
        }
        if status != noErr {
            os_log(.error, log: audioLog, "Cannot watch the default input device (%d)", status)
        }
        NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didWakeNotification, object: nil, queue: .main) { [weak self] _ in self?.inputChanged() }
    }

    /// The engine stops by itself when the input's channel count or sample rate changes. One that
    /// runs on with the same input reports something else, and opening it again for that would
    /// cut every recording.
    private func engineChanged(_ engine: AVAudioEngine) {
        if engine.isRunning, engine.inputNode.inputFormat(forBus: 0) == openInput?.format { return }
        inputChanged()
    }

    /// The input changed or the Mac woke up: the open engine has stopped, or still belongs to the
    /// old microphone.
    private func inputChanged() {
        dispatchPrecondition(condition: .onQueue(.main))
        guard recoveryTry == nil else { return }
        if engine == nil { onInputChange?(.available) } else { reopenMicrophone(after: nil) }
    }

    /// Open the current input in place of the old one, keeping what was recorded. `problem` is
    /// what the last try failed on.
    private func reopenMicrophone(after problem: String?) {
        guard let wait = recovery.nextTry(at: ProcessInfo.processInfo.systemUptime) else {
            closeEngine()
            let problem = problem ?? "The microphone keeps changing."
            os_log(.error, log: audioLog, "Microphone lost: %{public}@", problem)
            engineError = problem
            if state == .listening { state = .idle }
            onInputChange?(.lost)
            return
        }
        let work = DispatchWorkItem { [weak self] in
            guard let self else { return }
            self.recoveryTry = nil
            self.closeEngine()
            if let problem = self.openEngine() {
                self.reopenMicrophone(after: problem)
            } else {
                os_log(.default, log: audioLog, "Microphone opened again after a change")
                self.silenceStart = nil
                self.onInputChange?(.replaced)
            }
        }
        recoveryTry = work
        DispatchQueue.main.asyncAfter(deadline: .now() + wait, execute: work)
    }

    private func cancelRecovery() {
        recoveryTry?.cancel()
        recoveryTry = nil
    }

    /// Stop recording and set state to uploading. Must be called from main thread.
    /// Returns immediately — call `exportWAV()` on a background thread to get the data.
    func stopRecording() {
        dispatchPrecondition(condition: .onQueue(.main))
        guard state == .recording else { return }
        state = .uploading
        cancelRecovery()
        closeEngine()
    }

    /// Merge accumulated PCM buffers into normalized Float32 samples (16 kHz mono).
    /// Snapshots under lock, then converts outside to avoid blocking the audio tap.
    /// Safe to call from any thread.
    func exportPCMFloat() -> [Float]? {
        bufferLock.lock()
        let snapshot = pcmBuffers
        pcmBuffers = []
        bufferLock.unlock()
        return Self.mergeToFloat(from: snapshot)
    }

    func reset() {
        dispatchPrecondition(condition: .onQueue(.main))
        spectrumBands = []
        state = .idle
    }

    private func cleanup() {
        dispatchPrecondition(condition: .onQueue(.main))
        cancelRecovery()
        closeEngine()
        bufferLock.lock()
        pcmBuffers = []
        bufferLock.unlock()
        state = .idle
    }

    // MARK: - Silence Detection

    /// Called on main thread from audio tap. Tracks silence duration and fires callback.
    /// Uses raw (unscaled) RMS for consistent threshold behavior across microphones (#1).
    /// Publishes only what changed: this runs for every buffer, and each publish redraws the wave.
    private func updateSilenceState() {
        dispatchPrecondition(condition: .onQueue(.main))
        let threshold = ambientNoiseFloor * speechThresholdMultiplier
        // Use thread-safe accessor — rawRMS is written on CoreAudio tap thread (C-1 / M-4)
        let nowSilent = safeRawRMS < threshold

        if isSilent != nowSilent { isSilent = nowSilent }

        if nowSilent {
            if silenceStart == nil {
                silenceStart = Date()
            }
            // Only fire silence timeout during active recording (not listening stage)
            if !silenceFired, bufferingForSTT,
               let start = silenceStart,
               Date().timeIntervalSince(start) >= silenceThresholdSeconds {
                silenceFired = true
                onSilenceTimeout?()
            }
        } else {
            // Speech detected — reset silence timer
            if silenceStart != nil { silenceStart = nil }
            silenceFired = false
        }
    }

    /// Stop the audio engine entirely (used when exiting hands-free or app termination).
    func stopEngine() {
        dispatchPrecondition(condition: .onQueue(.main))
        cleanup()
    }

    // MARK: - Audio Processing

    /// Raw RMS (unscaled). Protected by `bufferLock` — written on CoreAudio tap thread,
    /// read on main thread. Use `safeRawRMS` for all cross-thread reads (C-1).
    private var rawRMS: Float = 0

    /// Thread-safe read of `rawRMS` under `bufferLock` (C-1 / M-4).
    var safeRawRMS: Float {
        bufferLock.lock()
        defer { bufferLock.unlock() }
        return rawRMS
    }

    /// The loudness of `buffer`'s first channel: of all of it for `rawRMS`, and cut into the
    /// blocks the wave draws.
    private func measure(_ buffer: AVAudioPCMBuffer, with cutter: inout WaveCutter) -> WaveBlocks {
        let count = Int(buffer.frameLength)
        guard let channelData = buffer.floatChannelData, count > 0 else { return WaveBlocks() }
        let blocks = cutter.cut(UnsafeBufferPointer(start: channelData[0], count: count))
        // Protect write: called from CoreAudio tap thread (C-1)
        bufferLock.lock()
        rawRMS = blocks.rms
        bufferLock.unlock()
        return blocks
    }

    /// Reduce `buffer`'s channel-0 samples to `SpectrumBands.bandCount` normalized band
    /// energies for the overlay's segmented spectrum display.
    private func spectrumBands(buffer: AVAudioPCMBuffer) -> [Float] {
        guard let channelData = buffer.floatChannelData else {
            return [Float](repeating: 0, count: SpectrumBands.bandCount)
        }
        let count = Int(buffer.frameLength)
        guard count > 0 else { return [Float](repeating: 0, count: SpectrumBands.bandCount) }
        let samples = Array(UnsafeBufferPointer(start: channelData[0], count: count))
        return SpectrumBands.bands(samples: samples, sampleRate: Float(buffer.format.sampleRate), gainDb: 20) // raw mic runs well below synthesized playback loudness
    }

    /// `conv` is the converter of the tap that delivered `buffer`. A late buffer from a closed
    /// microphone has another format than the current one, and is dropped.
    private func convert(buffer: AVAudioPCMBuffer, with conv: AVAudioConverter) -> AVAudioPCMBuffer? {
        bufferLock.lock()
        let isCurrent = converter === conv
        bufferLock.unlock()
        guard isCurrent else { return nil }
        // Guard against partial buffers from Bluetooth route changes (#2)
        guard buffer.frameLength >= 16 else { return nil }
        let ratio = targetSampleRate / buffer.format.sampleRate
        let outputFrames = max(1, AVAudioFrameCount(Double(buffer.frameLength) * ratio)) + 32

        guard let outputBuffer = AVAudioPCMBuffer(pcmFormat: targetFormat, frameCapacity: outputFrames) else {
            return nil
        }

        var error: NSError?
        var consumed = false
        conv.convert(to: outputBuffer, error: &error) { _, status in
            if consumed {
                status.pointee = .noDataNow
                return nil
            }
            consumed = true
            status.pointee = .haveData
            return buffer
        }

        if error != nil {
            return nil
        }
        return outputBuffer.frameLength > 0 ? outputBuffer : nil
    }

    // MARK: - PCM Export

    /// Concatenate Int16 PCM buffers and normalize to Float32 in [-1, 1) via the
    /// unit-tested `PCMConversion`. Returns nil if there are no samples.
    private static func mergeToFloat(from buffers: [AVAudioPCMBuffer]) -> [Float]? {
        guard !buffers.isEmpty else { return nil }
        var int16s: [Int16] = []
        int16s.reserveCapacity(buffers.reduce(0) { $0 + Int($1.frameLength) })
        for buffer in buffers {
            guard let data = buffer.int16ChannelData else { continue }
            let count = Int(buffer.frameLength)
            guard count > 0 else { continue }
            int16s.append(contentsOf: UnsafeBufferPointer(start: data[0], count: count))
        }
        guard !int16s.isEmpty else { return nil }
        return PCMConversion.normalizeInt16(int16s)
    }
}
