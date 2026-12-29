import Foundation
import AppKit
import Combine
import os
import os.log
import OpenWhispererKit

private let dictLog = OSLog(subsystem: "com.openwhisperer.app", category: "dictation")

/// Orchestrates the record → upload → type cycle for all interaction modes.
/// Feeds audio to the in-process STT model and types the result into the focused app.
class DictationManager: ObservableObject {
    let recorder: AudioRecorder
    let keywordDetector = KeywordDetector()
    /// In-process WhisperKit STT (CoreML/ANE). Restored 2026-07-30, replacing Parakeet
    /// 2026-07-13 — see the engine-configurability spec's migration addendum.
    let whisper = SpeechTranscriber()
    /// In-process TTS playback (Phase 3). Injected by `AppDelegate` from `ServerManager`; used by
    /// `killTTS()` for instant barge-in. Optional so headless/test paths without a server still run.
    var ttsController: TTSPlaybackController?

    @Published var lastTranscription: String = ""
    @Published var error: String?
    /// What went wrong with the last dictation: not transcribed, not typed, or typed but not sent
    /// (`DeliveryRefusal`, Kit), for the overlay. Cleared after `DeliveryRefusal.overlaySeconds`, by the next
    /// delivery, and when the next recording starts, so the line never covers a live
    /// recording or stands in for Hands-Free's "Listening…" for long.
    @Published var deliveryRefusal: String?
    private var deliveryRefusalClear: DispatchWorkItem?
    /// Mirrors recorder.state as a direct @Published so SwiftUI views reliably update.
    @Published var recorderState: AudioRecorder.State = .idle
    /// Current interaction mode
    @Published var interactionMode: InteractionMode = .holdToTalk {
        didSet {
            if interactionMode != oldValue {
                handleModeChange(from: oldValue, to: interactionMode)
                TranscriptionOverlay.shared.interactionMode = interactionMode
            }
        }
    }
    /// The user picked `mode`, in Settings or in first-run setup. The lists read `interactionMode`
    /// itself: with a copy of its own, each went on showing the old mode after a pick in the other.
    func choose(_ mode: InteractionMode) {
        guard mode != interactionMode else { return }
        mode.save()
        interactionMode = mode
    }
    /// Whether TTS is currently playing (tracked via lock file)
    @Published var ttsPlaying = false
    /// Whether hands-free is calibrating ambient noise
    @Published var isCalibrating = false
    /// Why hands-free is off although it is the chosen mode — Apple's on-device speech model
    /// is missing or failing, and there is no server fallback. Nil while hands-free runs, and
    /// in the other modes. Shown by Settings → Dictation, the overlay and the menubar icon.
    @Published private(set) var handsFreeBlock: HandsFreeBlock?
    /// Non-nil while the speech model is downloading/loading, or holding a failure
    /// message: the words of the menu's first line, of the overlay and of Settings.
    @Published var sttStatus: String?
    /// True once the STT model is loaded and ready to transcribe.
    @Published var sttModelReady = false
    /// True when the speech-model load failed (offers a Retry in the UI).
    @Published var sttFailed = false {
        didSet { if !sttFailed { lostWithModel = false } }
    }
    /// A dictation waited for the speech model that failed to load, and is lost with it.
    private var lostWithModel = false
    /// "Translate to English" — mirrors the `stt_translate` flag file. Published (rather than
    /// each surface holding its own `@State`) so the menubar toggle and Settings → Advanced
    /// cannot disagree about it. Set it through `setTranslate(_:)`, never directly: it selects
    /// a different speech model.
    @Published private(set) var translateToEnglish =
        FileManager.default.fileExists(atPath: Paths.sttTranslate.path)
    /// The translation model's files, fetched while the normal model goes on working. Meanwhile
    /// `sttStatus` is about them, and the other flags about the normal model.
    @Published private(set) var translationDownload: TranslationDownload = .none
    /// That download. The next one waits for it to end.
    private var translationFetch: Task<Void, Never>?
    /// The model dictation works with, or the one being loaded for it. The normal one also while
    /// "Translate to English" is on and its model is not on this Mac yet.
    var speechModel: STTModelChoice {
        translationDownload == .none ? SpeechTranscriber.activeChoice : .fast
    }
    /// "Mute Spoken Replies" — mirrors the `tts_muted` flag file, for the same reason as
    /// `translateToEnglish`: the menubar toggle and the status icon must agree. Set it through
    /// `setRepliesMuted(_:)`, the flag's only writer.
    @Published private(set) var repliesMuted =
        FileManager.default.fileExists(atPath: Paths.ttsMuted.path)
    /// Last whole percent shown for the first-run model download (dedups UI updates).
    private var lastReportedDownloadPct = -1
    /// True while the reply to a dictation can be spoken: a fresh, unclaimed one is in
    /// `voice_turns`, the voice server runs, and the replies are not set to "Only when I'm needed"
    /// (`VoiceTurns.replyCanBeSpoken`). Drives the speaker in the menu bar and the state line in
    /// Settings. Pre-submit only: once the hook claims the signal nothing tracks the turn, so the
    /// icon goes dark when the reply is still coming.
    @Published private(set) var speakArmed = false
    /// Whether the voice server runs. Set by `AppDelegate`; false in `--serve-tts` and in pictures.
    var voiceServerRuns: () -> Bool = { false }
    private var speakArmedTimer: Timer?
    private static let voiceTurns = VoiceTurns(folder: Paths.voiceTurns)
    /// The dictations that landed in a plausible CLI host (terminal/IDE) — an app where a
    /// hooked Claude Code / Codex prompt could actually claim them — by hash. Only these
    /// light the will-speak indicator.
    private var cliDictations: Set<String> = []

    private var isTyping = false {  // prevent concurrent typeText
        didSet {
            publishDictating()
            if !isTyping { startHandsFree(waitingFor: .dictation) }
        }
    }

    /// Minimum sample count to bother transcribing (~0.1s at 16kHz mono).
    private static let minSampleCount = 1600
    /// Set from a press in Hold-to-Talk until it is known what the press was; the replies are
    /// paused meanwhile. Fires when the hold has outlived a shortcut.
    private var replyPause: DispatchWorkItem?
    /// The last call made to the player (`tellPlayer`).
    private var playerCall: Task<Void, Never>?
    /// Pending word that this hold records nothing (`tellNotRecording`).
    private var notRecording: DispatchWorkItem?
    /// Pending `RecordingCap` stop for the current recording.
    private var recordingCap: DispatchWorkItem?
    /// Why the recording being finished is transcribed but never typed: it is kept in Recent
    /// Dictations. Nil for a dictation the user ended.
    private var untypedReason: DeliveryRefusal?
    /// When the current recording started (uptime).
    private var recordingStarted: TimeInterval = 0
    private var recordingAge: TimeInterval { ProcessInfo.processInfo.systemUptime - recordingStarted }
    /// Set when the microphone went away during the recording: its end is missing.
    private var recordingCutShort = false

    /// The PID of the app that was frontmost when the user pressed the hotkey.
    /// Captured on the main thread at press-time, before any focus shifts.
    private var targetPID: pid_t = 0
    /// The app that was the target when the recording started. Every press of the trigger key
    /// sets `targetPID` again, a shortcut in another app included, so a recording that no key
    /// press ends goes here.
    private var recordingTarget: pid_t = 0
    /// The last "real" (regular, Dock-bearing) app the user activated. Used as the
    /// target when dictation is triggered while ANY menubar-owned UI is frontmost —
    /// our own popover or another menubar utility/agent (all .accessory) — so text
    /// still lands in the app the user was actually working in.
    private var lastRegularAppPID: pid_t = 0
    private var activationObserver: NSObjectProtocol?
    /// The PID of the app the user was in before auto-focus switched away.
    /// Used by "with return" to re-activate the origin app after text insertion.
    private var originPID: pid_t = 0

    private var recorderSink: AnyCancellable?
    private var dictatingSink: AnyCancellable?
    private var refusalClearSink: AnyCancellable?
    private var engineErrorSink: AnyCancellable?
    private var recorderIdleSink: AnyCancellable?
    private var micPermissionSink: AnyCancellable?
    /// Why the microphone could not be opened last time (`AudioRecorder.engineError`).
    private var microphoneProblem: String?
    private var uploadWatchdog: DispatchWorkItem?
    /// True once the STT model finished loading this session (main-thread only):
    /// a recording that starts has nothing left to pre-warm.
    private var sttWarm = false
    /// The checkpoint the published flags describe — the one loaded, or the one currently
    /// being loaded. Set when a load *starts*, not only when it succeeds: a failed or
    /// in-flight swap must not leave this describing the previous model, or
    /// `reloadSTTForChoiceChange()` concludes there is nothing to do and the app sits with
    /// "Translate" on and no model resident.
    ///
    /// `sttWarm` is only ever set true alongside a *successful* load or transcription of
    /// this checkpoint, so "loading X" can still be told from "X is warm".
    private var flagsChoice: STTModelChoice = SpeechTranscriber.activeChoice
    /// Bumped whenever a model load is requested. Each load's completion handler carries the
    /// value it started with and writes nothing if it no longer matches — otherwise a load
    /// the user has already superseded (by flipping Translate again) stamps `sttModelReady`
    /// for a checkpoint that is no longer the one being loaded.
    private var sttLoadGeneration = 0
    /// Whether the current dictation waited longer than `TranscriptionBudget.longWait` for the model.
    private var modelWasSlow = false
    /// Translation is on, and the current dictation is typed as spoken: its model is not here yet.
    private var typedAsSpoken = false
    /// The in-flight transcription. Cancelled on mode switch / timeout; a cancelled
    /// task's result is dropped via the `Task.isCancelled` guard so it can never type
    /// into the wrong app (the T1.2/T1.4 invariant). Note: cancelling does NOT interrupt
    /// the model mid-inference — the guard, not the cancel, preserves correctness.
    private var activeTranscribeTask: Task<Void, Never>?
    /// True while a barge-in recording is active — prevents handleTTSStateChange from resetting to keyword mode
    private var bargedIn = false
    /// What hands-free waits for while it is the mode but cannot listen yet: a dictation made
    /// before the switch, or a microphone that is allowed and connected.
    private enum HandsFreeWait { case dictation, microphone }
    @Published private var handsFreeWait: HandsFreeWait? { didSet { publishDictating() } }
    /// Hands-free is the mode and has no microphone to listen with. Over by itself when one is
    /// connected or allowed (`startHandsFree(waitingFor:)`).
    var handsFreeNeedsMicrophone: Bool { handsFreeWait == .microphone }
    /// The microphone was replaced: the noise level is still the old one's.
    private var handsFreeNeedsCalibration = false
    /// Mirrors `TTSPlaybackState.shared.isPlaying` for barge-in / mic muting. Was a 0.5 s
    /// `tts_playing.lock` poll started only by `activateHandsFree()` until 2026-09-06 —
    /// which left `ttsPlaying` permanently false in the default hold-to-talk mode, so the
    /// Settings → Voice preview button never showed playback.
    private var ttsStateSink: AnyCancellable?
    /// Whether a spoken reply (or voice preview) plays, and when the last one stopped: the
    /// start word stays ignored while one plays and for `HandsFreeKeywords.quietAfterReply`
    /// after. Fed only by `ttsStateSink`'s edges (main thread only).
    private var handsFreeGate = HandsFreeGate()
    /// Replaces the keyword session once the quiet window after a reply closes.
    private var freshKeywordSession: DispatchWorkItem?

    init(recorder: AudioRecorder = AudioRecorder()) {
        self.recorder = recorder
        recorderSink = recorder.$state
            .receive(on: RunLoop.main)
            .sink { [weak self] newState in
                self?.recorderState = newState
            }
        dictatingSink = recorder.$state.sink { [weak self] _ in self?.publishDictating() }
        // The refusal line clears when a recording starts. DispatchQueue.main, not RunLoop.main
        // (see the note below): refuse() runs on the main queue while a menu is tracking, and a
        // `.recording` held back until the menu closes would then clear a newer refusal.
        refusalClearSink = recorder.$state
            .receive(on: DispatchQueue.main)
            .sink { [weak self] newState in
                if newState == .recording { self?.clearDeliveryRefusal() }
            }

        // Playback state is published in-process; the handler still gates itself on
        // hands-free, so subscribing unconditionally changes nothing but the indicators.
        //
        // DispatchQueue.main, NOT RunLoop.main: Combine's RunLoop scheduler delivers in the
        // default run-loop mode only, while the main dispatch queue's source is in
        // kCFRunLoopCommonModes. The timer this replaced was deliberately registered
        // `forMode: .common` "so it fires even when the menubar popover is open" (L-6);
        // RunLoop.main here would silently give that back, deferring the hands-free mic mute
        // and leaving `handleBargeIn`'s `ttsPlaying` guard stale while a menu is tracking.
        ttsStateSink = TTSPlaybackState.shared.$isPlaying
            .receive(on: DispatchQueue.main)
            .sink { [weak self] playing in
                guard let self, playing != self.ttsPlaying else { return }
                self.ttsPlaying = playing
                if playing {
                    self.handsFreeGate.replyStarted()
                } else {
                    self.handsFreeGate.replyStopped(at: HandsFreeGate.now)
                }
                self.handleTTSStateChange(playing: playing)
            }

        // Surface audio-engine failures to the UI instead of failing silently (T2.3)
        engineErrorSink = recorder.$engineError
            .receive(on: DispatchQueue.main)
            .sink { [weak self] problem in self?.showMicrophoneProblem(problem) }
        recorder.onInputChange = { [weak self] change in self?.handleInputChange(change) }

        recorderIdleSink = recorder.$state
            .receive(on: DispatchQueue.main)
            .sink { [weak self] state in if state == .idle { self?.startHandsFree(waitingFor: .dictation) } }
        micPermissionSink = recorder.$micPermission
            .receive(on: DispatchQueue.main)
            .sink { [weak self] granted in if granted { self?.startHandsFree(waitingFor: .microphone) } }

        // Wire keyword detector
        keywordDetector.onKeywordDetected = { [weak self] keyword in
            guard let self else { return }
            switch keyword {
            case .initiate:
                self.handleInitiateKeyword()
            case .holdOn:
                self.handleBargeIn()
            }
        }

        // The start word never starts a recording while a reply plays, nor just after it: the
        // reply itself may say "initiate". The stop phrase is never gated.
        keywordDetector.startWordAllowed = { [weak self] sessionStartedAt in
            guard let self else { return true }
            return self.handsFreeGate.startWordAllowed(sessionStartedAt: sessionStartedAt,
                                                       now: HandsFreeGate.now)
        }
        keywordDetector.onBlocked = { [weak self] block in
            self?.blockHandsFree(block)
        }

        // Wire audio buffer feed from recorder to keyword detector
        recorder.onRawAudioBuffer = { [weak self] buffer in
            self?.keywordDetector.appendAudioBuffer(buffer)
        }

        // Wire silence detection callback
        recorder.onSilenceTimeout = { [weak self] in
            self?.handleSilenceTimeout()
        }

        // Load silence threshold from preferences
        if let saved = try? String(contentsOf: Paths.silenceThreshold, encoding: .utf8),
           let seconds = TimeInterval(saved.trimmingCharacters(in: .whitespacesAndNewlines)) {
            recorder.silenceThresholdSeconds = seconds
        }

        // Seed + continuously track the last regular (non-menubar) app, so dictation
        // triggered while any menubar UI is frontmost still targets the real app.
        if let front = NSWorkspace.shared.frontmostApplication,
           front.activationPolicy == .regular,
           front.bundleIdentifier != Bundle.main.bundleIdentifier {
            lastRegularAppPID = front.processIdentifier
        }
        activationObserver = NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didActivateApplicationNotification,
            object: nil, queue: .main
        ) { [weak self] note in
            guard let self,
                  let app = note.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication,
                  app.activationPolicy == .regular,
                  app.bundleIdentifier != Bundle.main.bundleIdentifier else { return }
            self.lastRegularAppPID = app.processIdentifier
        }
    }

    // MARK: - What `GET /v1/state` says of dictation

    /// `dictationUnderWay`, for the HTTP server's queue. Stays false in `--serve-tts`, which has no
    /// dictation.
    private static let dictating = OSAllocatedUnfairLock(initialState: false)
    static var isDictating: Bool { dictating.withLock { $0 } }

    /// From the start of the recording until the text is typed or dropped. Read from what a
    /// dictation runs on, never switched off by one of its many endings (typed, refused, nothing
    /// heard, a shortcut, failed, timed out, the mode changed): each of them has to make the
    /// recorder and `isTyping` ready for the next dictation, or there would be none.
    private var dictationUnderWay: Bool {
        if isTyping { return true }
        switch recorder.state {
        // Without a microphone hands-free drops what it had, and the recorder may keep its state.
        case .recording, .uploading: return handsFreeWait != .microphone
        case .idle, .listening: return false
        }
    }

    /// The app the newest dictation is typed into (`FocusTarget.naming`), for the HTTP server's queue.
    /// Nil until there was one.
    private static let newestTarget = OSAllocatedUnfairLock<String?>(initialState: nil)
    static var lastTarget: String? { newestTarget.withLock { $0 } }

    /// Called just before the note in `voice_turns` is written, in the same step: a program that
    /// sees the note asks where that dictation went, and must not read the one before it. With no
    /// captured app (0) the keys go to the app in front.
    private static func publishTarget(_ pid: pid_t) {
        dispatchPrecondition(condition: .onQueue(.main))
        let app = pid == 0 ? NSWorkspace.shared.frontmostApplication : NSRunningApplication(processIdentifier: pid)
        let target = FocusTarget.naming(bundleID: app?.bundleIdentifier, name: app?.localizedName)
        newestTarget.withLock { $0 = target }
    }

    /// The newest dictation whose note was written, for the HTTP server's queue. Nil until there was
    /// one, and when the note of the newest could not be written.
    private static let newestDictation = OSAllocatedUnfairLock<StateReport.Dictation?>(initialState: nil)
    static var lastDictation: StateReport.Dictation? { newestDictation.withLock { $0 } }

    /// Called right after the note is written, in the same step, and again when it is known whether the
    /// text is in. A dictation without a note (a bare trigger word, one refused before typing) never
    /// gets here: the one before it stays.
    private static func publishDictation(_ dictation: StateReport.Dictation?) {
        dispatchPrecondition(condition: .onQueue(.main))
        newestDictation.withLock { $0 = dictation }
        StateSignal.post()
    }

    /// Called whenever something `dictationUnderWay` reads changes; the only writer of `dictating`.
    /// Read in the main queue's next turn: `$state` reports before the state is set, and between a
    /// transcription and its typing the recorder is idle for a moment.
    private func publishDictating() {
        DispatchQueue.main.async { [weak self] in
            guard let self else { return }
            let now = self.dictationUnderWay
            Self.dictating.withLock { $0 = now }
            StateSignal.post()
        }
    }

    deinit {
        if let activationObserver {
            NSWorkspace.shared.notificationCenter.removeObserver(activationObserver)
        }
        speakArmedTimer?.invalidate()
    }

    /// Kick off the one-time Whisper model download + load of `speechModel`, so the first
    /// dictation isn't blocked on a multi-minute download. At launch and after a change of
    /// "Translate to English" by way of `reloadSTTForChoiceChange`. Idempotent.
    func prepareSTT() {
        // Ready *and* already on the right checkpoint — nothing to do. The second clause
        // matters after a swap: `sttModelReady` can still be true for the previous model.
        let want = speechModel
        guard !sttModelReady || flagsChoice != want else { return }
        // Set expectations: a first load downloads the checkpoint and then compiles it for
        // the Neural Engine. Without this, a slow load looks "stuck". The size is read from
        // the active checkpoint — the two differ (turbo ~1.5 GB, translating ~948 MB) and a
        // hardcoded figure would be wrong for one of them.
        let size = want.approximateDownloadDescription
        sttStatus = SpeechTranscriber.isModelCached(want)
            ? "Preparing the speech model… the first launch takes longer. Dictation will be ready when it finishes."
            : "Downloading the speech model… one-time, \(size). This can take a few minutes."
        // Claim the target before the load starts, so a failure or a mid-load reversal is
        // distinguishable from "nothing changed".
        flagsChoice = want
        sttWarm = false
        sttLoadGeneration += 1
        let generation = sttLoadGeneration
        Task { [weak self] in
            guard let self else { return }
            // Live percent while the archive downloads (first run only — the handler
            // is never called when the model is cached). Whole-percent granularity
            // keeps main-thread updates cheap.
            let progressHandler: @Sendable (Double) -> Void = { [weak self] fraction in
                let pct = min(100, Int(fraction * 100))
                Task { @MainActor in
                    guard let self, !self.sttModelReady, !self.sttFailed else { return }
                    if pct >= 100 {
                        self.sttStatus = self.loadStatus("Download done. Preparing the speech model…")
                    } else if pct != self.lastReportedDownloadPct {
                        self.lastReportedDownloadPct = pct
                        self.sttStatus = self.loadStatus("Downloading the speech model… \(pct)% of \(size) (one-time).")
                    }
                }
            }
            do {
                await self.whisper.setDownloadProgressHandler(progressHandler)
                _ = try await self.whisper.prepare(want, supersedable: true)
                await MainActor.run {
                    guard generation == self.sttLoadGeneration else { return }  // superseded
                    self.modelIsReady(want)
                }
            } catch {
                let message = Self.sttFailureMessage(for: error)
                await MainActor.run {
                    guard generation == self.sttLoadGeneration else { return }  // superseded
                    guard !self.loadsTranslationModelInstead() else { return }
                    self.sttFailed = true
                    self.sttStatus = self.failureStatus(message)
                    self.error = error.localizedDescription
                }
            }
        }
    }

    /// `model` is loaded. The files of the translation model, which waited for it, come next.
    private func modelIsReady(_ model: STTModelChoice) {
        sttModelReady = true
        sttWarm = true
        flagsChoice = model
        sttFailed = false
        sttStatus = nil
        if translationDownload == .running { fetchTranslationModel() }
    }

    /// The normal model was to work during the other one's download, and did not load. Then the
    /// other one is loaded at once, download included, as if there were no normal model.
    private func loadsTranslationModelInstead() -> Bool {
        guard translationDownload == .running else { return false }
        translationDownload = .none
        lastReportedDownloadPct = -1
        prepareSTT()
        return true
    }

    /// Fetch the translation model's files while the normal model goes on working, and only then
    /// load it in the normal one's place. Through 2.2.1 the normal model was dropped first, and
    /// switching translation off during the download gave dictation back only when all of it, the
    /// preparation included, was over.
    private func fetchTranslationModel() {
        dispatchPrecondition(condition: .onQueue(.main))
        translationDownload = .running
        sttStatus = TranslationModelText.downloading(percent: nil)
        lastReportedDownloadPct = -1
        let earlier = translationFetch
        earlier?.cancel()
        translationFetch = Task { @MainActor [weak self] in
            // Two downloads at once would write into the same unfinished file.
            await earlier?.value
            do {
                try Task.checkCancellation()
                try await SpeechTranscriber.download(.translating) { fraction in
                    let percent = min(100, Int(fraction * 100))
                    Task { @MainActor in
                        guard let self, self.translationDownload == .running,
                              percent != self.lastReportedDownloadPct else { return }
                        self.lastReportedDownloadPct = percent
                        self.sttStatus = TranslationModelText.downloading(percent: percent)
                    }
                }
            } catch {
                guard !Task.isCancelled, let self else { return }   // switched off meanwhile
                DebugLog.log("Translation model not downloaded: \(error)")
                self.translationDownload = .failed
                let message = TranslationModelText.notDownloaded(error)
                self.sttStatus = message
                self.showProblem(message)
                return
            }
            // A dictation under way ends with the model it began with, and only one is in memory.
            while let dictation = self?.activeTranscribeTask, !dictation.isCancelled { await dictation.value }
            guard !Task.isCancelled, let self else { return }
            // In one step on the main thread, so that no dictation asks for the normal model after it.
            self.translationDownload = .none
            self.sttModelReady = false
            self.prepareSTT()
            self.sttStatus = self.loadStatus(TranslationModelText.preparing)
        }
    }

    /// Decide whether the translation model's files come first (`TranslationDownload`), and begin or
    /// stop fetching them. Before any flag is reset: they say whether the normal model works.
    private func planTranslationDownload() {
        let normalFailed = sttFailed && flagsChoice == .fast
        let first = TranslationDownload.comesFirst(
            for: SpeechTranscriber.activeChoice,
            isOnDisk: SpeechTranscriber.isModelCached(.translating),
            normalModelWorks: !normalFailed && (flagsChoice == .fast || SpeechTranscriber.isModelCached(.fast)))
        if translationDownload == .failed, error == sttStatus { error = nil }   // about to be tried again, or not wanted
        guard first else {
            translationFetch?.cancel()
            guard translationDownload != .none else { return }
            translationDownload = .none
            if sttModelReady { sttStatus = nil }
            return
        }
        if sttModelReady, flagsChoice == .fast {
            fetchTranslationModel()
        } else {
            translationDownload = .running   // fetched once the normal model is ready
        }
    }

    /// Settings → Advanced, after a download that broke off.
    func retryTranslationDownload() {
        guard translationDownload == .failed else { return }
        reloadSTTForChoiceChange()
    }

    /// For the pictures of `--render-windows`: show "Translate to English" as switched on, and its
    /// model's download. Nothing is stored, fetched or loaded.
    func stage(translating: Bool, download: TranslationDownload = .none) {
        translateToEnglish = translating
        translationDownload = download
    }

    /// Turn "Translate to English" on or off: persists the flag, then swaps the speech model.
    /// The caller is responsible for getting the user's consent to the download first when the
    /// translating checkpoint isn't on disk yet (see `TranslateToggle.request`).
    func setTranslate(_ enable: Bool) {
        guard enable != translateToEnglish else { return }
        if enable {
            try? "on".write(to: Paths.sttTranslate, atomically: true, encoding: .utf8)
        } else {
            try? FileManager.default.removeItem(at: Paths.sttTranslate)
        }
        // Read the flag back rather than trusting the write: `try?` swallows failures, and a
        // published value that disagrees with disk would promise English output the engine
        // never delivers (`activeChoice` reads the file, not this property).
        translateToEnglish = FileManager.default.fileExists(atPath: Paths.sttTranslate.path)
        reloadSTTForChoiceChange()
    }

    /// Mute or unmute spoken replies (issue #51). Muting also stops what is playing right now —
    /// the reason to mute is usually that something is talking at the wrong moment. Dictation
    /// is unaffected; voice previews in Settings still play (an explicit click).
    func setRepliesMuted(_ mute: Bool) {
        guard mute != repliesMuted else { return }
        if mute {
            try? "".write(to: Paths.ttsMuted, atomically: true, encoding: .utf8)
            killTTS()
        } else {
            try? FileManager.default.removeItem(at: Paths.ttsMuted)
        }
        // Read back, as setTranslate does: the hooks and the speak tool read the file, not this.
        repliesMuted = FileManager.default.fileExists(atPath: Paths.ttsMuted.path)
        StateSignal.post()
    }

    /// Call at launch and after `stt_translate` changes. "Translate to English" selects a
    /// different checkpoint (turbo cannot translate — see `STTModelChoice`), so its files are
    /// fetched, the model is swapped and the published status re-driven. Doing it here, on the
    /// toggle, is what keeps the cold load out of a dictation and away from the watchdog. No-op
    /// when the choice is unchanged, and while the normal model works during that download.
    func reloadSTTForChoiceChange() {
        planTranslationDownload()
        let want = speechModel
        // Three reasons to act, not one:
        //   - the checkpoint changed (the ordinary case);
        //   - nothing is resident (a swap is still in flight, and the user just reversed it);
        //   - the last attempt failed (offline, or the CDN blocked) — without this, turning
        //     Translate back off could not recover, because `want` would equal the target we
        //     already failed on and the guard would swallow the retry, leaving the app with
        //     no model at all.
        guard want != flagsChoice || !sttModelReady || sttFailed else { return }
        sttModelReady = false
        sttWarm = false
        sttFailed = false
        lastReportedDownloadPct = -1
        prepareSTT()
    }

    /// Re-attempt the speech-model load after a failure (wired to a Retry button).
    func retrySTT() {
        sttFailed = false
        sttModelReady = false
        lastReportedDownloadPct = -1
        prepareSTT()
    }

    /// Transcribe via Whisper, which self-prepares on first use (then `modelReady`), and mark
    /// the model warm on success.
    private func transcribeSTT(samples: [Float], language: String?, translate: Bool,
                               modelReady: @escaping @Sendable () async -> Void) async throws -> Transcript {
        let transcript = try await whisper.transcribe(
            samples: samples, language: language, translate: translate, modelReady: modelReady)
        let text = transcript.text
        // Fillers first: removing "um" restores word adjacency for the
        // corrector's split-absorption window ("code, um, x" -> "Codex").
        //
        // English only. The filler list contains "um", which is the Portuguese
        // masculine article and a German preposition ("Ich gehe um 5 Uhr"), so an
        // unconditional pass deletes real words. `language == nil` is auto-detect —
        // we can't know what was spoken, and Whisper already drops most fillers on
        // its own, so skipping there is the safe default.
        let defillered = (language == "en") ? DisfluencyFilter.apply(text) : text
        let glossary = VocabularyCorrector.parseGlossary(
            try? String(contentsOf: Paths.sttVocabulary, encoding: .utf8))
        // Record which checkpoint is warm, not merely that one is: a transcription proves
        // the model it actually ran on is loaded.
        let used = STTModelChoice.forTranslate(translate)
        // On main for the dictionary check too: `NSSpellChecker` belongs to AppKit.
        return await MainActor.run {
            // Only claim warmth if nothing has changed under us. A transcription still in
            // flight when the user flips Translate would otherwise stamp "warm" for a model
            // the actor has already released.
            if used == self.speechModel, self.sttModelReady {
                self.sttWarm = true
                self.flagsChoice = used
            }
            let corrected = VocabularyCorrector.apply(
                defillered, glossary: glossary, isRealWord: { Self.isRealWord($0, language: language) })
            return Transcript(text: corrected, missing: transcript.missing)
        }
    }

    /// Whether macOS knows the word in the dictation language (on auto-detect, in one of the
    /// user's) or in English, whose words turn up in any dictation about code.
    private static func isRealWord(_ word: String, language: String?) -> Bool {
        let checker = NSSpellChecker.shared
        let spoken = language.map { code in
            checker.availableLanguages.filter { $0 == code || $0.hasPrefix(code + "_") }
        } ?? checker.userPreferredLanguages
        return (spoken + ["en"]).contains { dictionary in
            checker.checkSpelling(of: word, startingAt: 0, language: dictionary, wrap: false,
                                  inSpellDocumentWithTag: 0, wordCount: nil).location == NSNotFound
        }
    }

    /// The loading status, with a word about a finished recording that waits for the model.
    private func loadStatus(_ status: String) -> String {
        let kept = SetupModels.dictationKept
        let waits = recorder.state == .uploading && !sttModelReady && !status.hasPrefix(kept)
        return waits ? kept + status : status
    }

    /// The failed model's status, with a word about a dictation that is lost with it.
    private func failureStatus(_ status: String) -> String {
        lostWithModel ? DeliveryRefusal.withLostDictation(status) : status
    }

    /// The load failed under a dictation that waited for it. The model's status is what the
    /// overlay shows first; it may be set before this or after.
    private func dictationWentWithTheModel() {
        lostWithModel = true
        if sttFailed, let status = sttStatus { sttStatus = failureStatus(status) }
    }

    /// Transcribe a finished recording; `finished` or `timedOut` is called on main, neither
    /// after a cancel. The watchdog starts once the speech model is loaded: a first download
    /// takes longer than any budget, and these samples are the only copy of what was said.
    private func startTranscription(_ samples: [Float], timedOut: @escaping () -> Void,
                                    finished: @escaping (Result<Transcript, Error>) -> Void) {
        dispatchPrecondition(condition: .onQueue(.main))
        // Not while the translation model's files come: the normal model, which works meanwhile,
        // can't translate, and asking for the other one would drop it.
        let translate = speechModel.canTranslate
        let language = readLanguage()
        typedAsSpoken = translateToEnglish && !translate
        uploadWatchdog?.cancel()
        uploadWatchdog = nil
        modelWasSlow = false
        if !sttFailed, let status = sttStatus { sttStatus = loadStatus(status) }
        let asked = ProcessInfo.processInfo.systemUptime

        activeTranscribeTask = Task { [weak self] in
            guard let self else { return }
            let result: Result<Transcript, Error>
            do {
                result = .success(try await self.transcribeSTT(
                    samples: samples, language: language, translate: translate,
                    modelReady: {
                        await MainActor.run {
                            guard !Task.isCancelled else { return }
                            self.modelWasSlow =
                                ProcessInfo.processInfo.systemUptime - asked > TranscriptionBudget.longWait
                            self.armUploadWatchdog(sampleCount: samples.count, timedOut: timedOut)
                        }
                    }))
            } catch {
                result = .failure(error)
            }
            await MainActor.run {
                // Dropped by a mode switch or the watchdog: it must not type into the wrong app.
                if Task.isCancelled { return }
                self.activeTranscribeTask = nil
                // Armed once the model is ready: without one, the model never was.
                if case .failure = result, self.uploadWatchdog == nil { self.dictationWentWithTheModel() }
                self.uploadWatchdog?.cancel()
                self.uploadWatchdog = nil
                finished(result)
            }
        }
    }

    private func armUploadWatchdog(sampleCount: Int, timedOut: @escaping () -> Void) {
        let budget = TranscriptionBudget.seconds(sampleCount: sampleCount)
        let watchdog = DispatchWorkItem { [weak self] in
            guard let self, self.recorder.state == .uploading else { return }
            os_log(.default, log: dictLog, "Watchdog: transcription exceeded %.0fs, forcing reset", budget)
            self.activeTranscribeTask?.cancel()
            self.activeTranscribeTask = nil
            self.isTyping = false  // Clear isTyping so dictation isn't bricked (C-1)
            timedOut()
            self.refuse(.transcriptionTimedOut)
        }
        uploadWatchdog = watchdog
        DispatchQueue.main.asyncAfter(deadline: .now() + budget, execute: watchdog)
    }

    /// Kick the model load as recording starts, so a cold first dictation overlaps
    /// the load with the user speaking instead of paying it all afterwards.
    private func prewarmSTTIfNeeded() {
        let want = speechModel
        guard !sttWarm || flagsChoice != want else { return }
        // A download already says how far it is; one that failed starts again here.
        if sttStatus == nil || sttFailed {
            sttFailed = false
            lastReportedDownloadPct = -1
            sttStatus = "Loading the speech model… the first dictation can take a minute or two."
        }
        // Pre-warm is the second writer of the ready/warm/failed flags. It must share
        // `prepareSTT`'s generation, or a pre-warm that joined the load for a checkpoint the
        // user has since switched away from stamps "ready" (or a Retry banner) over a newer
        // load that is still running.
        sttLoadGeneration += 1
        let generation = sttLoadGeneration
        Task { [weak self] in
            guard let self else { return }
            do {
                _ = try await self.whisper.prepare(want, supersedable: true)
                await MainActor.run {
                    guard generation == self.sttLoadGeneration else { return }  // superseded
                    // As in prepareSTT. With less than that, a launch-time load failure that
                    // later succeeds here left the menubar on the hourglass and Advanced on
                    // "Loading…" while dictation worked.
                    self.modelIsReady(want)
                }
            } catch {
                await MainActor.run {
                    guard generation == self.sttLoadGeneration else { return }  // superseded
                    guard !self.loadsTranslationModelInstead() else { return }
                    self.sttFailed = true
                    self.sttStatus = self.failureStatus(Self.sttFailureMessage(for: error))
                }
            }
        }
    }

    /// A short, actionable message for a model-load failure.
    private static func sttFailureMessage(for error: Error) -> String {
        let text = error.localizedDescription.lowercased()
        if text.contains("timed out") || text.contains("download") || text.contains("network")
            || text.contains("connection") || text.contains("offline") {
            return "Couldn't reach the speech model. A firewall may be blocking Hugging Face."
        }
        return "Speech model failed to load."
    }

    // MARK: - Permissions

    /// Read again what is missing: it may have been allowed in System Settings meanwhile. Asks the
    /// user nothing. A permission that is there is not read: each look asks macOS, about 2 ms, and
    /// this is called every 2 seconds (`AccessibilityManager`). Speech Recognition is needed in
    /// Hands-Free only.
    func lookForMissingPermissions() {
        dispatchPrecondition(condition: .onQueue(.main))
        if !recorder.micPermission { recorder.refreshPermission() }
        if interactionMode == .handsFree, !keywordDetector.permissionGranted { keywordDetector.checkPermission() }
    }

    // MARK: - Capture Target App (call on main thread at hotkey PRESS, not release)

    /// Called when the user presses the hotkey. Captures the PID of the current
    /// frontmost app before any UI appears that could steal focus.
    /// Must be called on the main thread.
    func captureTargetApp() {
        dispatchPrecondition(condition: .onQueue(.main))
        // Prefer the current frontmost app when it's a real (regular) app and not us.
        if let front = NSWorkspace.shared.frontmostApplication,
           front.activationPolicy == .regular,
           front.bundleIdentifier != Bundle.main.bundleIdentifier {
            targetPID = front.processIdentifier
            lastRegularAppPID = targetPID
            os_log(.default, log: dictLog, "Captured target PID %d (%{public}@)", targetPID, front.localizedName ?? "?")
        } else if lastRegularAppPID != 0 {
            // Frontmost is a menubar UI (our popover / another utility / an agent) —
            // fall back to the last real app the user was working in.
            targetPID = lastRegularAppPID
            os_log(.default, log: dictLog, "Frontmost not a regular app; using last regular PID %d", targetPID)
        }
        // else: keep the previous targetPID
        //
        // A remembered PID (either fallback) may belong to an app that has quit since: then
        // there is no captured target (0), as when nothing was ever captured, so typing
        // keeps its old behaviour instead of being refused as "the app has quit" — the
        // user never dictated into that app. With one of our own windows in front, `DeliveryRoute`
        // refuses it.
        if targetPID != 0, !Self.isAlive(targetPID) {
            os_log(.default, log: dictLog, "Remembered PID %d has quit; no captured target", targetPID)
            targetPID = 0
        }
    }

    // MARK: - Mode Change Handling

    private func handleModeChange(from oldMode: InteractionMode, to newMode: InteractionMode) {
        dispatchPrecondition(condition: .onQueue(.main))
        os_log(.default, log: dictLog, "Mode changed: %{public}@ → %{public}@", oldMode.rawValue, newMode.rawValue)

        // Tear down old mode
        switch oldMode {
        case .handsFree:
            deactivateHandsFree()
            handsFreeBlock = nil
        case .pressToTalk, .holdToTalk:
            break
        }

        // Set up new mode
        switch newMode {
        case .handsFree:
            // A dictation under way ends here and is typed as its own mode types it; hands-free
            // would press Return after it. `activateHandsFree` waits for that.
            if recorder.state == .recording {
                playClick()
                targetPID = recordingTarget
                finishAndTranscribe()
            }
            activateHandsFree()
        case .pressToTalk, .holdToTalk:
            // Coming from hands-free, `deactivateHandsFree` has closed the microphone. Between
            // these two a dictation under way goes on: the next release or tap ends its recording,
            // and what waits for the speech model is typed as it would have been.
            break
        }
    }

    // MARK: - Press-to-Talk (existing toggle behavior)

    func toggle() {
        dispatchPrecondition(condition: .onQueue(.main))

        if interactionMode == .handsFree {
            // In hands-free: PTT tap = instant submit if recording
            if recorder.state == .recording {
                bargedIn = false
                playClick()
                handsFreeFlushAndTranscribe()
            }
            return
        }

        switch recorder.state {
        case .idle:
            guard !isTyping else { return refuse(.lastNotFinished) }
            killTTS()
            playClick()
            prewarmSTTIfNeeded()
            // captureTargetApp() already called by HotkeyManager.onKeyDown (L-4)
            guard recorder.startRecording() else { return }
            armRecordingCap()
        case .recording:
            playClick()
            finishAndTranscribe()
        case .uploading:
            refuse(.lastNotFinished)
        case .listening:
            break
        }
    }

    // MARK: - Hold-to-Talk

    /// Called on hotkey press-down for hold-to-talk mode.
    func holdToTalkDown() {
        dispatchPrecondition(condition: .onQueue(.main))
        guard interactionMode == .holdToTalk else { return }
        guard recorder.state == .idle, !isTyping else {
            if recorder.state != .recording { tellNotRecording(after: HoldTiming.dictationFrom) }
            return
        }
        pauseReplies()
        playClick()
        prewarmSTTIfNeeded()
        captureTargetApp()
        guard recorder.startRecording() else { return }
        armRecordingCap()
    }

    /// This hold started no recording, and none starts later in it: say so, unless the hold is over
    /// before `delay` (a tap, a shortcut). No sound: a shortcut would make it too.
    private func tellNotRecording(after delay: TimeInterval, _ message: String = DeliveryRefusal.lastNotFinished.message) {
        notRecording?.cancel()
        let tell = DispatchWorkItem { [weak self] in
            guard let self, self.interactionMode == .holdToTalk else { return }
            self.showProblem(message)
        }
        notRecording = tell
        DispatchQueue.main.asyncAfter(deadline: .now() + delay, execute: tell)
    }

    /// Called when another key goes down during the hold, or the mouse is used right after the
    /// press. Early in the hold the press was a shortcut (Ctrl+C, Ctrl+click with Ctrl as the
    /// trigger), and the recording it started is discarded. Later the user was dictating: the
    /// recording ends here too, and what was said is kept but not typed (`HoldTiming`).
    func holdToTalkCancel() {
        dispatchPrecondition(condition: .onQueue(.main))
        guard interactionMode == .holdToTalk else { return }
        notRecording?.cancel()
        endReplyPause(asDictation: false)
        guard recorder.state == .recording else { return }
        switch HoldTiming.otherKey(after: recordingAge) {
        case .discard:
            _ = recordingEnds()
            recorder.stopRecording()
            _ = recorder.exportPCMFloat()   // drain, so the next recording starts empty
            recorder.reset()
            os_log(.default, log: dictLog, "Hold-to-talk: the press was a shortcut, recording discarded")
        case .finishUntyped:
            os_log(.default, log: dictLog, "Hold-to-talk: another key after %.1f s: transcript kept, not typed", recordingAge)
            untypedReason = .otherKeyPressed
            playClick()
            finishAndTranscribe()
        }
    }

    /// Stop a recording that reaches `RecordingCap`: a forgotten press-to-talk, a release nothing
    /// saw, or hands-free in a room that became too loud for a silence. It is transcribed and kept in the menubar's Recent Dictations,
    /// but **never typed**: by definition nobody is watching, `targetPID` may by now be whatever
    /// app the trigger key was last pressed in (every press re-captures it), and Auto-Submit
    /// would press Enter after ten minutes of room audio. Review caught the first cut doing
    /// exactly that.
    private func armRecordingCap() {
        recordingCap?.cancel()
        untypedReason = nil
        recordingCutShort = false
        recordingTarget = targetPID
        recordingStarted = ProcessInfo.processInfo.systemUptime
        let cap = DispatchWorkItem { [weak self] in
            guard let self, self.recorder.state == .recording else { return }
            os_log(.default, log: dictLog, "Recording reached the %.0fs cap: stopping; transcript kept, not typed", RecordingCap.seconds)
            self.untypedReason = .recordingTooLong
            self.playClick()
            if self.interactionMode == .handsFree {
                self.bargedIn = false
                self.handsFreeFlushAndTranscribe()
            } else {
                self.finishAndTranscribe()
            }
        }
        recordingCap = cap
        DispatchQueue.main.asyncAfter(deadline: .now() + RecordingCap.seconds, execute: cap)
    }

    /// The recording ends now, its cap with it. Why its text must not be typed, or nil.
    private func recordingEnds() -> DeliveryRefusal? {
        recordingCap?.cancel()
        recordingCap = nil
        defer { untypedReason = nil }
        return untypedReason
    }

    /// Called on hotkey release for hold-to-talk mode.
    func holdToTalkUp() {
        dispatchPrecondition(condition: .onQueue(.main))
        guard interactionMode == .holdToTalk else { return }
        notRecording?.cancel()
        endReplyPause(asDictation: true)
        guard recorder.state == .recording else { return }
        playClick()
        finishAndTranscribe()
    }

    // MARK: - Hands-Free Mode

    private func activateHandsFree() {
        dispatchPrecondition(condition: .onQueue(.main))
        handsFreeWait = nil
        keywordDetector.requestPermission()
        // On-device only: never open the microphone for a detector that could not run
        // without Apple's servers. (Permission still unknown → start() checks once it lands.)
        if let block = keywordDetector.onDeviceBlock() {
            handsFreeBlock = block
            os_log(.default, log: dictLog, "Hands-free not started: %{public}@", block.overlayText)
            return
        }
        handsFreeBlock = nil
        keywordDetector.resetFailures()
        recorder.silenceDetectionEnabled = true

        // A dictation made before the switch is typed first.
        guard recorder.state != .uploading, !isTyping else {
            handsFreeWait = .dictation
            return
        }
        // Start mic for calibration
        guard recorder.startListening() else {
            waitForMicrophone()
            return
        }
        calibrateHandsFree()
    }

    /// `reason` may be over: start hands-free if that is what it waits for.
    private func startHandsFree(waitingFor reason: HandsFreeWait) {
        dispatchPrecondition(condition: .onQueue(.main))
        guard handsFreeWait == reason, interactionMode == .handsFree, recorder.state == .idle, !isTyping else { return }
        activateHandsFree()
    }

    /// Measure the room's noise, then listen for the keywords.
    private func calibrateHandsFree() {
        handsFreeNeedsCalibration = false
        isCalibrating = true
        recorder.calibrateAmbient { [weak self] in
            guard let self else { return }
            self.isCalibrating = false
            // Start keyword detection
            self.listenForKeywords()
            // Catch up if a reply is already being spoken — the poll this replaced
            // reported that on its first tick.
            if self.ttsPlaying { self.handleTTSStateChange(playing: true) }
            os_log(.default, log: dictLog, "Hands-free activated, ambient: %.4f", self.recorder.ambientNoiseFloor)
        }
    }

    private func deactivateHandsFree() {
        dispatchPrecondition(condition: .onQueue(.main))
        uploadWatchdog?.cancel()
        uploadWatchdog = nil
        // Drop a recording or an in-flight transcription so its result can't type into the wrong app
        // (T1.2), and say so: its words are gone.
        if activeTranscribeTask != nil || recorder.state == .recording { refuse(.handsFreeLeft) }
        activeTranscribeTask?.cancel()
        activeTranscribeTask = nil
        recorder.silenceDetectionEnabled = false
        freshKeywordSession?.cancel()
        freshKeywordSession = nil
        keywordDetector.stop()
        if recorder.state == .listening || recorder.state == .recording || recorder.state == .uploading {
            recorder.stopEngine()
        }
        isCalibrating = false
        bargedIn = false
        handsFreeWait = nil
        handsFreeNeedsCalibration = false
        // Only hands-free keeps this line up; the other modes try again at the next press.
        if deliveryRefusal == microphoneProblem { clearDeliveryRefusal() }
        os_log(.default, log: dictLog, "Hands-free deactivated")
    }

    /// The detector cannot listen on-device (`KeywordDetector.onBlocked`): close the
    /// microphone and say why. Hands-free stays the chosen mode, so the reason stays on
    /// screen; Check Again in Settings → Dictation retries. Never a server fallback.
    private func blockHandsFree(_ block: HandsFreeBlock) {
        dispatchPrecondition(condition: .onQueue(.main))
        guard interactionMode == .handsFree else { return }
        deactivateHandsFree()
        handsFreeBlock = block
        os_log(.default, log: dictLog, "Hands-free off: %{public}@", block.overlayText)
    }

    /// Settings → Dictation's Check Again: start hands-free again after a block, once the
    /// on-device model is there. Still missing → the block simply stays.
    func retryHandsFree() {
        dispatchPrecondition(condition: .onQueue(.main))
        guard interactionMode == .handsFree, handsFreeBlock != nil else { return }
        os_log(.default, log: dictLog, "Hands-free: checking the on-device speech model again")
        activateHandsFree()
    }

    /// Back to listening for the keywords after a recording, a transcription or a reply's
    /// start. The only caller of `recorder.resumeListening()` (`HookTests` holds it so): never
    /// outside hands-free, and never while a block says it is off — a block can land while a
    /// transcription is being typed, and that typing's completion must not reopen the mic.
    private func resumeHandsFreeListening() {
        dispatchPrecondition(condition: .onQueue(.main))
        guard interactionMode == .handsFree, handsFreeBlock == nil, handsFreeWait == nil else { return }
        guard recorder.resumeListening() else {
            waitForMicrophone()
            return
        }
        // Not while a reply plays: it would count as the room's noise.
        if handsFreeNeedsCalibration, !ttsPlaying {
            calibrateHandsFree()
        } else {
            listenForKeywords()
        }
    }

    /// The microphone could not be opened: not allowed, or `AudioRecorder.engineError` says why.
    private func waitForMicrophone() {
        bargedIn = false
        handsFreeWait = .microphone
        keywordDetector.stop()
        os_log(.default, log: dictLog, "Hands-free waits for a microphone")
    }

    /// The microphone changed, went away or came back (`AudioRecorder.onInputChange`).
    private func handleInputChange(_ change: AudioRecorder.InputChange) {
        dispatchPrecondition(condition: .onQueue(.main))
        switch change {
        case .available:
            startHandsFree(waitingFor: .microphone)
        case .replaced:
            guard interactionMode == .handsFree else { return }
            handsFreeNeedsCalibration = true
            if recorder.state == .listening {
                // The session was fed the old microphone's format.
                keywordDetector.stop()
                resumeHandsFreeListening()
            }
        case .lost:
            if recorder.state == .recording {
                recordingCutShort = true
                playClick()
                if interactionMode == .handsFree {
                    bargedIn = false
                    handsFreeFlushAndTranscribe()
                } else {
                    targetPID = recordingTarget
                    finishAndTranscribe()
                }
            } else if interactionMode == .handsFree, recorder.state == .idle {
                waitForMicrophone()
            }
        }
    }

    /// Start keyword detection (a no-op while it already runs), and make sure a session that
    /// heard the last reply is replaced once the quiet window after it closes. The only caller
    /// of `keywordDetector.start()`, with the same guard as `resumeHandsFreeListening()`.
    private func listenForKeywords() {
        dispatchPrecondition(condition: .onQueue(.main))
        guard interactionMode == .handsFree, handsFreeBlock == nil, handsFreeWait == nil else { return }
        keywordDetector.start()
        scheduleFreshKeywordSession()
    }

    /// A recognition session keeps its whole transcript, so one that was listening while a
    /// reply played never takes the start word (`HandsFreeKeywords.startWordAllowed`). Replace
    /// it when the quiet window closes, so "initiate" works again about a second after a reply.
    private func scheduleFreshKeywordSession() {
        dispatchPrecondition(condition: .onQueue(.main))
        freshKeywordSession?.cancel()
        freshKeywordSession = nil
        let now = HandsFreeGate.now
        guard let due = handsFreeGate.freshSessionAt(
            sessionStartedAt: keywordDetector.isRunning ? keywordDetector.sessionStartedAt : nil,
            now: now),
              let quietEnd = handsFreeGate.quietEnd else { return }
        let work = DispatchWorkItem { [weak self] in
            guard let self else { return }
            self.freshKeywordSession = nil
            guard self.interactionMode == .handsFree, !self.handsFreeGate.replyPlaying else { return }
            // Re-checked at fire time: a session that began after the window is kept.
            self.keywordDetector.replaceSession(ifStartedBefore: quietEnd)
        }
        freshKeywordSession = work
        // Same clock as DispatchTime (uptime, paused in sleep), so the delay lands on quietEnd.
        DispatchQueue.main.asyncAfter(deadline: .now() + max(0, due - now), execute: work)
    }

    /// "Initiate" keyword detected — transition from listening to recording.
    private func handleInitiateKeyword() {
        dispatchPrecondition(condition: .onQueue(.main))
        guard interactionMode == .handsFree else { return }
        guard recorder.state == .listening else { return }
        os_log(.default, log: dictLog, "Keyword 'initiate' detected, starting STT recording")
        startHandsFreeRecording()
    }

    /// Record for hands-free, after "initiate" or "hold on".
    private func startHandsFreeRecording() {
        // Stop keyword detector — it no longer auto-restarts on initiate (#5).
        // It will be restarted after the STT cycle completes (resumeListening path).
        keywordDetector.stop()
        playClick()
        prewarmSTTIfNeeded()
        captureTargetApp()
        recordingTarget = targetPID
        guard recorder.startBuffering() else {
            waitForMicrophone()
            return
        }
        armRecordingCap()
    }

    /// 3s silence detected — flush buffer and transcribe.
    private func handleSilenceTimeout() {
        dispatchPrecondition(condition: .onQueue(.main))
        guard interactionMode == .handsFree else { return }
        guard recorder.state == .recording else { return }
        os_log(.default, log: dictLog, "Silence timeout (threshold=%.0fs), flushing for transcription", recorder.silenceThresholdSeconds)
        bargedIn = false
        playClick()
        handsFreeFlushAndTranscribe()
    }

    /// Flush current audio buffer and transcribe (hands-free — engine stays running).
    private func handsFreeFlushAndTranscribe() {
        let untyped = recordingEnds()
        let pid = recordingTarget

        guard let samples = recorder.flushAndContinueFloat() else {
            resumeHandsFreeListening()
            return
        }

        // Nothing said, or a very short recording (~0.1s at 16kHz): listen on, without a word.
        guard samples.count >= Self.minSampleCount, SpeechGate.hasSpeech(samples) else {
            os_log(.default, log: dictLog, "Hands-free: no speech in %d samples", samples.count)
            resumeHandsFreeListening()
            return
        }

        os_log(.default, log: dictLog, "Hands-free samples: %d", samples.count)

        startTranscription(samples, timedOut: { [weak self] in
            self?.bargedIn = false
            self?.resumeHandsFreeListening()
        }, finished: { [weak self] result in
            self?.handleHandsFreeResult(result, pid: pid, untyped: untyped)
        })
    }

    /// Main-thread completion for a hands-free transcription. Strips the trailing submit
    /// phrase (as the server used to), types the text, and presses Enter (hands-free
    /// auto-submits) unless `heldEnter` says why not. `untyped`: keep the text and say why,
    /// instead. Resumes listening only if still hands-free (T1.4).
    private func handleHandsFreeResult(_ result: Result<Transcript, Error>, pid: pid_t, untyped: DeliveryRefusal?) {
        switch result {
        case .success(let transcript):
            let held = heldEnter(transcript)
            let trimmed = transcript.text.trimmingCharacters(in: .whitespacesAndNewlines)
            let text = held == .endMissing ? trimmed : SubmitTrigger.process(trimmed).cleaned
            if let reason = untyped ?? (transcript.missing == .middle ? .partMissing : nil) {
                if !trimmed.isEmpty || transcript.missing != .nothing { keepUntyped(trimmed, reason) }
            } else if !text.isEmpty {
                os_log(.default, log: dictLog, "HF transcribed %d chars", text.count)
                lastTranscription = text
                error = nil
                isTyping = true
                insertText(text, intoPID: pid, forceSubmit: true, holdEnter: held != nil) { [weak self] in
                    guard let self else { return }
                    self.isTyping = false
                    if let held, !self.showsDeliveryRefusal { self.refuse(held) }
                    self.tellTypedAsSpoken(text)
                    self.resumeHandsFreeListening()
                }
                return
            }
        case .failure(let err):
            transcriptionFailed(err)
        }

        // Empty result, a part missing or failure — resume listening only if still hands-free (T1.4)
        resumeHandsFreeListening()
    }

    /// Why Enter must not follow this text, although it would otherwise: its end is missing (not
    /// transcribed, or the microphone stopped), or the wait for the speech model was so long that
    /// nobody is watching any more.
    private func heldEnter(_ transcript: Transcript) -> DeliveryRefusal? {
        if transcript.missing == .end { return .endMissing }
        if recordingCutShort { return .microphoneStopped }
        return modelWasSlow ? .modelWasSlow : nil
    }

    /// The recording held no speech. Not worth a word when another key ended it: that was a
    /// shortcut, pressed slowly.
    private func nothingHeard(_ untyped: DeliveryRefusal?) {
        if untyped != .otherKeyPressed { refuse(.nothingHeard) }
    }

    /// Keep a text that must not be typed in Recent Dictations, and say why.
    private func keepUntyped(_ text: String, _ reason: DeliveryRefusal) {
        os_log(.default, log: dictLog, "%d chars kept, not typed: %{public}@", text.count, reason.message)
        if !text.isEmpty { lastTranscription = text }
        refuse(reason, kept: !text.isEmpty)
    }

    /// Nothing came back, and the samples were the only copy of what was said. Settings and
    /// Diagnostics get the cause as well.
    private func transcriptionFailed(_ cause: Error) {
        os_log(.default, log: dictLog, "Transcription failed: %{public}@", cause.localizedDescription)
        refuse(.notTranscribed)
        error = "\(DeliveryRefusal.notTranscribed.message) (\(cause.localizedDescription))"
    }

    // MARK: - Barge-in

    /// "Hold on" detected during TTS — kill TTS and start recording.
    private func handleBargeIn() {
        dispatchPrecondition(condition: .onQueue(.main))
        guard interactionMode == .handsFree, ttsPlaying else { return }
        // Only barge-in when recorder is in a state that can transition to recording (L-1)
        guard recorder.state == .listening || recorder.state == .idle else { return }
        os_log(.default, log: dictLog, "Barge-in: 'hold on' detected, killing TTS")
        bargedIn = true
        killTTS()
        startHandsFreeRecording()
    }

    private func handleTTSStateChange(playing: Bool) {
        dispatchPrecondition(condition: .onQueue(.main))
        if playing {
            freshKeywordSession?.cancel()
            freshKeywordSession = nil
        }
        guard interactionMode == .handsFree else { return }
        // Off for want of the on-device model: a reply must not restart listening (the
        // recorder would read "Listening…" with the mic closed). Check Again restarts it.
        guard handsFreeBlock == nil else { return }
        // Stay out of the ~0.8 s ambient calibration. The poll this replaced was started
        // *inside* `calibrateAmbient`'s completion, so it structurally could not fire here;
        // the permanent subscription can, and resuming the recorder or starting the keyword
        // detector mid-sample would skew `ambientNoiseFloor` (audibly so, if the reply is
        // playing out loud). `activateHandsFree` catches up once calibration finishes.
        guard !isCalibrating else { return }

        if playing {
            // TTS started — stop STT buffering, keep keyword detection for barge-in
            os_log(.default, log: dictLog, "TTS started — muting STT, listening for barge-in")
            if recorder.state == .recording {
                // Discard any buffered audio during TTS transition; keeps keyword detection on
                resumeHandsFreeListening()
            } else {
                // Ensure keyword detector is running for "hold on" barge-in (L-2)
                listenForKeywords()
            }
        } else {
            // TTS finished — resume listening for "initiate" (unless barge-in is active)
            if bargedIn {
                os_log(.default, log: dictLog, "TTS ended after barge-in — recording in progress, skipping reset")
                return
            }
            os_log(.default, log: dictLog, "TTS ended — resuming keyword listening")
            if recorder.state != .uploading {
                resumeHandsFreeListening()
            }
        }
    }

    // MARK: - Press-to-Talk Finish Recording & Transcribe

    private func finishAndTranscribe() {
        let untyped = recordingEnds()
        let age = recordingAge
        recorder.stopRecording()  // → .uploading; engine stopped, buffers complete

        let pid = targetPID  // capture on main thread right now

        // Less than about 0.1 s of sound: a tap of the key, or a microphone that delivers nothing.
        guard let samples = recorder.exportPCMFloat(), samples.count >= Self.minSampleCount else {
            recorder.reset()
            if HoldTiming.isMeantAsDictation(age) {
                os_log(.default, log: dictLog, "PTT: next to no sound recorded in %.1f s", age)
                nothingHeard(untyped)
            }
            return
        }

        guard SpeechGate.hasSpeech(samples) else {
            os_log(.default, log: dictLog, "PTT: no speech in %d samples", samples.count)
            recorder.reset()
            // A tap of the key is not a dictation: nobody waits for a word about it.
            if HoldTiming.isMeantAsDictation(age) { nothingHeard(untyped) }
            return
        }

        os_log(.default, log: dictLog, "PTT samples: %d, transcribing", samples.count)

        startTranscription(samples, timedOut: { [weak self] in
            self?.recorder.reset()
        }, finished: { [weak self] result in
            self?.handlePushToTalkResult(result, pid: pid, untyped: untyped)
        })
    }

    /// Main-thread completion for a push-to-talk transcription. When the auto-submit
    /// flag is set, strip the trailing trigger phrase (as the server used to) and let
    /// `insertText` press Enter — it already does so whenever the flag exists, so there
    /// is exactly one Enter and no double-submit. `untyped`: keep the text and say why, instead.
    private func handlePushToTalkResult(_ result: Result<Transcript, Error>, pid: pid_t, untyped: DeliveryRefusal?) {
        recorder.reset()

        switch result {
        case .success(let transcript):
            let trimmed = transcript.text.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmed.isEmpty || transcript.missing != .nothing else {
                nothingHeard(untyped)
                return
            }
            let autoSubmit = FileManager.default.fileExists(atPath: Paths.autoSubmitFlag.path)
            let held = transcript.missing == .end || recordingCutShort || autoSubmit ? heldEnter(transcript) : nil
            let finalText = autoSubmit && held != .endMissing ? SubmitTrigger.process(trimmed).cleaned : trimmed
            if let reason = untyped ?? (transcript.missing == .middle ? .partMissing : nil) {
                keepUntyped(finalText, reason)
                return
            }
            os_log(.default, log: dictLog, "Transcribed %d chars, inserting into PID %d", finalText.count, pid)
            lastTranscription = finalText
            error = nil
            isTyping = true
            insertText(finalText, intoPID: pid, holdEnter: held != nil) { [weak self] in
                guard let self else { return }
                self.isTyping = false
                if let held, !self.showsDeliveryRefusal { self.refuse(held) }
                self.tellTypedAsSpoken(finalText)
            }
        case .failure(let err):
            transcriptionFailed(err)
        }
    }

    /// Play a subtle click sound on record start/stop (like Voquill's switch sound).
    private func playClick() {
        NSSound(named: "Tink")?.play()
    }

    // MARK: - Will-speak indicator

    /// How long, in seconds, the will-speak indicator stays lit on a dictation nobody has
    /// claimed — deliberately far shorter than `VoiceTurns.lifetime`. The hook must still match a
    /// dictation submitted minutes later, but the *icon* has no reason to wait that long: dictating
    /// and then not submitting (or editing the prompt first) used to pin the speaker for the full
    /// 15 minutes, which reads as a stuck indicator rather than an armed one.
    private static let speakArmedTTL = 90

    /// Apps where a hooked CLI prompt could plausibly live — the curated auto-focus
    /// list (terminals + editors) plus common extra terminals. Lowercased names.
    private static let cliHostNames: Set<String> = [
        "code", "code - insiders", "cursor", "windsurf", "zed", "xcode",
        "sublime text", "nova", "fleet", "claude", "terminal", "iterm2",
        "warp", "alacritty", "ghostty", "kitty", "wezterm", "hyper", "tabby",
    ]

    private static func isCLIHost(pid: pid_t) -> Bool {
        guard pid != 0, let app = NSRunningApplication(processIdentifier: pid),
              let name = app.localizedName?.lowercased() else { return false }
        return cliHostNames.contains(name)
    }

    /// Recompute `speakArmed` from the on-disk signals and keep a 1 s poll running
    /// while a dictation waits (the hooks consume the files out-of-process, so the app has to
    /// watch for the transition). Cheap: two small reads a second, and only then.
    private func refreshSpeakArmed() {
        dispatchPrecondition(condition: .onQueue(.main))
        let waiting = Self.voiceTurns.isWaiting(anyOf: cliDictations, within: Self.speakArmedTTL)
        if !waiting { cliDictations.removeAll() }
        let armed = waiting && VoiceTurns.replyCanBeSpoken(
            serverRuns: voiceServerRuns(),
            responseMode: try? String(contentsOf: Paths.ttsResponseMode, encoding: .utf8))
        if speakArmed != armed { speakArmed = armed }
        if waiting, speakArmedTimer == nil {
            let timer = Timer.scheduledTimer(withTimeInterval: 1.0, repeats: true) { [weak self] _ in
                self?.refreshSpeakArmed()
            }
            // The indicator is advisory and its TTL is 90 s — let the scheduler coalesce
            // this wakeup with others rather than pinning it to the second.
            timer.tolerance = 0.2
            speakArmedTimer = timer
        } else if !waiting {
            speakArmedTimer?.invalidate()
            speakArmedTimer = nil
        }
    }

    /// Delete the dictations that can no longer be claimed by anyone. The hooks refuse them too,
    /// but only a submitted prompt's own: a dictation into another app would stay on disk.
    /// On main, where they are written, so a file is never seen half written.
    static func sweepVoiceTurns() {
        dispatchPrecondition(condition: .onQueue(.main))
        voiceTurns.sweep()
        VoiceTurns.sweep(Paths.voiceTurn)
    }

    /// Barge-in: stop any currently playing TTS when recording starts. Playback is in-process
    /// (Phase 3) — a direct actor call stops audio and cancels pending synthesis (freeing the ANE
    /// for STT). The controller removes `tts_playing.lock` and clears `TTSPlaybackState`; we do
    /// both directly too, so the UI reacts immediately even if the controller is unset.
    func killTTS() {
        tellPlayer { await $0.bargeIn() }
        try? FileManager.default.removeItem(
            at: Paths.appSupport.appendingPathComponent("tts_playing.lock"))
        TTSPlaybackState.shared.set(false)
    }

    /// The trigger key went down in Hold-to-Talk. The recording starts with the press, so the reply
    /// must be silent at once; but the press can be a shortcut (Ctrl+C with Ctrl as the key), and
    /// through 2.1.2 each of those ended the reply and every one that waited. So the reply is only
    /// interrupted until another key, the release or the length of the hold says what it was.
    private func pauseReplies() {
        endReplyPause(asDictation: true)
        tellPlayer { await $0.pause() }
        // Not left to the release alone: it can go unseen, and the mode can change during the hold.
        let decided = DispatchWorkItem { [weak self] in self?.endReplyPause(asDictation: true) }
        replyPause = decided
        DispatchQueue.main.asyncAfter(deadline: .now() + HoldTiming.shortcutWindow, execute: decided)
    }

    /// It is known what the press was. Does nothing when no reply was paused, or it was said before.
    private func endReplyPause(asDictation: Bool) {
        dispatchPrecondition(condition: .onQueue(.main))
        guard let decided = replyPause else { return }
        decided.cancel()
        replyPause = nil
        if asDictation {
            tellPlayer { await $0.bargeInFromPause() }
        } else {
            tellPlayer { await $0.goOn() }
        }
    }

    /// Calls to the player run one after the other, in the order they are made here. Tasks of their
    /// own could overtake each other, and a pause that came after its end would never be over.
    private func tellPlayer(_ call: @escaping @Sendable (TTSPlaybackController) async -> Void) {
        dispatchPrecondition(condition: .onQueue(.main))
        guard let controller = ttsController else { return }
        let before = playerCall
        playerCall = Task {
            await before?.value
            await call(controller)
        }
    }

    // MARK: - Insert Text (main thread orchestrator)

    /// Inserts `text` into the application identified by `pid`.
    /// Must be called on the main thread. `completion` is called on the main thread.
    /// `holdEnter` types the text but never presses Enter (`heldEnter`).
    private func insertText(_ text: String, intoPID pid: pid_t, forceSubmit: Bool = false,
                            holdEnter: Bool = false, completion: @escaping () -> Void) {
        dispatchPrecondition(condition: .onQueue(.main))
        let text = TypedText.clean(text)

        // Never type into an app other than the target (Hakan's rule, 8 Dec 2026). Through
        // 2.1.0 an App Focus app that was not running fell back to the captured app
        // (`resolveAutoFocusPID() ?? pid`), and a captured app that had quit fell through
        // AX to CGEvent typing — both put the text, and with Auto-Submit or hands-free the
        // Enter, into whatever was in front. `DeliveryRoute` (Kit, tested) decides; a refusal
        // types nothing and presses no Enter. The callers set `lastTranscription` before this.
        let focus = resolveAutoFocus()
        var focusPID: pid_t = 0
        if case .running(let found) = focus { focusPID = found }
        let targetPID: pid_t
        switch DeliveryRoute.decide(focus: focus, captured: pid,
                                    front: NSWorkspace.shared.frontmostApplication?.processIdentifier,
                                    own: ProcessInfo.processInfo.processIdentifier,
                                    isAlive: Self.isAlive, appName: Self.displayName) {
        case .deliver(let target):
            targetPID = target
        case .refuse(let refusal):
            os_log(.default, log: dictLog, "Not typed, no Enter: %{public}@", refusal.message)
            refuse(refusal, kept: !text.isEmpty)
            completion()
            return
        }
        let targetName = NSRunningApplication(processIdentifier: targetPID)?.localizedName ?? "The app"
        if showsDeliveryRefusal { clearDeliveryRefusal() }

        // A bare trigger word ("send" with Auto-Submit) leaves an empty text: nothing to type
        // and no voice_turn, only the Enter (`DictationDelivery`, Kit). Through 2.1.0 the
        // accessibility write of "" deleted a selection, and the hash of "" lit the
        // will-speak indicator for a prompt that can never match it.
        let delivery = DictationDelivery.plan(
            text: text,
            submit: !holdEnter
                && (forceSubmit || FileManager.default.fileExists(atPath: Paths.autoSubmitFlag.path)))

        // What `GET /v1/state` says of this dictation. Stays nil without a note.
        var noted: StateReport.Dictation?
        if delivery.writesVoiceTurn {
            Self.publishTarget(targetPID)
            // Record the dictation so the UserPromptSubmit hook can recognise its prompt as
            // a voice turn (content-correlation). Written BEFORE the auto-submit Enter so
            // the signal exists when the hook fires.
            do {
                let writtenAt = Date()
                let hash = try Self.voiceTurns.record(text, now: writtenAt)
                noted = StateReport.Dictation(writtenAt: writtenAt, enter: delivery.pressesEnter)
                Self.publishDictation(noted)
                DispatchQueue.main.asyncAfter(deadline: .now() + Double(VoiceTurns.lifetime + 1)) {
                    Self.sweepVoiceTurns()
                }
                // Arm the will-speak indicator only when the dictation landed in a plausible
                // CLI host — dictating into WhatsApp/Safari/Mail writes the signal too (the
                // handshake can't know where you'll submit), but nothing there will ever claim
                // it. An App Focus app is one by the user's own choice, listed or not.
                if focusPID != 0 || Self.isCLIHost(pid: targetPID) { cliDictations.insert(hash) }
                refreshSpeakArmed()
            } catch {
                // Or the target just stored would be taken for that of the dictation before this one.
                Self.publishDictation(nil)
                NSLog("DictationManager: the dictation was not recorded, its reply will not be spoken: \(error.localizedDescription)")
            }
        }

        // Capture current frontmost app as origin (for "with return")
        let currentFront = NSWorkspace.shared.frontmostApplication?.processIdentifier ?? 0
        let shouldReturn = autoFocusReturnEnabled && targetPID != 0 && currentFront != targetPID && currentFront != 0
        let returnPID = shouldReturn ? currentFront : 0

        // Wrap completion: auto-submit (Enter) first, then return to origin app
        let wrappedCompletion: (Bool) -> Void = { [weak self, noted] delivered in
            if var noted {
                noted.typed = delivered
                Self.publishDictation(noted)
            }
            let returnBlock = {
                if returnPID != 0, let originApp = NSRunningApplication(processIdentifier: returnPID) {
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) {
                        originApp.activate()
                        os_log(.default, log: dictLog, "Returning to origin app: %{public}@ (PID %d)",
                               originApp.localizedName ?? "?", returnPID)
                    }
                }
                completion()
            }

            let next = delivery.next(delivered: delivered)
            guard next != .end else {
                // Refused inside doInsertText: not typed, or not all of it, so no Enter and no return.
                completion()
                return
            }
            if next == .pressEnter {
                // Press Enter after text insertion, before returning.
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.05) {
                    Self.whenFrontmost(targetPID) {
                        switch Self.postKey(0x24, to: targetPID) {
                        case .posted:
                            os_log(.default, log: dictLog, "Auto-submit: Enter pressed")
                        case .notInFront:
                            os_log(.default, log: dictLog, "Auto-submit: PID %d not in front, Enter not pressed", targetPID)
                            self?.refuse(DeliveryRoute.refusal(of: .enter(afterText: delivery.typesText), appName: targetName,
                                                               targetAlive: Self.isAlive(targetPID), inUse: Self.isInUse))
                        case .notAllowed, .failed:
                            os_log(.error, log: dictLog, "Auto-submit: Enter not pressed, no Accessibility permission or no event")
                        }
                        // Delay return to let Enter propagate
                        DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) {
                            returnBlock()
                        }
                    }
                }
            } else {
                returnBlock()
            }
        }

        // Nothing to type: still bring the target forward, then straight to the Enter, which
        // `wrappedCompletion` presses only when the target is in front.
        let deliver: () -> Void = { [weak self] in
            if delivery.typesText {
                self?.doInsertText(text, pid: targetPID, targetName: targetName, completion: wrappedCompletion)
            } else {
                os_log(.default, log: dictLog, "Empty text after the trigger word: nothing typed")
                wrappedCompletion(true)
            }
        }

        // Check if target app is already frontmost
        let alreadyFocused = currentFront == targetPID

        // Activate the target app BEFORE any text insertion (native activation)
        if !alreadyFocused, targetPID != 0, let app = NSRunningApplication(processIdentifier: targetPID) {
            app.activate()
            os_log(.default, log: dictLog, "Activating app: %{public}@ (PID %d)", app.localizedName ?? "?", targetPID)
            // Delay to let activation complete before inserting text
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.25, execute: deliver)
            return
        }

        deliver()
    }

    /// Whether "with return" is enabled (return to origin app after auto-focus insertion).
    private var autoFocusReturnEnabled: Bool {
        FileManager.default.fileExists(atPath: Paths.autoFocusReturn.path)
    }

    /// Performs the actual text insertion after the target app is focused.
    /// `completion(true)` once the text is in; `completion(false)` when it was not typed, or not
    /// all of it (then the caller must not press Enter).
    private func doInsertText(_ text: String, pid: pid_t, targetName: String,
                              completion: @escaping (Bool) -> Void) {
        dispatchPrecondition(condition: .onQueue(.main))

        // Tier 1: AXUIElement — works for native AppKit apps. Addresses the PID itself,
        // so it never reaches another app.
        if pid != 0 && insertViaAccessibility(text, pid: pid) {
            os_log(.default, log: dictLog, "Inserted via AXUIElement for PID %d", pid)
            completion(true)
            return
        }

        // Tier 2: CGEvent keyboardSetUnicodeString — types text without touching clipboard.
        // The target may still be coming forward; `postKey` checks it again for each piece.
        Self.whenFrontmost(pid) { [weak self] in
            guard let self else { return }
            os_log(.default, log: dictLog, "AX insert failed, falling back to CGEvent Unicode typing")
            self.typeViaUnicodeEvents(text, to: pid) { result in
                DebugLog.log("CGEvent Unicode typing to PID \(pid), \(text.utf16.count) UTF-16 units: \(result)")
                let refusal = DeliveryRoute.refusal(after: result, appName: targetName, targetAlive: Self.isAlive(pid),
                                                    inUse: Self.isInUse)
                if let refusal {
                    self.refuse(refusal)
                    // Not in the prompt as it was dictated, so no prompt can claim it.
                    Self.voiceTurns.remove(text)
                    self.refreshSpeakArmed()
                }
                completion(refusal == nil)
            }
        }
    }

    // MARK: - Delivery refusals

    /// Show why a dictation was not transcribed, typed or sent: the overlay's status line for
    /// `DeliveryRefusal.overlaySeconds`, and `error` (Settings → Dictation, Diagnostics).
    /// `kept`: whether its text is in Recent Dictations.
    private func refuse(_ refusal: DeliveryRefusal, kept: Bool = true) {
        showProblem(refusal.status(kept: kept))
    }

    /// The user asked for English and got what was said, which is typed by now, and perhaps sent.
    private func tellTypedAsSpoken(_ text: String) {
        guard typedAsSpoken, translateToEnglish, !text.isEmpty, !showsDeliveryRefusal else { return }
        showProblem(TranslationModelText.typedAsSpoken)
    }

    private func showProblem(_ message: String) {
        dispatchPrecondition(condition: .onQueue(.main))
        error = message
        deliveryRefusal = message
        deliveryRefusalClear?.cancel()
        let clear = DispatchWorkItem { [weak self] in
            guard let self else { return }
            // Hands-free without a microphone goes on saying so: no key press would bring it up.
            self.deliveryRefusal = self.interactionMode == .handsFree ? self.microphoneProblem : nil
        }
        deliveryRefusalClear = clear
        DispatchQueue.main.asyncAfter(deadline: .now() + DeliveryRefusal.overlaySeconds, execute: clear)
    }

    /// The line now shown is about a delivery, not about a press that came too early: that one
    /// stays while the dictation before it is typed, and hides nothing wrong with it.
    private var showsDeliveryRefusal: Bool {
        deliveryRefusal != nil && deliveryRefusal != DeliveryRefusal.lastNotFinished.message
    }

    private func clearDeliveryRefusal() {
        deliveryRefusalClear?.cancel()
        deliveryRefusalClear = nil
        if deliveryRefusal != nil { deliveryRefusal = nil }
    }

    /// The microphone could not be opened, or (nil) it is open again.
    private func showMicrophoneProblem(_ problem: String?) {
        dispatchPrecondition(condition: .onQueue(.main))
        let before = microphoneProblem
        microphoneProblem = problem
        if let problem {
            // In hands-free, what happened to the last dictation is read first.
            let showsOther = deliveryRefusal != nil && deliveryRefusal != before
            if problem == MicrophoneInput.notAllowed, interactionMode == .holdToTalk {
                // Each shortcut with the trigger key would say it too, to somebody who may only
                // want replies read aloud.
                tellNotRecording(after: HoldTiming.dictationFrom, problem)
            } else if interactionMode != .handsFree || !showsOther {
                showProblem(problem)
            }
        } else if let before {
            if error == before { error = nil }
            if deliveryRefusal == before { clearDeliveryRefusal() }
        }
    }

    /// Whether `pid` is a running app that has not been told to quit and finished.
    private static func isAlive(_ pid: pid_t) -> Bool {
        guard let app = NSRunningApplication(processIdentifier: pid) else { return false }
        return !app.isTerminated
    }

    /// Whether a key event posted now reaches `pid` (`DeliveryRoute.keysReach`).
    private static func keysReach(_ pid: pid_t) -> Bool {
        DeliveryRoute.keysReach(pid, front: NSWorkspace.shared.frontmostApplication?.processIdentifier,
                                inUse: isInUse, isAlive: isAlive)
    }

    /// Open Whisperer follows a menu of its own or the pointer: AppKit runs the main run loop in this mode
    /// for as long, and the main queue, which the typing runs on, is served in it.
    private static var isInUse: Bool { RunLoop.main.currentMode == .eventTracking }

    /// Calls back on main once keys reach `pid`, after 1 s at most (looking every 50 ms), or as
    /// soon as it has quit: `activate()` is asynchronous and the fixed 0.25 s before typing is
    /// not a promise. It only waits: whether the keys may be typed is up to `postKey`.
    private static func whenFrontmost(_ pid: pid_t, completion: @escaping () -> Void) {
        func check(_ triesLeft: Int) {
            if keysReach(pid) || triesLeft == 0 || (pid != 0 && !isAlive(pid)) { completion(); return }
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.05) { check(triesLeft - 1) }
        }
        check(20)
    }

    /// Press one key, or type `text` with it. The only place that posts key events: they go to
    /// whatever app is in front, so each one is posted only while that is the target.
    private static func postKey(_ key: CGKeyCode, text: [UInt16] = [], to pid: pid_t) -> DeliveryRoute.KeyPost {
        guard keysReach(pid) else { return .notInFront }
        // Posting needs a permission (Apple's CGEvent.h: `CGPreflightPostEventAccess`, "event
        // synthesizing access"), and `post` returns nothing: a text that went nowhere would count as
        // typed. What macOS does with an event posted without it was not measured. The same question
        // `insertViaAccessibility` asks, here once for each piece: the permission can be taken away in
        // the middle of a text.
        guard AXIsProcessTrusted() else { return .notAllowed }
        guard let down = CGEvent(keyboardEventSource: nil, virtualKey: key, keyDown: true),
              let up = CGEvent(keyboardEventSource: nil, virtualKey: key, keyDown: false) else { return .failed }
        if !text.isEmpty {
            down.keyboardSetUnicodeString(stringLength: text.count, unicodeString: text)
            up.keyboardSetUnicodeString(stringLength: text.count, unicodeString: text)
        }
        // A new event carries the modifiers held at that moment. With Ctrl as the trigger key, pressed again
        // for the next sentence, each piece would arrive as Ctrl with a key, and Return as Ctrl with Return.
        down.flags = []
        up.flags = []
        // `HotkeyManager` sees them too, and must not take them for keys of the user's.
        down.setIntegerValueField(.eventSourceUserData, value: HotkeyStateMachine.ownKeyMark)
        up.setIntegerValueField(.eventSourceUserData, value: HotkeyStateMachine.ownKeyMark)
        down.post(tap: .cgSessionEventTap)
        up.post(tap: .cgSessionEventTap)
        return .posted
    }

    // MARK: - Auto-Focus Resolution

    /// Resolve the saved App Focus value against the running apps (`AutoFocusResolution`,
    /// Kit, tested). `.notRunning` must be refused by the caller, never typed elsewhere.
    private func resolveAutoFocus() -> AutoFocusResolution {
        let stored = try? String(contentsOf: Paths.autoFocusApp, encoding: .utf8)
        let running = NSWorkspace.shared.runningApplications.map {
            AutoFocusResolution.RunningApp(name: $0.localizedName, bundleID: $0.bundleIdentifier,
                                           bundleName: $0.bundleURL?.deletingPathExtension().lastPathComponent,
                                           pid: $0.processIdentifier)
        }
        return AutoFocusResolution.resolve(stored: stored, running: running)
    }

    /// The name to show for an App Focus target that is not running: the installed app's
    /// display name for a bundle-id pick (falling back to the id), the saved name otherwise.
    private static func displayName(of target: FocusTarget) -> String {
        switch target {
        case .name(let name):
            return name
        case .bundleID(let bid):
            if let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: bid) {
                let name = FileManager.default.displayName(atPath: url.path)
                return name.hasSuffix(".app") ? String(name.dropLast(4)) : name
            }
            return bid
        }
    }

    // MARK: - AXUIElement Text Insertion

    /// Seconds the focused-element read may block the main thread (set on the app element).
    private static let focusedElementReadTimeout: Float = 2.0

    /// Attempts to insert `text` at the cursor position in the app with the given PID.
    /// Must be called on the main thread.
    /// Returns true on success.
    private func insertViaAccessibility(_ text: String, pid: pid_t) -> Bool {
        dispatchPrecondition(condition: .onQueue(.main))

        // Verify Accessibility permission is actually granted before any AX calls.
        // Pass false so we don't trigger the system prompt here (should already be granted).
        let opts = [kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String: false]
        guard AXIsProcessTrustedWithOptions(opts as CFDictionary) else {
            os_log(.default, log: dictLog, "AX: process not trusted (permission not granted)")
            return false
        }

        let appElement = AXUIElementCreateApplication(pid)
        // Bound the first call only. Every AX call here runs on the main thread, and an app
        // that hangs (beach ball) held it for the system default, about 6 s, before this
        // read failed. The timeout is set on the app element alone, and macOS applies it to
        // that object only, so the focused element's write and read-back keep the default:
        // a write that times out but lands later counts as failed, and the CGEvent fallback
        // would then type the text a second time (#49).
        AXUIElementSetMessagingTimeout(appElement, Self.focusedElementReadTimeout)

        // Get the focused UI element within that specific app.
        var focusedValue: AnyObject?
        let focusErr = AXUIElementCopyAttributeValue(
            appElement,
            kAXFocusedUIElementAttribute as CFString,
            &focusedValue
        )
        guard focusErr == .success, let focused = focusedValue else {
            os_log(.default, log: dictLog, "AX: no focused element for PID %d (err=%d)", pid, focusErr.rawValue)
            return false
        }
        // CFTypeID check: AXUIElementCopyAttributeValue returns AnyObject (CFTypeRef).
        // Direct `as? AXUIElement` always succeeds for CF types, so compare CFTypeIDs.
        guard CFGetTypeID(focused as CFTypeRef) == AXUIElementGetTypeID() else {
            os_log(.default, log: dictLog, "AX: focused element is not AXUIElement for PID %d", pid)
            return false
        }
        let element = focused as! AXUIElement

        // Baseline for verifying that a write actually landed (#49). nil means unreadable,
        // which is different from empty — `AXInsertionCheck` trusts the write in that case.
        let valueBefore = Self.readAXValue(element)

        // Strategy A: kAXSelectedTextAttribute — replaces current selection / inserts at cursor.
        // Works for NSTextField, NSTextView, and most native AppKit fields.
        var isSettable: DarwinBoolean = false
        let settableErr = AXUIElementIsAttributeSettable(
            element,
            kAXSelectedTextAttribute as CFString,
            &isSettable
        )

        if settableErr == .success && isSettable.boolValue {
            let setErr = AXUIElementSetAttributeValue(
                element,
                kAXSelectedTextAttribute as CFString,
                text as CFString
            )
            if setErr == .success {
                if AXInsertionCheck.didInsert(before: valueBefore,
                                              after: Self.readAXValue(element),
                                              inserted: text) {
                    os_log(.default, log: dictLog, "AX: StrategyA success for PID %d", pid)
                    return true
                }
                // Do NOT fall through to Strategy B here. B would take a fresh baseline
                // from the same element, so if A's write actually landed and only the
                // read-back lied, B would insert the text a second time. CGEvent typing is
                // the safe universal path. (#49's iTerm2 case never reaches this: there
                // StrategyA is not settable, so it never ran.)
                os_log(.default, log: dictLog,
                       "AX: StrategyA reported success but the value did not change for PID %d — falling back to CGEvent", pid)
                return false
            } else {
                os_log(.default, log: dictLog, "AX: StrategyA set failed (err=%d)", setErr.rawValue)
            }
        } else {
            os_log(.default, log: dictLog, "AX: StrategyA not settable (settableErr=%d, settable=%d)", settableErr.rawValue, isSettable.boolValue ? 1 : 0)
        }

        // Strategy B: kAXValueAttribute — works for some single-line fields that don't
        // expose kAXSelectedTextAttribute as settable but do expose kAXValue.
        var valueSettable: DarwinBoolean = false
        AXUIElementIsAttributeSettable(element, kAXValueAttribute as CFString, &valueSettable)

        if valueSettable.boolValue {
            // Read existing value so we can append rather than replace
            var existingValue: AnyObject?
            AXUIElementCopyAttributeValue(
                element,
                kAXValueAttribute as CFString,
                &existingValue
            )
            let existing = (existingValue as? String) ?? ""

            // Get insertion point to insert at cursor position
            var rangeValue: AnyObject?
            var insertionIndex = (existing as NSString).length
            if AXUIElementCopyAttributeValue(
                element,
                kAXSelectedTextRangeAttribute as CFString,
                &rangeValue
            ) == .success, let rv = rangeValue {
                var cfRange = CFRangeMake(0, 0)
                if CFGetTypeID(rv as CFTypeRef) == AXValueGetTypeID(),
                   AXValueGetValue(rv as! AXValue, .cfRange, &cfRange) {
                    insertionIndex = cfRange.location
                }
            }

            let nsExisting = existing as NSString
            let safeIndex = min(insertionIndex, nsExisting.length)
            // Use NSString for insertion to stay in UTF-16 space (matches CFRange)
            let nsNew = nsExisting.replacingCharacters(
                in: NSRange(location: safeIndex, length: 0),
                with: text
            )

            let setErr = AXUIElementSetAttributeValue(
                element,
                kAXValueAttribute as CFString,
                nsNew as CFString
            )
            if setErr == .success {
                // A `.success` here means the app accepted the message, not that it applied it:
                // iTerm2 accepts this write and discards it, which made us report success and
                // skip the CGEvent fallback that works there (#49). Read it back and only
                // believe the write if the element actually changed.
                guard AXInsertionCheck.didInsert(before: valueBefore,
                                                 after: Self.readAXValue(element),
                                                 inserted: text) else {
                    os_log(.default, log: dictLog,
                           "AX: StrategyB reported success but the value did not change for PID %d — falling back to CGEvent", pid)
                    return false
                }
                // Move cursor to end of inserted text (UTF-16 length)
                var newRange = CFRangeMake(safeIndex + (text as NSString).length, 0)
                if let axRange = AXValueCreate(.cfRange, &newRange) {
                    AXUIElementSetAttributeValue(
                        element,
                        kAXSelectedTextRangeAttribute as CFString,
                        axRange
                    )
                }
                os_log(.default, log: dictLog, "AX: StrategyB success for PID %d", pid)
                return true
            }
            os_log(.default, log: dictLog, "AX: StrategyB set failed (err=%d)", setErr.rawValue)
        }

        return false
    }

    /// `kAXValue` as a String, or nil when the element has no readable string value. The nil
    /// case matters: `AXInsertionCheck` treats "couldn't read" as unverifiable and trusts the
    /// write, where "" would be a baseline it could wrongly compare against.
    private static func readAXValue(_ element: AXUIElement) -> String? {
        var value: AnyObject?
        guard AXUIElementCopyAttributeValue(element, kAXValueAttribute as CFString, &value) == .success
        else { return nil }
        return value as? String
    }

    // MARK: - CGEvent Unicode Typing

    /// Types `text` by posting CGEvent keystrokes with `keyboardSetUnicodeString`, no clipboard
    /// involvement: each piece is a key-down/key-up pair. When it goes on, where it stops and what is
    /// said about it is up to `DeliveryRoute.type` (Kit, tested).
    private func typeViaUnicodeEvents(_ text: String, to pid: pid_t,
                                      completion: @escaping (DeliveryRoute.Typing) -> Void) {
        DeliveryRoute.type(text, post: { Self.postKey(0, text: $0, to: pid) },
                           // Small delay between pieces to let the target app process input (#22)
                           wait: { DispatchQueue.main.asyncAfter(deadline: .now() + 0.003, execute: $0) },
                           completion: completion)
    }

    // MARK: - Language

    private func readLanguage() -> String? {
        // Translate mode always auto-detects. The stored `stt_language` is *overridden*, not
        // rewritten, so unticking restores the user's pinned choice with no restore logic and
        // no way to get wedged on `auto` after a crash. Translation exists for conversations
        // the user cannot follow — the spoken language is often unknown and frequently mixed —
        // and, decisively, `stt_language` defaults to `en`, which is the exact pairing that
        // produced mangled output. Overriding makes that state unreachable.
        // Costs ~0.2 s versus a pinned language, with identical text (measured 2026-09-29).
        // Also while the translation model is still on its way: what is typed as spoken then is in
        // the same languages.
        if readTranslate() { return nil }
        let path = Paths.sttLanguage.path
        guard let content = try? String(contentsOfFile: path, encoding: .utf8) else { return nil }
        let lang = content.trimmingCharacters(in: .whitespacesAndNewlines)
        return lang.isEmpty || lang == "auto" ? nil : lang
    }

    /// "Translate to English" — presence of the flag file means on, like auto-submit.
    private func readTranslate() -> Bool {
        FileManager.default.fileExists(atPath: Paths.sttTranslate.path)
    }
}
