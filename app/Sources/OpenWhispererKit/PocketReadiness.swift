import Foundation

/// Where one Pocket TTS model (one language) stands. `PocketSpeaker` (app) publishes it; Settings,
/// Diagnostics and the `speak` tool read it.
///
/// Why it exists: before 3 Nov 2026 Kokoro's load gated the server's "Running" and the "Loading the
/// voice model…" banner. With Pocket alone (owner: no other voice stands in), a model that isn't
/// ready means every reply is silent — first launch (219 MB), a six-language voice (another
/// 219 MB), a download a firewall blocks — and nothing showed it, while `speak` still answered
/// "Speaking.".
public enum PocketModelState: Sendable, Equatable {
    /// Not asked for yet: a six-language model before its voice is chosen or a line is written in it.
    case notStarted
    /// Not loaded, and nothing loads it until the voice server starts: the models were deleted while
    /// the server was off. Only `PocketReadiness.voiceState` says so; to a model it is `notStarted`.
    case waitingForServer
    /// Being fetched: bytes so far of the model's total (weights and tokenizer).
    case downloading(received: Int64, total: Int64)
    /// On disk; its sha256 is being checked.
    case checking
    case ready
    /// The last fetch or check failed. `retryAt`: when a line may start the next try (nil, or
    /// past: the next line does).
    case failed(reason: String, retryAt: Date?)
    /// Three lines in a row failed to run; nothing is said in this model until then.
    case resting(until: Date)
    /// Can't speak: no bundled program (`swift run`), or the app bundle's code seal doesn't hold,
    /// which is checked again with a later reply.
    case unavailable(reason: String)

    public var isReady: Bool { self == .ready }

    /// The state as of `now`: a rest that is over is ready again — the model is loaded, and the next
    /// line runs. Every other state stands until something changes it.
    public func asOf(_ now: Date) -> PocketModelState {
        if case .resting(let until) = self, until <= now { return .ready }
        return self
    }

    /// When the first of `states` that rests is over (`asOf`); nil when none rests. Nothing announces
    /// that moment, so whoever shows the states must look again then.
    public static func nextRestEnd(_ states: some Sequence<PocketModelState>) -> Date? {
        states.compactMap { state -> Date? in
            guard case .resting(let until) = state else { return nil }
            return until
        }.min()
    }

    /// On its way to ready without anything wrong: not started, downloading, checking.
    public var isWorking: Bool {
        switch self {
        case .notStarted, .downloading, .checking: return true
        default: return false
        }
    }

    /// Something is wrong: failed, resting, unavailable.
    public var isProblem: Bool {
        switch self {
        case .failed, .resting, .unavailable: return true
        default: return false
        }
    }
}

/// The words for a `PocketModelState`: one status line for Settings and Diagnostics, and what the
/// `speak` tool (and `/v1/audio/play`) answer when a reply can't be spoken now — in the muted
/// message's shape ("Not spoken: …. Do not retry; reply in text only."), so the model neither
/// retries nor claims it spoke.
public enum PocketReadiness {
    /// "English", or the picker's name for one of the six ("German").
    public static func languageName(_ code: String) -> String {
        code == PocketTTS.english.language ? "English" : (TTSVoiceRegistry.languageNames[code] ?? code)
    }

    /// The model's download size, weights and tokenizer.
    public static func totalBytes(_ model: PocketModel) -> Int64 {
        Int64(model.weights.bytes + model.tokenizer.bytes)
    }

    /// "German voice model: downloading, 120 of 219 MB".
    public static func statusLine(for model: PocketModel, state: PocketModelState, now: Date) -> String {
        let subject = "\(languageName(model.language)) voice model"
        switch state {
        case .notStarted, .waitingForServer:
            return "\(subject): not loaded yet"
        case .downloading(let received, let total):
            return "\(subject): downloading, \(megabytes(min(received, total))) of \(megabytes(total)) MB"
        case .checking:
            return "\(subject): checking its files"
        case .ready:
            return "\(subject): ready"
        case .failed(let reason, let retryAt):
            return "\(subject): failed (\(reason)); trying again \(when(retryAt, now: now))"
        case .resting(let until):
            return "\(subject): paused after failed lines; trying again \(when(until, now: now))"
        case .unavailable(let reason):
            return "\(subject): can't run (\(reason))"
        }
    }

    /// What `speak` answers for a reply in `model`'s language while it is in `state`; nil when the
    /// model is ready and the reply is spoken.
    public static func notSpokenMessage(for model: PocketModel, state: PocketModelState, now: Date) -> String? {
        let voice = "the \(languageName(model.language)) voice"
        let why: String
        switch state {
        case .ready:
            return nil
        case .notStarted, .waitingForServer:
            why = "\(voice) is not loaded yet; loading has started"
        case .downloading(let received, let total):
            why = "\(voice) is still downloading (\(megabytes(min(received, total))) of \(megabytes(total)) MB)"
        case .checking:
            why = "\(voice) is still loading (checking its files)"
        case .failed(let reason, _):
            why = "\(voice) could not be loaded (\(reason))"
        case .resting(let until):
            guard until > now else { return nil }   // over: the next line runs again
            why = "the voice failed several lines in a row and is paused, trying again \(when(until, now: now))"
        case .unavailable(let reason):
            why = "Open Whisperer's voice can't run here (\(reason))"
        }
        return "Not spoken: \(why). Do not retry; reply in text only."
    }

    /// What `speak` answers for a reply in a language Pocket TTS has no model for (owner, 3 Nov
    /// 2026: those languages get no voice).
    public static var noLanguageMessage: String {
        let names = PocketTTS.languages.map(languageName)
        let list = names.dropLast().joined(separator: ", ") + " and " + (names.last ?? "")
        return "Not spoken: Open Whisperer has no voice for this language; only \(list) are spoken. "
            + "Do not retry; reply in text only."
    }

    /// What `speak` answers for a text that `PocketText.hasWords` refuses.
    public static let noWordsMessage = "Not spoken: the text has no letter and no digit. Do not retry; reply in text only."

    // MARK: - A voice: its model and its own file

    /// Where a voice stands: its model, or its own file when that could not be fetched. Through
    /// 2.1.1 only the model counted, so with Jane's file blocked Settings said ready and `speak`
    /// answered "Speaking." while every reply was silent. A file merely on its way is no reason:
    /// a line waits for it. With the server off, a model nobody asked for is not on its way: it
    /// must not hold the menubar hourglass and "Preparing models…" until the server starts.
    public static func voiceState(model: PocketModelState, file: PocketModelState,
                                  server: VoiceServerStatus) -> PocketModelState {
        if fileIsTheProblem(model: model, file: file) { return file }
        let serverIsOff = server == .stopped || server == .error
        return model == .notStarted && serverIsOff ? .waitingForServer : model
    }

    private static func fileIsTheProblem(model: PocketModelState, file: PocketModelState) -> Bool {
        file.isProblem && !model.isProblem
    }

    /// `statusLine(for:state:now:)` for a voice: "Jane's German voice file: failed (offline); trying
    /// again in 5 min" when that is what is wrong, else its model's line.
    public static func statusLine(for voice: PocketVoice, model: PocketModelState, file: PocketModelState, now: Date) -> String {
        guard fileIsTheProblem(model: model, file: file), case .failed(let reason, let retryAt) = file else {
            return statusLine(for: voice.model, state: model, now: now)
        }
        return "\(fileName(voice)): failed (\(reason)); trying again \(when(retryAt, now: now))"
    }

    /// `notSpokenMessage(for:state:now:)` for a voice, its own file included.
    public static func notSpokenMessage(for voice: PocketVoice, model: PocketModelState, file: PocketModelState, now: Date) -> String? {
        guard fileIsTheProblem(model: model, file: file), case .failed(let reason, _) = file else {
            return notSpokenMessage(for: voice.model, state: model, now: now)
        }
        return "Not spoken: \(fileName(voice)) could not be loaded (\(reason)). Do not retry; reply in text only."
    }

    /// "Jane's voice file", "Jane's German voice file".
    private static func fileName(_ voice: PocketVoice) -> String {
        "\(voice.displayName)'s \(voice.followsText ? languageName(voice.language) + " " : "")voice file"
    }

    /// Bytes in decimal megabytes, rounded.
    static func megabytes(_ bytes: Int64) -> Int { Int((Double(max(0, bytes)) / 1_000_000).rounded()) }

    /// "in 5 min", "in under a minute", "with the next reply" (no time, or already past).
    static func when(_ date: Date?, now: Date) -> String {
        guard let date, date > now else { return "with the next reply" }
        let seconds = date.timeIntervalSince(now)
        return seconds < 60 ? "in under a minute" : "in \(Int((seconds / 60).rounded())) min"
    }
}
