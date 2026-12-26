import Foundation
import Combine
import Network
import OpenWhispererKit

/// Hosts the in-process native TTS: `TTSEngines` (Pocket TTS, the only engine since 3 Nov 2026)
/// behind a tiny embedded HTTP server (`TTSHTTPServer`) on :8000. Ported from the former out-of-process Python
/// `unified_server.py` (now deleted). STT is native in-app (`SpeechTranscriber`) and needs no server.
class ServerManager: ObservableObject {
    @Published var status: VoiceServerStatus = .stopped
    /// Edited in Settings → Advanced unless the server is starting or running; committed (stored + agents re-pointed) only
    /// once the server has actually bound it — see `startAll()`.
    @Published var port: Int = TTSPort.stored
    /// Computed, never stored: "Translate to English" swaps the checkpoint, and a value
    /// captured at init would describe whichever model happened to be active at launch.
    var sttModel: String { SpeechTranscriber.activeChoice.displayName }  // native WhisperKit
    /// Computed, like `sttModel`: the language model the selected voice speaks on ("Pocket TTS, English").
    var ttsModel: String {
        "Pocket TTS, \(PocketReadiness.languageName(selectedVoice.model.language))"
    }
    /// Why the server does not run, as the user reads it. Empty unless `status` is `.error`.
    @Published var lastError: String = ""

    /// Each Pocket model's state, by model name, kept current from `PocketSpeaker`'s board. The
    /// server is "Running" once its port is bound; whether replies are spoken is this (owner,
    /// 3 Nov 2026: no other voice stands in while a model downloads, fails or rests).
    @Published private(set) var voiceModelStates: [String: PocketModelState] = [:]
    /// Each voice's own file's state, by voice id; none until a fetch or check of it has ended.
    @Published private(set) var voiceFileStates: [String: PocketModelState] = [:]

    /// The voice chosen in Settings (`tts_voice`; Heart when unset), as Pocket speaks it.
    var selectedVoice: PocketVoice {
        TTSVoiceRouter.voice(for: (try? String(contentsOf: Paths.ttsVoice, encoding: .utf8)) ?? "")
    }

    /// The state of `model`.
    func state(of model: PocketModel) -> PocketModelState {
        (voiceModelStates[model.name] ?? tts.status.state(of: model)).asOf(Date())
    }

    private func fileState(of voice: PocketVoice) -> PocketModelState {
        (voiceFileStates[voice.id] ?? .ready).asOf(Date())
    }

    /// The state of `id`'s voice, its model and its own file (the selected voice's when nil).
    func voiceState(for id: String? = nil) -> PocketModelState {
        let voice = id.map { TTSVoiceRouter.voice(for: $0) } ?? selectedVoice
        return PocketReadiness.voiceState(model: state(of: voice.model), file: fileState(of: voice), server: status)
    }

    /// "English voice model: downloading, 120 of 219 MB" for `id`'s voice (the selected one when nil).
    func voiceStatusLine(for id: String? = nil) -> String {
        let voice = id.map { TTSVoiceRouter.voice(for: $0) } ?? selectedVoice
        return PocketReadiness.statusLine(for: voice, model: state(of: voice.model), file: fileState(of: voice), now: Date())
    }

    private let tts = TTSEngines()
    /// In-process TTS playback (Phase 3). Shared with `DictationManager` (via `AppDelegate`) for
    /// instant barge-in, and with `TTSHTTPServer` to serve `/v1/audio/play`.
    let playback: TTSPlaybackController
    private var httpServer: TTSHTTPServer?
    /// `.running` needs both: the listener reached `.ready` AND the TTS side has started. Either
    /// alone used to flip the status — a dead listener read as "Running". Pocket's model is
    /// fetched in the background, so the TTS side is up as soon as that fetch is started.
    private var listenerReady = false
    private var ttsReady = false
    /// Which `startAll` a late listener/prepare callback belongs to; a stale one is ignored.
    private var startGeneration = 0
    /// Reads the voice states again when a resting model's pause is over (`lookAgainAfterRest`).
    private var restEnd: DispatchWorkItem?

    init() {
        playback = TTSPlaybackController(tts: tts)
        // The board calls from whatever thread changed it; the published dictionary changes on main.
        let manager = WeakManager(self)
        tts.status.onChange {
            DispatchQueue.main.async { manager.value?.refreshVoiceStates() }
        }
        refreshVoiceStates()
    }

    private func refreshVoiceStates() {
        voiceModelStates = Dictionary(uniqueKeysWithValues: PocketTTS.models.map { ($0.name, tts.status.state(of: $0)) })
        voiceFileStates = tts.status.fileStates
        lookAgainAfterRest()
    }

    /// The board announces only changes, and a rest that ends is none: without a second look the
    /// menubar's warning stayed until something else redrew it. By the wall clock, as the rest is
    /// counted: a Mac asleep meanwhile looks again as it wakes.
    private func lookAgainAfterRest() {
        restEnd?.cancel()
        restEnd = nil
        guard let until = PocketModelState.nextRestEnd(voiceModelStates.values) else { return }
        let look = DispatchWorkItem { [weak self] in self?.refreshVoiceStates() }
        restEnd = look
        DispatchQueue.main.asyncAfter(wallDeadline: .now() + until.timeIntervalSinceNow, execute: look)
    }

    /// Start the embedded server and the TTS model's background fetch. `.starting` until the
    /// listener is bound, then `.running`; `.error` (with `lastError`) on a bind failure, and when
    /// the server dies later.
    func startAll() {
        let work = { [self] in
            guard httpServer == nil else { return }
            Paths.ensureDirectories()
            status = .starting
            lastError = ""
            listenerReady = false
            ttsReady = false
            startGeneration += 1
            let generation = startGeneration
            let requestedPort = port

            let server = TTSHTTPServer(port: UInt16(requestedPort), tts: tts, playback: playback)
            do {
                // `start` throws only for bad parameters; the bind is asynchronous and reports
                // through the callback. Nothing is committed until the listener is `.ready`.
                try server.start(bound: { [weak self] result in
                    DispatchQueue.main.async {
                        guard let self, generation == self.startGeneration else { return }
                        switch result {
                        case .success:
                            self.listenerReady = true
                            // NOW this is the port: store it and re-point every connected agent.
                            // Done here rather than as the field is edited, which would rewrite
                            // four agents' configs on every keystroke ("1800" on the way to "18000").
                            if requestedPort != TTSPort.stored {
                                TTSPort.store(requestedPort)
                                ConfigManager.reapplyConnectedAgents()
                            }
                            self.settleStatus()
                        case .failure(let error):
                            // Port in use, most likely. The stored port and the agents' configs
                            // are untouched, so a relaunch comes back on the last good port.
                            self.httpServer?.stop()
                            self.httpServer = nil
                            self.fail(port: requestedPort, error)
                        }
                    }
                }, died: { [weak self] error in
                    DispatchQueue.main.async {
                        guard let self, generation == self.startGeneration else { return }
                        self.serverDied(port: requestedPort, error)
                    }
                })
                httpServer = server
            } catch {
                fail(port: requestedPort, error)
                return
            }

            // Pocket's model is fetched in the background and never blocks the server; until it
            // is ready, lines are not spoken (owner, 3 Nov 2026: no other voice stands in).
            tts.prepare()
            ttsReady = true
            settleStatus()
        }
        if Thread.isMainThread { work() } else { DispatchQueue.main.async(execute: work) }
    }

    private func fail(port: Int, _ error: Error) {
        var inUse = false
        if case .posix(.EADDRINUSE)? = error as? NWError { inUse = true }
        lastError = VoiceServerStatus.startFailure(port: port, inUse: inUse, reason: error.localizedDescription)
        status = .error
        NSLog("TTS server failed to start: \(error)")
    }

    /// The server failed after it had started: no agent reaches `speak` until it is started again
    /// (Try Again in General, Start Server in Advanced).
    private func serverDied(port: Int, _ error: Error) {
        httpServer?.stop()
        httpServer = nil
        listenerReady = false
        lastError = VoiceServerStatus.runFailure(port: port, reason: error.localizedDescription)
        status = .error
        NSLog("TTS server stopped by itself: \(error)")
    }

    /// `.running` only once both halves are up; a failure has already set `.error` and wins.
    private func settleStatus() {
        guard status == .starting, listenerReady, ttsReady else { return }
        status = .running
    }

    /// Stop the embedded server. In-process, so there is no child process to reap — stop is
    /// immediate (the `synchronous` flag is retained for call-site compatibility).
    func stopAll(synchronous: Bool = false) {
        startGeneration += 1   // a late callback from the stopped server must not revive it
        httpServer?.stop()
        httpServer = nil
        listenerReady = false
        ttsReady = false
        lastError = ""
        status = .stopped
    }

    /// Start fetching the model a newly chosen voice speaks on (Settings → Voice), so choosing
    /// German jane starts its ~227 MB download at once rather than at the first German line.
    func prepareVoice(_ id: String) {
        tts.prepare(voice: id)
        refreshVoiceStates()
    }

    /// Settings' "Try Again": load the selected voice's model and file now, whatever the wait after a
    /// failed fetch or the rest after failed lines says.
    func retryVoice() {
        tts.retry()
    }

    /// Whether the server's port answers. `answer` is called on the main thread.
    func probe(_ answer: @escaping (Bool) -> Void) {
        if isStaged { return answer(true) }
        ConfigManager.testTTS(port: port) { ok in DispatchQueue.main.async { answer(ok) } }
    }

    /// Set only by `stage`: what the views show is made up, and nothing is asked over the network.
    private var isStaged = false

    /// For the pictures of `--render-windows`: show a server and voice models in these states.
    /// Nothing is started, fetched or asked.
    func stage(_ status: VoiceServerStatus, failure: String = "", voice: PocketModelState) {
        isStaged = true
        self.status = status
        lastError = failure
        for model in PocketTTS.models { tts.status.set(voice, for: model) }
        refreshVoiceStates()
    }

    /// Settings → Advanced → Delete models. The voice forgets what it had checked before its files
    /// go, and a server that was on starts again, which fetches the selected voice again. So does one
    /// that had failed to start: its reason ("Port 8000 is used by another program.") must not
    /// disappear with the models. Returns whether it was started again.
    @MainActor
    func deleteModels() async -> Bool {
        let wasOn = status != .stopped
        stopAll()
        await playback.bargeIn()
        await tts.forgetFiles()
        ModelStorage.deleteAll()
        if wasOn { startAll() }
        return wasOn
    }
}

/// Lets the model board's listener, which may run on any thread, reach the manager without keeping it.
private final class WeakManager: @unchecked Sendable {
    weak var value: ServerManager?
    init(_ value: ServerManager) { self.value = value }
}

extension TTSPort {
    /// The port the server last bound — what every agent config must point at.
    static var stored: Int { parse(try? String(contentsOf: Paths.ttsPort, encoding: .utf8)) }

    /// Persist `port`; the default removes the file, so an install that never changed it has
    /// nothing new on disk.
    static func store(_ port: Int) {
        if port == defaultPort {
            try? FileManager.default.removeItem(at: Paths.ttsPort)
        } else {
            try? "\(port)".write(to: Paths.ttsPort, atomically: true, encoding: .utf8)
        }
    }
}
