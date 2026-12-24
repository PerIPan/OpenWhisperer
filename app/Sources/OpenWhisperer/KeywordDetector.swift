import Foundation
import Speech
import AVFoundation
import OpenWhispererKit

/// Never what was heard, only its length and the matched keyword (`DebugLog`).
private func kwLog(_ msg: String) {
    DebugLog.log("[Keyword] \(msg)")
}

/// On-device keyword detection using Apple SFSpeechRecognizer, on-device only.
/// Used in hands-free mode to detect "initiate" (start recording) and "hold on" (barge-in).
///
/// Audio never leaves the Mac: every session sets `requiresOnDeviceRecognition`, and because
/// Apple honours that only while `supportsOnDeviceRecognition` is true, `start()` re-checks it
/// every time and refuses to run without it (`HandsFreeReadiness`). There is no server
/// fallback — through 2.0.9 there was, and it could send the microphone, spoken replies
/// included, to Apple. The decisions live in `HandsFreeKeywords` (Kit, unit-tested).
class KeywordDetector: ObservableObject {
    enum DetectedKeyword {
        case initiate
        case holdOn
    }

    @Published var isRunning = false
    @Published var permissionGranted = SFSpeechRecognizer.authorizationStatus() == .authorized
    /// If start() is called before permission arrives, retry when permission is granted.
    private var pendingStart = false

    /// Called on main thread when a keyword is detected.
    var onKeywordDetected: ((DetectedKeyword) -> Void)?

    /// Called on main thread when the detector cannot listen on-device. It has stopped and
    /// will not restart by itself; `DictationManager` shows why and turns hands-free off.
    var onBlocked: ((HandsFreeBlock) -> Void)?

    /// Asked on the main thread for each new transcript: may the start word start a recording
    /// now? Gets the moment the current session began listening, on `HandsFreeGate.now`'s
    /// clock (see `HandsFreeGate.startWordAllowed`). Nil = always. The stop phrase is never gated.
    var startWordAllowed: ((_ sessionStartedAt: TimeInterval) -> Bool)?

    /// Configurable trigger word for starting recording (default: "initiate")
    var triggerWord: String = HandsFreeKeywords.defaultStartWord

    /// Always en-US — trigger words ("initiate", "hold on") are English regardless of the
    /// user's Whisper STT language setting.
    private static let locale = Locale(identifier: "en-US")

    private var recognizer: SFSpeechRecognizer?
    /// Protects `recognitionRequest` which is written on main thread and read on
    /// CoreAudio tap thread via `appendAudioBuffer` (C-2 / H-6).
    private let requestLock = NSLock()
    private var recognitionRequest: SFSpeechAudioBufferRecognitionRequest?
    /// Audio buffers fed to the current session (under `requestLock`), for the failure log.
    private var sessionBuffers = 0
    private var recognitionTask: SFSpeechRecognitionTask?
    private var lastProcessedText = ""
    /// Proactive session recycling timer (Apple ~60s limit) (#10)
    private var recycleTimer: Timer?
    /// A start scheduled by `restart()` or by a retry; `stop()` cancels it, so a mode change
    /// inside the delay can never start a session outside hands-free.
    private var scheduledStart: DispatchWorkItem?

    /// Bumped by every `start()`. A callback carries the value its session started with and
    /// is dropped when it no longer matches: a cancelled session's late result must never be
    /// judged as the current one's (it may hold a reply's "initiate").
    private var sessionGeneration = 0
    /// When the current session began listening, on `HandsFreeGate.now` (monotonic; main
    /// thread only). 0 before the first session.
    private(set) var sessionStartedAt: TimeInterval = 0
    /// True once the current session produced any transcript.
    private var sessionHeardSpeech = false
    /// Sessions that failed right after starting, in a row.
    private var failures = KeywordSessionFailures()
    /// Starts refused because the recognizer said it was unavailable, in a row.
    private var startRetry = KeywordStartRetry()
    /// Log an ignored start word once per session, not on every partial result.
    private var loggedIgnoredStartWord = false

    init() {
        recognizer = SFSpeechRecognizer(locale: Self.locale)
    }

    // MARK: - Permission

    /// Read the permission again. Never asks for it.
    func checkPermission() {
        permissionRead(SFSpeechRecognizer.authorizationStatus())
    }

    /// Ask for the permission unless macOS has already asked. For switching Hands-Free on only:
    /// no other mode needs it.
    func requestPermission() {
        guard SFSpeechRecognizer.authorizationStatus() == .notDetermined else {
            checkPermission()
            return
        }
        SFSpeechRecognizer.requestAuthorization { [weak self] status in
            DispatchQueue.main.async { self?.permissionRead(status) }
        }
    }

    private func permissionRead(_ status: SFSpeechRecognizerAuthorizationStatus) {
        dispatchPrecondition(condition: .onQueue(.main))
        let granted = status == .authorized
        if granted != permissionGranted {
            permissionGranted = granted
            kwLog("Permission status: \(status.rawValue) (authorized=\(granted))")
        }
        if granted && pendingStart {
            kwLog("Permission arrived — executing deferred start()")
            pendingStart = false
            start()
        }
    }

    // MARK: - On-device readiness

    /// Re-reads whether Apple's recognizer can run on this Mac without the network.
    private func readiness() -> HandsFreeReadiness {
        if recognizer?.supportsOnDeviceRecognition != true {
            // The instance may predate the model's download; a fresh one reads the current state.
            recognizer = SFSpeechRecognizer(locale: Self.locale)
        }
        return HandsFreeReadiness.evaluate(
            permissionGranted: permissionGranted,
            recognizerExists: recognizer != nil,
            supportsOnDevice: recognizer?.supportsOnDeviceRecognition ?? false,
            recognizerAvailable: recognizer?.isAvailable ?? false)
    }

    /// The block hands-free must show before opening the microphone, if any. Nil while the
    /// permission is still unknown: `start()` checks again once it arrives.
    func onDeviceBlock() -> HandsFreeBlock? {
        dispatchPrecondition(condition: .onQueue(.main))
        return readiness().block
    }

    /// Forget earlier failed sessions — a new hands-free activation gets a fresh count.
    func resetFailures() {
        failures.reset()
        startRetry.reset()
    }

    // MARK: - Start/Stop

    /// Start listening for keywords. Feed audio buffers via `appendAudioBuffer(_:)`.
    func start() {
        dispatchPrecondition(condition: .onQueue(.main))
        guard permissionGranted else {
            kwLog("start() deferred — waiting for permission callback")
            pendingStart = true
            return
        }
        guard !isRunning else {
            kwLog("start() skipped — already running")
            return
        }
        switch readiness() {
        case .ready:
            break
        case .needsOnDeviceModel:
            // Never a server fallback: Apple would ignore requiresOnDeviceRecognition here.
            kwLog("start() BLOCKED — no on-device speech model for en-US; not using Apple's servers")
            onBlocked?(.onDeviceModelMissing)
            return
        case .needsPermission, .recognizerUnavailable:
            // Nothing else would retry: hands-free would read "Listening…" with nothing listening.
            if let delay = startRetry.refused() {
                kwLog("start() — recognizer unavailable; trying again in \(Int(delay)) s (\(startRetry.consecutive)/\(KeywordStartRetry.limit))")
                scheduleStart(after: delay)
            } else {
                kwLog("Recognizer unavailable \(KeywordStartRetry.limit) times in a row — hands-free stops")
                onBlocked?(.onDeviceRecognitionFailing)
            }
            return
        }
        guard let recognizer else { return }
        startRetry.started()
        scheduledStart?.cancel()
        scheduledStart = nil

        let request = SFSpeechAudioBufferRecognitionRequest()
        request.shouldReportPartialResults = true
        // Audio stays on this Mac. Honoured only while supportsOnDeviceRecognition is true,
        // which readiness() has just checked.
        request.requiresOnDeviceRecognition = true
        if #available(macOS 15.0, *) {
            request.addsPunctuation = false
        }

        // Protect write: appendAudioBuffer reads recognitionRequest on CoreAudio thread (C-2 / H-6)
        requestLock.lock()
        recognitionRequest = request
        sessionBuffers = 0
        requestLock.unlock()
        lastProcessedText = ""
        sessionGeneration += 1
        let generation = sessionGeneration
        sessionStartedAt = HandsFreeGate.now
        sessionHeardSpeech = false
        loggedIgnoredStartWord = false

        recognitionTask = recognizer.recognitionTask(with: request) { [weak self] result, error in
            guard let self else { return }

            // SFSpeech callback runs on arbitrary thread — dispatch all state access to main (C-4)
            DispatchQueue.main.async {
                // Guard against firing after stop() (Mi-6), and against a replaced session.
                guard self.isRunning, generation == self.sessionGeneration else { return }

                if let result {
                    self.sessionHeardSpeech = true
                    self.failures.reset()
                    let text = result.bestTranscription.formattedString.lowercased()
                    // Strip punctuation before matching (#11-minor)
                    let cleaned = HandsFreeKeywords.normalize(text)
                    // Always check full text — incremental dropFirst can split keywords
                    // across partial results (e.g. "in" + "itiate" never matches "initiate")
                    if cleaned != self.lastProcessedText {
                        self.lastProcessedText = cleaned
                        self.checkForKeywords(in: cleaned)
                    }
                }

                if let error {
                    guard self.isRunning, generation == self.sessionGeneration else { return }
                    let nsError = error as NSError
                    let ranFor = HandsFreeGate.now - self.sessionStartedAt
                    self.requestLock.lock()
                    let buffers = self.sessionBuffers
                    self.requestLock.unlock()
                    // Domain, code, time and audio fed: what the 5-in-a-row rule needs checked
                    // on real hardware (it counts every quick error, whatever its code).
                    kwLog(String(format: "Error: %@ code=%ld after %.2f s, %ld audio buffers, heard %@ — %@",
                                 nsError.domain, nsError.code, ranFor, buffers,
                                 self.sessionHeardSpeech ? "speech" : "nothing", error.localizedDescription))
                    if self.failures.sessionFailed(after: ranFor, heardSpeech: self.sessionHeardSpeech) {
                        kwLog("On-device recognition failed \(KeywordSessionFailures.limit) times in a row right after starting — hands-free stops")
                        self.stop()
                        self.onBlocked?(.onDeviceRecognitionFailing)
                        return
                    }
                    self.restart()
                    return
                }

                // A session can also end without an error, on a final result. Nothing else
                // would start the next one before the 45 s recycle, so detection would be deaf.
                if result?.isFinal == true, self.isRunning, generation == self.sessionGeneration {
                    kwLog("Session ended on a final result — starting a new one")
                    self.restart()
                }
            }
        }

        isRunning = true
        kwLog("Started listening on-device (triggerWord=\(triggerWord))")

        // Proactive session recycling every 45s to avoid Apple's ~60s limit (#10)
        // Use .common RunLoop mode so timer fires even when menubar popover is open (L-6)
        recycleTimer?.invalidate()
        let timer = Timer(timeInterval: 45, repeats: false) { [weak self] _ in
            DispatchQueue.main.async {
                guard let self, self.isRunning else { return }
                kwLog("Proactive session recycle (45s)")
                self.restart()
            }
        }
        RunLoop.main.add(timer, forMode: .common)
        recycleTimer = timer
    }

    /// Stop keyword detection.
    func stop() {
        dispatchPrecondition(condition: .onQueue(.main))
        recycleTimer?.invalidate()
        recycleTimer = nil
        scheduledStart?.cancel()
        scheduledStart = nil
        recognitionTask?.cancel()
        recognitionTask = nil
        // Protect write: appendAudioBuffer reads recognitionRequest on CoreAudio thread (C-2 / H-6)
        requestLock.lock()
        recognitionRequest?.endAudio()
        recognitionRequest = nil
        requestLock.unlock()
        isRunning = false
        // Clear any deferred start so a late permission callback can't auto-restart
        // detection after the user explicitly stopped hands-free (QW.1).
        pendingStart = false
        kwLog("Stopped, \(lastProcessedText.count) characters heard")
        lastProcessedText = ""
    }

    /// Replace the running session when it began before `time`: its transcript may hold a
    /// reply's words, so it would never accept the start word (`startWordAllowed`).
    func replaceSession(ifStartedBefore time: TimeInterval) {
        dispatchPrecondition(condition: .onQueue(.main))
        guard isRunning, sessionStartedAt < time else { return }
        kwLog("New session — the current one heard the last reply")
        restart()
    }

    /// Restart recognition (e.g. after timeout or error).
    private func restart() {
        stop()
        // Brief delay before restarting to avoid rapid cycling
        scheduleStart(after: 0.3)
    }

    /// Start again after `delay`, unless `stop()` is called first.
    private func scheduleStart(after delay: TimeInterval) {
        scheduledStart?.cancel()
        let work = DispatchWorkItem { [weak self] in
            guard let self else { return }
            self.scheduledStart = nil
            self.start()
        }
        scheduledStart = work
        DispatchQueue.main.asyncAfter(deadline: .now() + delay, execute: work)
    }

    // MARK: - Audio Feed

    /// Feed an audio buffer from the shared AVAudioEngine tap.
    /// Call from any thread — guards recognitionRequest read under requestLock (C-2 / H-6).
    func appendAudioBuffer(_ buffer: AVAudioPCMBuffer) {
        requestLock.lock()
        let request = recognitionRequest
        if request != nil { sessionBuffers += 1 }
        requestLock.unlock()
        request?.append(buffer)
    }

    // MARK: - Keyword Matching

    private func checkForKeywords(in text: String) {
        // text is already normalized by the caller. Whole-word matching avoids false
        // positives on "initiating", "reinitiate" (#9).
        let allowed = startWordAllowed?(sessionStartedAt) ?? true
        switch HandsFreeKeywords.detect(in: text, startWord: triggerWord, startWordAllowed: allowed) {
        case .start:
            kwLog("Detected trigger: '\(triggerWord)'")
            onKeywordDetected?(.initiate)
            // Don't restart here — DictationManager controls lifecycle after trigger (#5)
        case .stop:
            kwLog("Detected barge-in: 'hold on'")
            onKeywordDetected?(.holdOn)
            // Stopped by the callback when a recording began: a new session would listen to it.
            if isRunning { restart() }
        case nil:
            if !allowed, !loggedIgnoredStartWord, HandsFreeKeywords.containsWholeWord(text, triggerWord) {
                loggedIgnoredStartWord = true
                kwLog("Ignored '\(triggerWord)' — a reply is playing or just ended")
            }
        }
    }
}
