import CryptoKit
import Foundation
import OpenWhispererKit
import Security

/// Pocket TTS in the app — see `PocketTTS` (Kit) for what it is and the measurements behind it.
///
/// One run of the bundled program per sentence, under `sandbox-exec`, its text on stdin and its WAV
/// on stdout. What each run reads is checked first:
///
/// - **the program**, against the app bundle's own code seal (`SecStaticCodeCheckValidity` with
///   nested code), before its first run and whenever its stamp changes. Build time checks it
///   against Kyutai's sha256; signing then rewrites its bytes, so at run time the seal is the pin
///   (review, 2026-10-29: "covered by the app signature" had been a claim, not a check);
/// - **every data file** (weights, tokenizer, voice), hashed and stamped through **one** file
///   descriptor — `fstat` before and after the hash, `lstat` of the path to tie them — and
///   re-checked whenever the stamp changes; a changed file is never run;
/// - **the config**, by its **content** before every run, not only its stamp.
///
/// What remains open, deliberately: between those checks and the program's own `open` of the same
/// paths, a process running as the same user could still swap a file. Closing that means handing
/// the program verified descriptors, which it has no option for; and a same-user process can
/// already change far more than this (the user's shell, the agents' configs). The checks are
/// defence in depth against accidents and drive-by tampering, not a boundary against the user.
///
/// **It never makes a reply wait for a model.** A model (~219 MB; English, or one of the six other
/// languages) is fetched in the background from `prepare(_:)` or the first line asked in it; until
/// it is ready, or whenever a run fails, `samples` throws and the line is **not spoken** — Pocket
/// TTS is the only engine since the owner's decision of 3 Nov 2026, and no other voice stands in
/// (before that, Kokoro said the line). A stock voice's own file (~6–7 MB) is the one thing waited
/// for, briefly (60 s at most), so choosing Jane and pressing ▶ plays Jane. Failed fetches back
/// off — 1, 5, 30 min — so a bad network can't start one on every sentence; a voice's failed
/// download never rests the other voices, and one model's failures never rest another's.
actor PocketSpeaker {
    enum Failure: Error, CustomStringConvertible {
        case noProgram, sealBroken, notReady, resting, changed(String), download(String), run(String)
        case nothingToSay, tooLong

        var description: String {
            switch self {
            case .noProgram: return "no bundled program (not a packaged app)"
            case .sealBroken: return "the app bundle's code seal doesn't hold"
            case .notReady: return "not ready yet (downloading, or waiting before trying again)"
            case .resting: return "resting after repeated failures"
            case .changed(let f): return "\(f) is not the pinned file"
            case .download(let why): return "download failed: \(why)"
            case .run(let why): return "run failed: \(why)"
            case .nothingToSay: return "no text"
            case .tooLong: return "more speech than one run may make"
            }
        }

        /// The text's fault, not the voice's: it never pauses the voice for the lines after it.
        var isAboutTheText: Bool {
            switch self {
            case .nothingToSay, .tooLong: return true
            default: return false
            }
        }
    }

    /// The program, inside the bundle. nil when not packaged (`swift run`): nothing is spoken.
    static var program: URL? {
        let url = Bundle.main.bundleURL.appendingPathComponent("Contents/Helpers/pocket-tts")
        return FileManager.default.isExecutableFile(atPath: url.path) ? url : nil
    }

    static var folder: URL { Paths.pocketFolder }
    /// A model's config, at the top of Pocket's folder (`english.yaml`, as 2.0.9, `german.yaml`, …).
    static func config(_ model: PocketModel) -> URL { folder.appendingPathComponent(model.configName) }
    static func weights(_ model: PocketModel) -> URL { folder.appendingPathComponent(model.weights.name) }
    static func tokenizer(_ model: PocketModel) -> URL { folder.appendingPathComponent(model.tokenizer.name) }

    /// Where a voice's file is: Heart in the bundle, the stock voices in Pocket's folder.
    static func location(of voice: PocketVoice) -> URL? {
        if voice.bundled {
            return Bundle.main.resourceURL?.appendingPathComponent("pocket").appendingPathComponent(voice.file.name)
        }
        return folder.appendingPathComponent(voice.file.name)
    }

    /// Whether a voice can speak without a download — the picker's dot and `list_voices`.
    /// Heart ships with the app; a stock voice once its file is on disk. (The English model is
    /// fetched at launch whichever English voice is chosen, so it doesn't count against one.) A
    /// six-language voice also needs its language's model (~219 MB), fetched only for it.
    nonisolated static func isCached(_ voice: PocketVoice) -> Bool {
        func present(_ url: URL?, _ bytes: Int) -> Bool {
            guard let url else { return false }
            return (try? FileManager.default.attributesOfItem(atPath: url.path)[.size] as? NSNumber)?.intValue == bytes
        }
        guard present(location(of: voice), voice.file.bytes) else { return false }
        guard voice.followsText else { return true }
        return present(weights(voice.model), voice.model.weights.bytes)
            && present(tokenizer(voice.model), voice.model.tokenizer.bytes)
    }

    /// Each model's state, readable at once from any thread (the `speak` handler reads it on the
    /// HTTP queue) and announced when it changes (Settings, Diagnostics).
    nonisolated let status = PocketStatus()

    /// Runs: three failures in a row rest that model's voices (English failing never rests German).
    private var health: [String: PocketHealth] = [:]
    /// Each model's fetch: one failure waits before the next try.
    private var modelBackoff: [String: PocketHealth] = [:]
    /// Each stock voice's fetch, on its own (by id: jane is a voice in seven languages): Jane failing
    /// to download never rests Heart.
    private var voiceBackoff: [String: PocketHealth] = [:]
    /// Files checked against their pin in this process, with the stamp they had then.
    private var checked: [String: FileStamp] = [:]
    /// The program's stamp when the bundle's seal last held.
    private var programStamp: FileStamp?
    /// What each model's config must say, byte for byte, by model name.
    private var expectedConfig: [String: String] = [:]
    private var modelReady: Set<String> = []
    private var modelTasks: [String: Task<Void, Error>] = [:]
    private var voiceTasks: [String: Task<URL, Error>] = [:]

    // MARK: - Model

    /// Fetch (once) and check a model, then write and read back the program's config for it.
    /// Concurrent callers share one attempt; a failed one is remembered (`modelBackoff`) and
    /// forgotten as a task, so the next call after the wait tries again.
    func prepare(_ model: PocketModel = PocketTTS.english) async throws {
        if modelReady.contains(model.name) { return }
        if let running = modelTasks[model.name] { return try await running.value }
        let task = Task { try await self.loadModel(model) }
        modelTasks[model.name] = task
        // The program's seal and the files are checked first; a download, if one is needed, says so.
        status.set(.checking, for: model)
        do {
            try await task.value
            guard modelTasks[model.name] == task else { throw CancellationError() }
            modelTasks[model.name] = nil
            modelBackoff[model.name] = nil
            // Lines that failed before this check say nothing about what it found.
            health[model.name] = nil
            status.set(.ready, for: model)
        } catch {
            // `forgetFiles` dropped this attempt; what it left behind says nothing about the next.
            guard modelTasks[model.name] == task else { throw CancellationError() }
            modelTasks[model.name] = nil
            if error is CancellationError {
                status.set(.notStarted, for: model)
            } else {
                var backoff = modelBackoff[model.name] ?? PocketHealth(failuresBeforeRest: 1)
                backoff.recordFailure(at: Date())
                modelBackoff[model.name] = backoff
                status.set(Self.state(after: error, retryAt: backoff.restingUntil), for: model)
            }
            throw error
        }
    }

    /// Settings' "Try Again": forget the waits after failed fetches and failed lines, then load the
    /// voice's model and file again (or, when the model is loaded and only resting, let the next
    /// line run).
    func retry(_ voice: PocketVoice) async {
        let model = voice.model
        modelBackoff[model.name] = nil
        health[model.name] = nil
        retryFile(of: voice)
        async let file: Void = prepareFile(of: voice)
        if modelReady.contains(model.name) {
            status.set(.ready, for: model)
        } else {
            try? await prepare(model)
        }
        await file
    }

    /// Settings' "Delete models" is about to delete every file here: stop what is being fetched and
    /// forget what was checked. Otherwise a deleted model still counts as ready, and the first
    /// reply after it is lost.
    func forgetFiles() async {
        let models = Array(modelTasks.values), voices = Array(voiceTasks.values)
        modelTasks = [:]
        voiceTasks = [:]
        for task in models { task.cancel() }
        for task in voices { task.cancel() }
        for task in models { _ = await task.result }
        for task in voices { _ = await task.result }
        checked = [:]
        expectedConfig = [:]
        modelReady = []
        modelBackoff = [:]
        voiceBackoff = [:]
        health = [:]
        status.forget()
    }

    /// Start fetching (and checking) `model` in the background unless it is ready, already on its
    /// way, or waiting after a failed try — the same rule a line follows, so asking for a model on
    /// every `speak` call can't start a download on every call.
    func fetchIfIdle(_ model: PocketModel) {
        guard Self.program != nil, !modelReady.contains(model.name), modelTasks[model.name] == nil,
              modelBackoff[model.name]?.isResting(at: Date()) != true else { return }
        Task { try? await self.prepare(model) }
    }

    /// The same for a voice: its model, and its own file when that failed before.
    func fetchIfIdle(_ voice: PocketVoice) {
        fetchIfIdle(voice.model)
        if status.fileState(of: voice).isProblem { Task { await self.prepareFile(of: voice) } }
    }

    /// The state a failed fetch, check or run leaves a model in.
    private static func state(after error: Error, retryAt: Date?) -> PocketModelState {
        switch error {
        case Failure.noProgram: return .unavailable(reason: "not a packaged app")
        case Failure.sealBroken: return .unavailable(reason: "the app's code seal doesn't hold")
        case let urlError as URLError: return .failed(reason: reason(urlError.localizedDescription), retryAt: retryAt)
        default: return .failed(reason: reason(String(describing: error)), retryAt: retryAt)
        }
    }

    /// A reason fit for "failed (…)": one line, at most 120 characters, no closing period.
    private static func reason(_ text: String) -> String {
        String(text.split(whereSeparator: \.isNewline).first ?? "").prefix(120)
            .trimmingCharacters(in: CharacterSet(charactersIn: ". "))
    }

    private func loadModel(_ model: PocketModel) async throws {
        _ = try await verifiedProgram()
        let config = Self.config(model)
        try FileManager.default.createDirectory(at: Self.folder, withIntermediateDirectories: true,
                                                attributes: [.posixPermissions: 0o700])
        let total = PocketReadiness.totalBytes(model)
        let weights = try await checkedFile(model.weights, at: Self.weights(model), session: Self.modelSession,
                                            report: .init(model: model, offset: 0, total: total, status: status))
        let tokenizer = try await checkedFile(model.tokenizer, at: Self.tokenizer(model), session: Self.modelSession,
                                              report: .init(model: model, offset: Int64(model.weights.bytes), total: total,
                                                            status: status))
        let text = model.configText(weights: Self.real(weights).path, tokenizer: Self.real(tokenizer).path)
        try Data(text.utf8).write(to: config, options: .atomic)
        try FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: config.path)
        // Read it back and stamp the bytes read — not whatever is at the path a moment later.
        guard let stamp = Self.stampIfContent(of: config, equals: text) else { throw Failure.changed(model.configName) }
        checked[config.path] = stamp
        expectedConfig[model.name] = text
        modelReady.insert(model.name)
        NSLog("Pocket TTS: \(model.name) model ready")
    }

    /// The program, provided the bundle's seal holds — checked again whenever its stamp changes.
    private func verifiedProgram() async throws -> URL {
        guard let program = Self.program else { throw Failure.noProgram }
        let before = FileStamp.of(program)
        if let before, before == programStamp { return program }
        let intact = await Task.detached(priority: .utility) { Self.bundleSealIntact() }.value
        guard intact, let before, FileStamp.of(program) == before else {
            programStamp = nil
            throw Failure.sealBroken
        }
        programStamp = before
        let start = try? await PocketProcess.run(
            PocketTTS.firstStartArguments(
                program: Self.real(program).path, pocketFolder: Self.real(Self.folder).path,
                app: Self.real(Bundle.main.bundleURL).path,
                home: Self.real(FileManager.default.homeDirectoryForCurrentUser).path),
            environment: PocketTTS.environment(pocketFolder: Self.real(Self.folder).path),
            input: Data(), seconds: PocketTTS.firstStartSeconds, maxOutput: 1 << 16)
        // Slow or failed, the voice is still tried: the lines themselves say whether it works.
        if start?.status != 0 { NSLog("Pocket TTS: the program's first start did not end well (\(start.map { $0.timedOut ? "timed out" : "exit \($0.status)" } ?? "not run"))") }
        return program
    }

    // MARK: - Voices

    /// The checked file of `voice`, downloading a stock voice's first (60 s at most). Concurrent
    /// callers share the fetch; a failed one waits before the next try, for this voice only.
    private func voiceFile(_ voice: PocketVoice) async throws -> URL {
        guard let url = Self.location(of: voice) else { throw Failure.changed(voice.file.name) }
        if isUnchanged(url) { return url }
        if voiceBackoff[voice.id]?.isResting(at: Date()) == true { throw Failure.notReady }
        if let running = voiceTasks[voice.id] { return try await running.value }
        let task = Task { try await self.checkedFile(voice.file, at: url, canDownload: !voice.bundled, session: Self.voiceSession) }
        voiceTasks[voice.id] = task
        do {
            let checkedURL = try await task.value
            guard voiceTasks[voice.id] == task else { throw CancellationError() }
            voiceTasks[voice.id] = nil
            voiceBackoff[voice.id] = nil
            status.setFile(.ready, of: voice)
            return checkedURL
        } catch {
            guard voiceTasks[voice.id] == task else { throw CancellationError() }
            voiceTasks[voice.id] = nil
            if !(error is CancellationError) {
                var backoff = voiceBackoff[voice.id] ?? PocketHealth(failuresBeforeRest: 1)
                backoff.recordFailure(at: Date())
                voiceBackoff[voice.id] = backoff
                status.setFile(Self.state(after: error, retryAt: backoff.restingUntil), of: voice)
            }
            throw error
        }
    }

    /// Fetch and check a voice's own file before its first line. A failure is on the board.
    func prepareFile(of voice: PocketVoice) async {
        guard Self.program != nil else { return }
        _ = try? await voiceFile(voice)
    }

    /// Someone asks for this voice by hand: forget the wait after a failed fetch of its file.
    func retryFile(of voice: PocketVoice) {
        voiceBackoff[voice.id] = nil
    }

    // MARK: - Speaking

    /// One sentence in `voice`, as 24 kHz samples at the voice's gain. Throws whenever Pocket can't
    /// say it, and then the line is not spoken (owner, 3 Nov 2026: no other voice stands in).
    /// `CancellationError` (barge-in) kills the run and is not counted as a failure. Only a failed
    /// *run* counts toward resting a model: a missing model or voice file is a download's business,
    /// with its own backoff.
    func samples(_ text: String, voice: PocketVoice) async throws -> [Float] {
        guard Self.program != nil else { throw Failure.noProgram }
        let spoken = PocketText.spoken(text, language: voice.language)
        guard !spoken.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { throw Failure.nothingToSay }
        let model = voice.model
        let now = Date()
        guard health[model.name]?.isResting(at: now) != true else { throw Failure.resting }
        guard modelReady.contains(model.name) else {
            // Never wait for a model inside a reply: start (or join) the fetch; this line is not spoken.
            fetchIfIdle(model)
            throw Failure.notReady
        }

        let voiceURL: URL
        do {
            voiceURL = try await voiceFile(voice)
        } catch {
            if error is CancellationError || Task.isCancelled { throw CancellationError() }
            NSLog("Pocket TTS (\(voice.id)): voice not available (\(error)); this line is not spoken")
            throw error
        }

        do {
            let program = try await verifiedProgram()
            try modelUnchanged(model)
            try unchanged(voiceURL)
            let argv = PocketTTS.arguments(
                program: Self.real(program).path, config: Self.real(Self.config(model)).path, voice: Self.real(voiceURL).path,
                pocketFolder: Self.real(Self.folder).path, app: Self.real(Bundle.main.bundleURL).path,
                home: Self.real(FileManager.default.homeDirectoryForCurrentUser).path)
            let result = try await PocketProcess.run(
                argv, environment: PocketTTS.environment(pocketFolder: Self.real(Self.folder).path),
                input: Data(spoken.utf8), seconds: PocketTTS.runSeconds(for: spoken), maxOutput: PocketTTS.maxOutputBytes)
            if result.timedOut { throw Failure.run("past its \(Int(PocketTTS.runSeconds(for: spoken))) s limit") }
            if result.tooLarge { throw Failure.tooLong }
            guard result.status == 0, !result.signalled else { throw Failure.run("exit \(result.status)") }
            let samples = try PocketWAV.samples(fromWAV: result.output, gainDB: voice.gainDB)
            health[model.name] = nil
            if modelReady.contains(model.name) { status.set(.ready, for: model) }
            return samples
        } catch {
            if error is CancellationError || Task.isCancelled { throw CancellationError() }
            if (error as? Failure)?.isAboutTheText == true {
                NSLog("Pocket TTS (\(voice.id)): \(error); this line is not spoken")
                throw error
            }
            var runs = health[model.name] ?? PocketHealth()
            runs.recordFailure(at: Date())
            health[model.name] = runs
            if case Failure.sealBroken = error {
                // Not ready any more, so the next reply has the seal checked again (`fetchIfIdle`):
                // it also fails for a moment while the app is being replaced on disk.
                modelReady.remove(model.name)
                status.set(Self.state(after: error, retryAt: nil), for: model)
            } else if case Failure.changed = error, !modelReady.contains(model.name) {
                status.set(.failed(reason: "a file changed; checking it again", retryAt: nil), for: model)
            } else if let until = runs.restingUntil, runs.isResting(at: Date()) {
                status.set(.resting(until: until), for: model)
            }
            // Metadata only — the text is the user's conversation and NSLog lands in system logs.
            NSLog("Pocket TTS (\(voice.id)): \(error); this line is not spoken\(runs.isResting(at: Date()) ? ", resting" : "")")
            throw error
        }
    }

    // MARK: - Files

    /// `file` at `url`, checked against its pin (downloaded first when missing and allowed). A file
    /// already checked and unchanged is not hashed again. One that is present but wrong is set aside
    /// once and fetched fresh; wrong again, refused.
    private func checkedFile(_ file: PocketFile, at url: URL, canDownload: Bool = true, session: URLSession,
                             report: FetchReport? = nil) async throws -> URL {
        if isUnchanged(url) { return url }
        let fm = FileManager.default
        if fm.fileExists(atPath: url.path) {
            report?.checking()
            if let stamp = try await Self.verified(url, file) {
                checked[url.path] = stamp
                return url
            }
            guard canDownload else { throw Failure.changed(file.name) }
            NSLog("Pocket TTS: \(file.name) is not the pinned file; fetching it again")
            try? fm.removeItem(at: url)
        }
        guard canDownload, let source = file.url else { throw Failure.changed(file.name) }
        report?.downloaded(0)
        try await Self.download(source, to: url, maxBytes: file.bytes + 1024, session: session,
                                progress: report.map { report in { @Sendable bytes in report.downloaded(bytes) } })
        report?.checking()
        guard let stamp = try await Self.verified(url, file) else {
            try? fm.removeItem(at: url)
            throw Failure.changed(file.name)
        }
        checked[url.path] = stamp
        return url
    }

    /// A model's files — weights, tokenizer, config — still exactly as checked, the config by its
    /// content too. Any one touched since makes the whole model un-ready, so the next line starts a
    /// fresh check in the background, and lines in it are not spoken meanwhile.
    private func modelUnchanged(_ model: PocketModel) throws {
        let config = Self.config(model)
        let files = [Self.weights(model), Self.tokenizer(model), config]
        let configHolds = expectedConfig[model.name].map { Self.stampIfContent(of: config, equals: $0) == checked[config.path] } ?? false
        for url in files where !isUnchanged(url) || (url == config && !configHolds) {
            for f in files { checked[f.path] = nil }
            modelReady.remove(model.name)
            throw Failure.changed(url.lastPathComponent)
        }
    }

    /// A voice file still exactly as checked; if not, it is checked again at its next use.
    private func unchanged(_ url: URL) throws {
        guard isUnchanged(url) else {
            checked[url.path] = nil
            throw Failure.changed(url.lastPathComponent)
        }
    }

    private func isUnchanged(_ url: URL) -> Bool {
        guard let stamp = checked[url.path] else { return false }
        return FileStamp.of(url) == stamp
    }

    /// The stamp of `url` if its bytes are `file`'s — size and sha256 — read through one descriptor
    /// whose `fstat` is the same before and after the hash and matches the path's `lstat`; nil if
    /// not. Off the actor: hashing 219 MB must not hold up a Heart line.
    private static func verified(_ url: URL, _ file: PocketFile) async throws -> FileStamp? {
        try await Task.detached(priority: .utility) { () throws -> FileStamp? in
            let handle = try FileHandle(forReadingFrom: url)
            defer { try? handle.close() }
            guard let before = FileStamp.of(fd: handle.fileDescriptor), before.size == Int64(file.bytes) else { return nil }
            var hasher = SHA256()
            while let chunk = try handle.read(upToCount: 1 << 20), !chunk.isEmpty { hasher.update(data: chunk) }
            let digest = hasher.finalize().map { String(format: "%02x", $0) }.joined()
            guard digest == file.sha256, FileStamp.of(fd: handle.fileDescriptor) == before, FileStamp.of(url) == before else {
                return nil
            }
            return before
        }.value
    }

    /// The stamp of `url` if it holds exactly `text`, read and stamped through one descriptor.
    private static func stampIfContent(of url: URL, equals text: String) -> FileStamp? {
        guard let handle = try? FileHandle(forReadingFrom: url) else { return nil }
        defer { try? handle.close() }
        guard let before = FileStamp.of(fd: handle.fileDescriptor),
              let bytes = try? handle.readToEnd(), bytes == Data(text.utf8),
              FileStamp.of(fd: handle.fileDescriptor) == before, FileStamp.of(url) == before else { return nil }
        return before
    }

    /// Whether the app bundle — program included, as nested code — still matches its signature.
    nonisolated static func bundleSealIntact() -> Bool {
        var code: SecStaticCode?
        guard SecStaticCodeCreateWithPath(Bundle.main.bundleURL as CFURL, SecCSFlags(), &code) == errSecSuccess,
              let code else { return false }
        let flags = SecCSFlags(rawValue: UInt32(kSecCSCheckNestedCode) | UInt32(kSecCSStrictValidate))
        let status = SecStaticCodeCheckValidity(code, flags, nil)
        if status != errSecSuccess { NSLog("Pocket TTS: the app bundle's seal check failed (OSStatus \(status)); nothing is spoken") }
        return status == errSecSuccess
    }

    /// A model: no bytes for 30 s is a failure, the whole file may take 30 minutes on a slow line.
    private static let modelSession = session(resourceTimeout: 1800)
    /// A stock voice (~6–7 MB) is waited for inside a reply, so it gets a minute, not the default week.
    private static let voiceSession = session(resourceTimeout: 60)

    private static func session(resourceTimeout: TimeInterval) -> URLSession {
        let config = URLSessionConfiguration.ephemeral
        config.timeoutIntervalForRequest = 30
        config.timeoutIntervalForResource = resourceTimeout
        config.waitsForConnectivity = false
        return URLSession(configuration: config)
    }

    /// https only, at most `maxBytes`, 200 only, into a `.part` beside the destination, then moved.
    /// `progress` hears the bytes received so far, about twice a second.
    private static func download(_ source: URL, to url: URL, maxBytes: Int, session: URLSession,
                                 progress: (@Sendable (Int64) -> Void)? = nil) async throws {
        guard source.scheme == "https" else { throw Failure.download("not https") }
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true,
                                                attributes: [.posixPermissions: 0o700])
        let watcher = DownloadWatcher()
        let ticker = progress.map { progress in
            Task.detached(priority: .utility) {
                while !Task.isCancelled {
                    progress(watcher.received)
                    try? await Task.sleep(nanoseconds: 500_000_000)
                }
            }
        }
        defer { ticker?.cancel() }
        let (temp, response) = try await session.download(from: source, delegate: watcher)
        defer { try? FileManager.default.removeItem(at: temp) }
        guard let http = response as? HTTPURLResponse, http.statusCode == 200 else {
            throw Failure.download("HTTP \((response as? HTTPURLResponse)?.statusCode ?? 0)")
        }
        let size = (try FileManager.default.attributesOfItem(atPath: temp.path)[.size] as? NSNumber)?.intValue ?? 0
        guard size <= maxBytes else { throw Failure.download("\(size) bytes, over its cap") }
        let part = url.appendingPathExtension("part")
        try? FileManager.default.removeItem(at: part)
        try FileManager.default.moveItem(at: temp, to: part)
        try? FileManager.default.removeItem(at: url)
        try FileManager.default.moveItem(at: part, to: url)
    }

    /// The real path — the sandbox matches real paths, and `/var` is really `/private/var`.
    /// `realpath`, never `resolvingSymlinksInPath`, which drops `/private`.
    static func real(_ url: URL) -> URL {
        guard let resolved = realpath(url.path, nil) else { return url }
        defer { free(resolved) }
        return URL(fileURLWithPath: String(cString: resolved))
    }
}

/// Each Pocket model's `PocketModelState`, by model name, and each voice's own file's, by voice id
/// (`.ready` until a fetch or check of it fails). A lock, not an actor: the `speak` handler
/// must read it at once on the HTTP queue. Until a model has a state of its own it is `.notStarted`
/// — or `.unavailable` when the app has no program to run (`swift run`).
final class PocketStatus: @unchecked Sendable {
    private let lock = NSLock()
    private var states: [String: PocketModelState] = [:]
    private var files: [String: PocketModelState] = [:]
    private var listener: (@Sendable () -> Void)?

    func state(of model: PocketModel) -> PocketModelState {
        if let state = lock.withLock({ states[model.name] }) { return state.asOf(Date()) }
        return PocketSpeaker.program == nil ? .unavailable(reason: "not a packaged app") : .notStarted
    }

    func set(_ state: PocketModelState, for model: PocketModel) {
        let listener: (@Sendable () -> Void)? = lock.withLock {
            guard states[model.name] != state else { return nil }
            states[model.name] = state
            return self.listener
        }
        listener?()
    }

    func fileState(of voice: PocketVoice) -> PocketModelState {
        lock.withLock { files[voice.id] } ?? .ready
    }

    /// The voices whose own file has a state, by voice id.
    var fileStates: [String: PocketModelState] { lock.withLock { files } }

    func setFile(_ state: PocketModelState, of voice: PocketVoice) {
        let listener: (@Sendable () -> Void)? = lock.withLock {
            guard (files[voice.id] ?? .ready) != state else { return nil }
            files[voice.id] = state
            return self.listener
        }
        listener?()
    }

    /// Every state back to the start: the files are gone.
    func forget() {
        let listener = lock.withLock { () -> (@Sendable () -> Void)? in
            states = [:]
            files = [:]
            return self.listener
        }
        listener?()
    }

    /// Called (on whatever thread changed it) after any state changes. One listener.
    func onChange(_ listener: @escaping @Sendable () -> Void) {
        lock.withLock { self.listener = listener }
    }
}

/// Where a model file's fetch reports to: its model's state, with this file's bytes counted after
/// the files before it (the weights, then the tokenizer).
struct FetchReport: Sendable {
    let model: PocketModel
    let offset: Int64
    let total: Int64
    let status: PocketStatus

    func downloaded(_ bytes: Int64) { status.set(.downloading(received: offset + bytes, total: total), for: model) }
    func checking() { status.set(.checking, for: model) }
}

/// Holds the download's task as soon as `URLSession` creates it, so its byte count can be read.
private final class DownloadWatcher: NSObject, URLSessionTaskDelegate, @unchecked Sendable {
    private let lock = NSLock()
    private var task: URLSessionTask?

    func urlSession(_ session: URLSession, didCreateTask task: URLSessionTask) {
        lock.withLock { self.task = task }
    }

    var received: Int64 { lock.withLock { max(0, task?.countOfBytesReceived ?? 0) } }
}

/// A file's identity as `stat` sees it: a checked file whose stamp still matches is the file that
/// was checked.
struct FileStamp: Equatable, Sendable {
    let device: Int64, inode: UInt64, size: Int64, modified: Int64, changed: Int64

    /// The path itself (not a link), and only a regular file.
    static func of(_ url: URL) -> FileStamp? {
        var info = stat()
        guard lstat(url.path, &info) == 0 else { return nil }
        return from(info)
    }

    /// An open descriptor — the bytes actually read.
    static func of(fd: Int32) -> FileStamp? {
        var info = stat()
        guard fstat(fd, &info) == 0 else { return nil }
        return from(info)
    }

    private static func from(_ info: stat) -> FileStamp? {
        guard (info.st_mode & S_IFMT) == S_IFREG else { return nil }
        return FileStamp(device: Int64(info.st_dev), inode: UInt64(info.st_ino), size: Int64(info.st_size),
                         modified: Int64(info.st_mtimespec.tv_sec) * 1_000_000_000 + Int64(info.st_mtimespec.tv_nsec),
                         changed: Int64(info.st_ctimespec.tv_sec) * 1_000_000_000 + Int64(info.st_ctimespec.tv_nsec))
    }
}

/// Runs one program to completion: exactly `environment`, `input` on stdin, stdout read to its end
/// (stderr to /dev/null — the program's log could name the text), SIGKILL after `seconds` or as soon
/// as stdout passes `maxOutput`, and SIGKILL on task cancellation (barge-in). Ported from Estia's
/// `runProgram`; verified 2026-10-29: cancel kills within 20 ms, timeout and cap kill and report.
enum PocketProcess {
    struct Result {
        var status: Int32 = 0
        var signalled = false
        var output = Data()
        var timedOut = false
        var tooLarge = false
    }

    /// The running process's pid, killable from the cancellation handler or the timer on another
    /// thread — and cleared the moment the child is reaped, so a late kill can never reach a
    /// recycled pid (review, 2026-10-29).
    private final class Running: @unchecked Sendable {
        private let lock = NSLock()
        private var pid: pid_t = 0
        private var cancelled = false
        private var late = false

        /// Record the child; false if cancellation already came (the caller kills it at once).
        func started(_ p: pid_t) -> Bool {
            lock.withLock { pid = p; return !cancelled }
        }
        func cancel() { lock.withLock { cancelled = true; if pid > 0 { kill(pid, SIGKILL) } } }
        func timeOut() { lock.withLock { if pid > 0 { late = true; kill(pid, SIGKILL) } } }
        func finished() { lock.withLock { pid = 0 } }
        var timedOut: Bool { lock.withLock { late } }
    }

    static func run(_ argv: [String], environment: [String: String], input: Data,
                    seconds: TimeInterval, maxOutput: Int) async throws -> Result {
        let running = Running()
        let result: Result = try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Result, Error>) in
                DispatchQueue.global(qos: .userInitiated).async {
                    let process = Process()
                    process.executableURL = URL(fileURLWithPath: argv[0])
                    process.arguments = Array(argv.dropFirst())
                    process.environment = environment
                    let stdin = Pipe(), stdout = Pipe()
                    process.standardInput = stdin
                    process.standardOutput = stdout
                    process.standardError = FileHandle.nullDevice
                    _ = fcntl(stdin.fileHandleForWriting.fileDescriptor, F_SETNOSIGPIPE, 1)
                    do { try process.run() } catch {
                        continuation.resume(throwing: error)
                        return
                    }
                    if !running.started(process.processIdentifier) { kill(process.processIdentifier, SIGKILL) }
                    let timer = DispatchWorkItem { running.timeOut() }
                    DispatchQueue.global().asyncAfter(deadline: .now() + seconds, execute: timer)
                    try? stdin.fileHandleForWriting.write(contentsOf: input)
                    try? stdin.fileHandleForWriting.close()
                    var result = Result()
                    let reader = stdout.fileHandleForReading
                    while let piece = try? reader.read(upToCount: 1 << 16), !piece.isEmpty {
                        result.output.append(piece)
                        if result.output.count > maxOutput {
                            result.tooLarge = true
                            kill(process.processIdentifier, SIGKILL)
                            break
                        }
                    }
                    process.waitUntilExit()
                    running.finished()
                    timer.cancel()
                    try? reader.close()
                    result.status = process.terminationStatus
                    result.signalled = process.terminationReason == .uncaughtSignal
                    result.timedOut = running.timedOut
                    continuation.resume(returning: result)
                }
            }
        } onCancel: {
            running.cancel()
        }
        try Task.checkCancellation()
        return result
    }
}
