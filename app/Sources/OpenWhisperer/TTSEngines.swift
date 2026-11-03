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
/// behind its own lock, and `PocketSpeaker` is an actor that serializes itself.
final class TTSEngines: Sendable {
    private let pocket = PocketSpeaker()
    private let legacyIDs = LoggedOnce()

    /// Start fetching (or checking) the model the *selected* voice speaks on, in the background:
    /// it must never hold `ServerManager` in `.starting`. Until it is ready, lines are not spoken.
    /// A six-language voice's model is fetched only when that voice is chosen or first asked for.
    func prepare(voice id: String? = nil) {
        let voice = TTSVoiceRouter.voice(for: id ?? Self.selectedVoice())
        let pocket = self.pocket
        Task.detached(priority: .utility) {
            do {
                try await pocket.prepare(voice.model)
            } catch {
                NSLog("TTSEngines: Pocket TTS \(voice.model.name) model not ready; its lines are not spoken until it is: \(error)")
            }
        }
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
        (try await pocket.samples(text, voice: speaker(for: voice, text: text)), PocketWAV.sampleRate)
    }

    /// The Pocket voice that says `text`: the id's voice (a stored Kokoro or Supertonic-3 id mapped
    /// to the closest Pocket voice, said once in the log), and for a six-language voice, jane in the
    /// language the text is written in when the detector is sure and Pocket speaks it
    /// (`TTSLanguageFollow`). The English voices never follow: Heart reading German stays Heart.
    private func speaker(for id: String, text: String) -> PocketVoice {
        let voice = TTSVoiceRouter.voice(for: id)
        if VoiceMigration.pocketID(forLegacy: id) != nil {
            legacyIDs.once(id) {
                NSLog("TTSEngines: voice \(id) belongs to Kokoro or Supertonic-3, removed on 3 Nov 2026; \(voice.id) speaks instead")
            }
        }
        guard voice.followsText else { return voice }
        let guess = TextLanguageDetector.guess(for: text)
        let language = TTSLanguageFollow.language(forVoiceLanguage: voice.language, text: text, guess: guess)
        guard language != voice.language, let other = PocketTTS.voice(named: voice.name, language: language) else {
            return voice
        }
        // A heuristic that can misfire deserves a trace: this is the line to look for when a
        // sentence comes out in the wrong language. Metadata only — the text is the user's
        // conversation and NSLog lands in system logs.
        let confidence = guess.map { String(format: "%.2f", $0.confidence) } ?? "n/a"
        NSLog("TTSEngines: \(voice.language) → \(language) (confidence \(confidence), \(text.count) chars)")
        return other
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
