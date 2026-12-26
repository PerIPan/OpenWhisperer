import Foundation
import OpenWhispererKit

/// The one place synthesis is asked for: `PocketSpeaker` (Pocket TTS) speaks every line.
///
/// **Owner, 3 Nov 2026: Pocket TTS is the only engine.** Kokoro and Supertonic-3 were removed from
/// Open Whisperer and Estia (Supertonic's upstream was archived in Sept 2026, "Development and
/// support have ended"), and **nothing replaces them**: a line Pocket fails to say — a failed or
/// late run, a refused file, a model not downloaded yet, a model resting after failures — is not
/// spoken by any other voice, and a language Pocket has no model for gets no voice. This replaces
/// the 2.0.9 rule "never silence" (Kokoro used to say such a line in a stand-in voice).
///
/// Keeps the surface the old engine hub had — `prepare()`, `synthesize`, `synthesizeSamples` — so
/// `TTSPlaybackController`, `TTSHTTPServer` and `ServeTTSMode` are unchanged in shape, and every
/// downstream concern (sentence streaming, barge-in, the `speak` MCP tool, `/v1/audio/speech`) with
/// them. There is no speed: Pocket has no speed control (owner, 2026-10-29: "leave the speed"), and
/// the `tts_speed` setting went with the engines that used it.
///
/// A plain `final class` rather than an actor: its only state is the once-only log of legacy ids,
/// behind its own lock, and `PocketSpeaker` is an actor. That does not make runs wait for each
/// other: it is free again while the speech program works, so its callers ask for one at a time.
final class TTSEngines: Sendable {
    private let pocket = PocketSpeaker()
    private let legacyIDs = LoggedOnce()

    /// Start fetching (or checking) the model the *selected* voice speaks on, and the voice's own
    /// file, in the background: it must never hold `ServerManager` in `.starting`. Until it is ready, lines are not spoken.
    /// A six-language voice's model is fetched only when that voice is chosen or first asked for.
    func prepare(voice id: String? = nil) {
        let voice = TTSVoiceRouter.voice(for: id ?? Self.selectedVoice())
        let pocket = self.pocket
        // The first reply after launch would otherwise wait for it. On its own: nothing waits here.
        Task.detached(priority: .utility) { TextLanguageDetector.warmUp() }
        Task.detached(priority: .utility) {
            async let file: Void = pocket.prepareFile(of: voice)
            do {
                try await pocket.prepare(voice.model)
            } catch {
                NSLog("TTSEngines: Pocket TTS \(voice.model.name) model not ready; its lines are not spoken until it is: \(error)")
            }
            await file
        }
    }

    /// Settings' "Try Again" for the selected voice: the waits after failures are forgotten.
    func retry() {
        let voice = TTSVoiceRouter.voice(for: Self.selectedVoice())
        let pocket = self.pocket
        Task.detached(priority: .utility) { await pocket.retry(voice) }
    }

    /// A preview was clicked: a voice file whose download failed is tried again now, not in up to
    /// 30 minutes.
    func retryFile(voice id: String) async {
        await pocket.retryFile(of: TTSVoiceRouter.voice(for: id))
    }

    /// The downloaded files are about to be deleted (`PocketSpeaker.forgetFiles`).
    func forgetFiles() async {
        await pocket.forgetFiles()
    }

    /// Every model's state, at once, from any thread; `onChange` hears each change.
    var status: PocketStatus { pocket.status }

    /// Why a reply of `text` in voice `id` can't be spoken now, in words for the model that asked
    /// (`PocketReadiness`): no letter or digit in it, a language Pocket has no model for, the model
    /// it would be said in not ready (downloading, failed, resting, no program), or a voice file
    /// that could not be fetched. Nil when it can be. Decided on the whole text the way each
    /// sentence is (`TTSVoiceRouter.speaker`), from a snapshot — the `speak` handler calls it on
    /// the HTTP queue and must answer at once.
    func notSpokenReason(voice id: String, text: String) -> String? {
        guard PocketText.hasWords(text) else { return PocketReadiness.noWordsMessage }
        guard let voice = wholeTextSpeaker(for: id, text: text) else { return PocketReadiness.noLanguageMessage }
        return PocketReadiness.notSpokenMessage(for: voice, model: status.state(of: voice.model),
                                                file: status.fileState(of: voice), now: Date())
    }

    /// Start fetching what a reply of `text` in voice `id` needs, unless it is ready, already
    /// on its way or waiting after a failure. Called when a reply was not spoken for want of it.
    func fetchIfIdle(voice id: String, text: String) {
        guard let voice = wholeTextSpeaker(for: id, text: text) else { return }
        let pocket = self.pocket
        Task { await pocket.fetchIfIdle(voice) }
    }

    private func wholeTextSpeaker(for id: String, text: String) -> PocketVoice? {
        TTSVoiceRouter.speaker(for: id, text: text, detect: TextLanguageDetector.guess(for:),
                               pocketGuess: { TextLanguageDetector.pocketGuess(for: text) })
    }

    /// Synthesize → WAV `Data` (blocking `/v1/audio/speech`). Throws when Pocket can't say it.
    func synthesize(_ text: String, voice: String = TTSVoiceRouter.defaultVoice) async throws -> Data {
        PocketWAV.wav(try await synthesizeSamples(text, voice: voice).samples)
    }

    /// Synthesize → 24 kHz mono fp32 samples (streaming playback). Throws when Pocket can't say the
    /// line; the caller skips it — no other voice says it.
    func synthesizeSamples(
        _ text: String, voice: String = TTSVoiceRouter.defaultVoice
    ) async throws -> (samples: [Float], sampleRate: Int) {
        (try await pocket.samples(text, voice: try speaker(for: voice, text: text)), PocketWAV.sampleRate)
    }

    /// The Pocket voice that says `text` — `TTSVoiceRouter.speaker` (Kit, tested) on the
    /// detector's two guesses: the id's voice (a stored Kokoro or Supertonic-3 id mapped, said once
    /// in the log); no voice at all for a line in a language Pocket has no model for, whatever the
    /// voice (owner, 3 Nov 2026), which throws so the line is skipped; and for a six-language voice,
    /// jane in the language the text is written in. The English voices never follow.
    private func speaker(for id: String, text: String) throws -> PocketVoice {
        let own = TTSVoiceRouter.voice(for: id)
        if VoiceMigration.pocketID(forLegacy: id) != nil {
            legacyIDs.once(id) {
                NSLog("TTSEngines: voice \(id) belongs to Kokoro or Supertonic-3, removed on 3 Nov 2026; \(own.id) speaks instead")
            }
        }
        var guess: TTSLanguageFollow.Guess?
        var pocketGuess: TTSLanguageFollow.Guess?
        guard let voice = TTSVoiceRouter.speaker(for: id, text: text, detect: { piece in
            let found = TextLanguageDetector.guess(for: piece)
            if piece == text { guess = found }
            return found
        }, pocketGuess: {
            pocketGuess = TextLanguageDetector.pocketGuess(for: text)
            return pocketGuess
        }) else {
            // Metadata only — the text is the user's conversation and NSLog lands in system logs.
            let what = guess.map { "\($0.language), \(String(format: "%.2f", $0.confidence))" } ?? "another script"
            NSLog("TTSEngines: not spoken: written in \(what), which Pocket TTS has no model for (\(text.count) chars)")
            throw NotSpoken.noVoiceForLanguage
        }
        if voice.language != own.language {
            // A heuristic that can misfire deserves a trace: this is the line to look for when a
            // sentence comes out in the wrong language.
            let confidence = pocketGuess.map { String(format: "%.2f", $0.confidence) } ?? "n/a"
            NSLog("TTSEngines: \(own.language) → \(voice.language) (confidence \(confidence), \(text.count) chars)")
        }
        return voice
    }

    /// Why a line is not spoken, besides Pocket failing it.
    enum NotSpoken: Error, CustomStringConvertible {
        case noVoiceForLanguage
        var description: String { "written in a language Pocket TTS has no model for" }
    }

    /// The globally selected voice, as the hooks and Settings see it. Per-project `OW_TTS_VOICE`
    /// overrides arrive as an explicit `voice` argument on the `speak` call instead, so this is
    /// only used to decide what to fetch at launch.
    private static func selectedVoice() -> String {
        (try? String(contentsOf: Paths.ttsVoice, encoding: .utf8))?
            .trimmingCharacters(in: .whitespacesAndNewlines) ?? TTSVoiceRouter.defaultVoice
    }
}

/// Runs a piece of work once per key for the life of the process — a log line, say.
private final class LoggedOnce: @unchecked Sendable {
    private let lock = NSLock()
    private var seen: Set<String> = []

    func once(_ key: String, _ work: () -> Void) {
        let first = lock.withLock { seen.insert(key).inserted }
        if first { work() }
    }
}
